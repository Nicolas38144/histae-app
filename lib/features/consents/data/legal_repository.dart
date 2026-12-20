import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/json_fields.dart';
import '../../auth/domain/authenticated_session.dart';
import '../domain/consent_state.dart';

class LegalRepository {
  const LegalRepository(this.session);
  final SessionApi session;

  Future<List<PublicConsent>> loadCatalog(RequestCancellation scope) async {
    final response = jsonObject(
      await session.publicJson('/api/legal/documents', cancellation: scope),
    );
    return PublicConsent.parseCatalog(response['documents']);
  }

  /// Pin the exact edition and language shown in the consent form. The reference
  /// digest comes from that form, independently of the response being displayed.
  Future<String> read(PublicConsent consent, RequestCancellation scope) async {
    final result = await session.publicJson(
      '/api/public/legal',
      query: {
        'slug': consent.type.slug,
        'language': consent.documentLanguage.code,
        'version': consent.requiredVersion,
      },
      cancellation: scope,
    );
    return verify(consent, result);
  }

  static String verify(PublicConsent consent, Object? result) {
    final data = jsonObject(result);
    final text = jsonString(data, 'markdown');
    final digest = consent.documentSha256;
    if (digest == null ||
        data['slug'] != consent.type.slug ||
        data['language'] != consent.documentLanguage.code ||
        data['version'] != consent.requiredVersion ||
        data['sha256'] != digest ||
        sha256.convert(utf8.encode(text)).toString() != digest) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    return text;
  }
}
