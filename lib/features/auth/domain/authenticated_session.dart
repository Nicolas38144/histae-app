import 'package:flutter/foundation.dart';

import '../../../core/l10n/api_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/photo_url_policy.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../consents/domain/consent_state.dart';
import 'auth_models.dart';

enum SessionPhase {
  restoring,
  signedOut,
  synchronizing,
  needsConsents,
  ready,
  unavailable,
  storageFailure,
}

/// Contract shared by feature repositories and controllers. Consumers neither
/// own tokens nor depend on the authentication controller's implementation.
abstract interface class SessionReader implements Listenable {
  Uri get apiOrigin;

  PhotoUrlPolicy get photoUrls;

  ApiLanguage get language;

  int get localizationRevision;

  SessionPhase get phase;

  MobileIdentity? get identity;

  ConsentState? get consents;

  String get resourceKey;

  bool get hasSession;

  bool get isSynchronizing;

  int get retrySeconds;
}

enum ReplayPolicy {
  read,
  idempotentWrite,
  keyedWrite,
  // The endpoint rejects expired access before running its handler.
  beforeHandler,
  never,
}

abstract interface class SessionApi implements SessionReader {
  /// True only when this read applied a fresh identity and consent snapshot.
  Future<bool> synchronize();
  Future<Object?> publicJson(
    String path, {
    Map<String, String>? query,
    RequestCancellation? cancellation,
  });

  Future<Object?> request(
    String method,
    String path, {
    Object? body,
    ApiLanguage? language,
    Map<String, String>? query,
    UploadPart? upload,
    String? idempotencyKey,
    required int expectedStatus,
    required ReplayPolicy replay,
    RequestCancellation? cancellation,
    void Function(DateTime)? onServerDate,
  });
}

abstract interface class ConsentSession implements SessionReader {
  Future<void> saveConsents(
    Map<ConsentType, bool> changes,
    Iterable<PublicConsent> displayedDocuments,
  );
}

abstract interface class AuthenticatedSession
    implements SessionApi, ConsentSession, EventSource {
  Future<void> logout();

  Future<void> eraseAccount(String confirmationToken);

  Future<void> logoutEverywhere();

  Future<void> revokeCurrentSession(String id);

  Future<ApiDownload> openDataExport(
    RequestCancellation cancellation, {
    String? assistedExportId,
  });
}
