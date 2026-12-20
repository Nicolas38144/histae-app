import '../../../core/l10n/api_language.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/json_fields.dart';

enum ConsentType {
  terms('terms_of_service_acceptance'),
  privacy('privacy_notice_acknowledgement'),
  sensitive('sensitive_data_consent'),
  location('location_consent');

  const ConsentType(this.wireName);
  final String wireName;
  String get slug => switch (this) {
    ConsentType.terms => 'terms-of-use',
    ConsentType.privacy => 'privacy-policy',
    ConsentType.sensitive => 'sensitive-data-consent',
    ConsentType.location => 'location-consent',
  };
  bool get withdrawable => this == sensitive || this == location;
  static ConsentType parse(String value) => values.firstWhere(
    (type) => type.wireName == value,
    orElse: () => throw const ApiFailure(ApiFailureKind.invalidResponse),
  );
}

/// A document's calendar date carries no account timestamp or timezone.
DateTime? parseDocumentDate(Object? value) {
  if (value == null) return null;
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    invalidResponse();
  }
  final date = DateTime.tryParse(value);
  if (date == null || date.toIso8601String().substring(0, 10) != value) {
    invalidResponse();
  }
  return date;
}

class PublicConsent {
  const PublicConsent({
    required this.type,
    required this.granted,
    required this.documentVersion,
    required this.requiredVersion,
    required this.documentUrl,
    required this.updatedAt,
    required this.documentLanguage,
    this.acceptedDocumentLanguage,
    this.documentSha256,
    this.documentConfirmed = false,
    this.documentDate,
  });

  factory PublicConsent.fromJson(Object? value) {
    final json = jsonObject(value);
    final version = json['document_version'];
    final updated = json['updated_at'];
    if ((version != null && version is! String) ||
        (updated != null &&
            (updated is! String || DateTime.tryParse(updated) == null))) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    return PublicConsent(
      type: ConsentType.parse(jsonString(json, 'consent_type')),
      granted: jsonField<bool>(json, 'granted'),
      documentConfirmed:
          json.containsKey('document_confirmed') &&
          jsonField<bool>(json, 'document_confirmed'),
      documentVersion: version as String?,
      requiredVersion: jsonString(json, 'required_document_version'),
      documentUrl: jsonString(json, 'document_url'),
      documentSha256: editionDigest(json),
      updatedAt: updated as String?,
      documentDate: parseDocumentDate(json['document_date']),
      documentLanguage:
          ApiLanguage.tryParse(json['document_language']) ??
          (throw const ApiFailure(ApiFailureKind.invalidResponse)),
      acceptedDocumentLanguage: json['accepted_document_language'] == null
          ? null
          : ApiLanguage.tryParse(json['accepted_document_language']) ??
                (throw const ApiFailure(ApiFailureKind.invalidResponse)),
    );
  }
  final ConsentType type;
  final bool granted, documentConfirmed;
  final String? documentVersion;
  final String requiredVersion;
  final String documentUrl;
  final String? documentSha256;

  static String? editionDigest(Map<String, dynamic> json) {
    final digest = json['document_sha256'];
    final version = jsonString(json, 'required_document_version');
    if (digest == null && !version.startsWith('ed-')) return null;
    final uri = Uri.tryParse(jsonString(json, 'document_url'));
    if (digest is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) ||
        !RegExp(r'^ed-[a-f0-9]{40}$').hasMatch(version) ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'www.histae.com' ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty) {
      invalidResponse();
    }
    final slug = ConsentType.parse(jsonString(json, 'consent_type')).slug;
    if (uri.path != '/${json["document_language"]}/legal/$slug/$version/') {
      invalidResponse();
    }
    return digest;
  }

  final String? updatedAt;
  final DateTime? documentDate;
  final ApiLanguage documentLanguage;
  final ApiLanguage? acceptedDocumentLanguage;

  bool sameDocument(PublicConsent other) =>
      type == other.type &&
      requiredVersion == other.requiredVersion &&
      documentLanguage == other.documentLanguage &&
      documentUrl == other.documentUrl &&
      documentSha256 == other.documentSha256 &&
      (documentDate == null ||
          other.documentDate == null ||
          documentDate == other.documentDate);

  bool get current => granted && documentVersion == requiredVersion;
}

class ConsentState {
  ConsentState(
    List<PublicConsent> consents,
    this.onboardingComplete,
    List<ConsentType> requiredActions,
  ) : consents = List.unmodifiable(consents),
      requiredActions = List.unmodifiable(requiredActions);

  factory ConsentState.fromJson(Object? value) {
    final json = jsonObject(value);
    final consents = jsonField<List<dynamic>>(
      json,
      'consents',
    ).map(PublicConsent.fromJson).toList(growable: false);
    if (consents.length != ConsentType.values.length ||
        consents.map((c) => c.type).toSet().length != consents.length) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    final actions = jsonField<List<dynamic>>(json, 'required_actions')
        .map((v) {
          if (v is! String) {
            throw const ApiFailure(ApiFailureKind.invalidResponse);
          }
          return ConsentType.parse(v);
        })
        .toList(growable: false);
    return ConsentState(
      consents,
      jsonField<bool>(json, 'onboarding_complete'),
      actions,
    );
  }
  PublicConsent forType(ConsentType type) =>
      consents.firstWhere((c) => c.type == type);

  final List<PublicConsent> consents;
  final bool onboardingComplete;
  final List<ConsentType> requiredActions;
}

/// A missing document denotes an explicit withdrawal of an optional grant.
final class ConsentDecision {
  const ConsentDecision._(this.type, this.document);

  // Freeze the selections before preflight. A subsequent read can invalidate
  // a decision but must never supply a replacement edition or translation.
  static List<ConsentDecision> fromChoices(
    Map<ConsentType, bool> changes,
    Iterable<PublicConsent> displayed,
  ) {
    final documents = <ConsentType, PublicConsent>{};
    for (final item in displayed) {
      if (changes[item.type] != true) continue;
      if (documents.containsKey(item.type)) throw ConsentReview([item.type]);
      documents[item.type] = item;
    }
    return List.unmodifiable(
      changes.entries.map((entry) {
        final type = entry.key;
        if (!entry.value) {
          if (!type.withdrawable) {
            throw const ApiFailure(ApiFailureKind.validation);
          }
          return ConsentDecision._(type, null);
        }
        final shown = documents[type];
        if (shown == null) throw ConsentReview([type]);
        return ConsentDecision._(type, shown);
      }),
    );
  }

  final ConsentType type;
  final PublicConsent? document;

  bool confirmedBy(PublicConsent saved) {
    if (saved.type != type) return false;
    final shown = document;
    if (shown == null) return !saved.granted;
    if (!saved.granted ||
        !saved.documentConfirmed ||
        saved.documentVersion != shown.requiredVersion ||
        saved.acceptedDocumentLanguage != shown.documentLanguage) {
      return false;
    }
    // When the readback describes the same current archived translation,
    // its immutable metadata must also match the submitted evidence.
    if (shown.documentSha256 != null &&
        saved.requiredVersion == shown.requiredVersion &&
        saved.documentLanguage == shown.documentLanguage) {
      return saved.sameDocument(shown);
    }
    return true;
  }
}

/// Preserve the server code for diagnostics and only reset affected choices.
final class ConsentReview extends ApiFailure {
  ConsentReview(Iterable<ConsentType> types, {ApiFailure? cause})
    : affected = Set.unmodifiable(types),
      super(
        ApiFailureKind.conflict,
        code: cause?.code ?? 'legal_documents_changed',
        statusCode: cause?.statusCode,
        requestId: cause?.requestId,
      );
  final Set<ConsentType> affected;
}
