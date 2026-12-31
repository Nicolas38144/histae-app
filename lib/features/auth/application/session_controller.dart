import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/diagnostics.dart';
import '../../../core/l10n/api_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/json_fields.dart';
import '../../../core/network/photo_url_policy.dart';
import '../../../core/network/retry_after.dart';
import '../../consents/domain/consent_state.dart';
import '../data/account_api.dart';
import '../data/auth_repository.dart';
import '../data/session_vault.dart';
import '../domain/authenticated_session.dart';
import 'session_credentials.dart';

export '../domain/authenticated_session.dart' show SessionPhase;

class SessionController extends ChangeNotifier implements AuthenticatedSession {
  SessionController(
    this.repository,
    this._vault, {
    Listenable? languageChanges,
    this.photoUrls = const PhotoUrlPolicy(),
  }) : _languageChanges = languageChanges {
    _lastLanguage = language;
    languageChanges?.addListener(_languageChanged);
  }
  final Listenable? _languageChanges;
  @override
  final PhotoUrlPolicy photoUrls;
  late ApiLanguage _lastLanguage;
  int _localizationRevision = 0;
  @override
  int get localizationRevision => _localizationRevision;
  @override
  ApiLanguage get language => repository.api.language;

  void _languageChanged() {
    if (_disposed || _lastLanguage == language) return;
    _lastLanguage = language;
    _localizationRevision++;
    // Separate from privacy/resource revisions: never discard drafts or intents.
    _notify();
    // A localized GET must not replace the grant or cancel the pending PUT.
    // The writer refreshes the translation after publishing its result.
    if (_savingGeneration != _generation) unawaited(_reloadLanguage());
  }

  Future<void> _reloadLanguage() async {
    await _sync;
    if (_disposed || !hasSession || retrySeconds > 0) return;
    if (identity == null) {
      await synchronize();
      return;
    }
    final generation = _generation, revision = localizationRevision;
    final requestLanguage = language;
    final writeRevision = _consentWriteRevision;
    _localizedReads++;
    _notify();
    try {
      final state = await _account.consents(requestLanguage);
      if (_disposed ||
          generation != _generation ||
          writeRevision != _consentWriteRevision ||
          revision != localizationRevision) {
        return;
      }
      _acceptConsents(state);
      _applyConsentPhase(state);
    } on ApiFailure catch (error) {
      if (!_disposed &&
          hasSession &&
          generation == _generation &&
          writeRevision == _consentWriteRevision &&
          revision == localizationRevision) {
        // A failed translation read must not replace the session/navigation.
        // Definitive auth rejection is still handled by _authorized.
        _setFailure(error);
      }
    } finally {
      _localizedReads--;
      _notify();
    }
  }

  final AuthRepository repository;
  final SessionVault _vault;
  SessionPhase _phase = SessionPhase.restoring;
  @override
  SessionPhase get phase => _phase;
  MobileIdentity? _identity;
  @override
  MobileIdentity? get identity => _identity;
  ConsentState? _consents;
  @override
  ConsentState? get consents => _consents;
  ApiFailure? _failure;
  ApiFailure? get failure => _failure;
  String? _notice;
  String? get notice => _notice;
  late final _account = AccountApi(this, repository.api);
  late final _storage = SessionStorage(
    _vault,
    _origin,
    (generation) => !_disposed && generation == _generation,
  );
  late final _credentials = SessionCredentials(
    repository,
    _storage,
    generation: () => _generation,
    canAuthorize: _canAuthorize,
    invalidate: _invalidate,
    cooldown: () => retrySeconds > 0 ? failure : null,
    onUnavailable: (error) {
      _phase = error.kind == ApiFailureKind.secureStorage
          ? SessionPhase.storageFailure
          : SessionPhase.unavailable;
      _setFailure(error);
      _notify();
    },
  );
  Future<void>? _start;
  Future<bool>? _sync;
  Future<void>? _logout;
  Future<void>? _terminal;
  int _generation = 0;
  int _resourceRevision = 0;
  int get resourceRevision => _resourceRevision;

  @override
  String get resourceKey => '$_generation:$resourceRevision';
  String? _consentFingerprint;
  bool _disposed = false;
  bool _loggingOut = false;
  bool _establishing = false;
  int? _savingGeneration;
  int _consentWriteRevision = 0;

  bool _synchronizing = false;
  int _localizedReads = 0;

  @override
  bool get isSynchronizing => _synchronizing || _localizedReads > 0;
  late final RetryTicker _retryTimer = RetryTicker(
    remaining: () => retrySeconds,
    onTick: () {
      if (!_disposed) notifyListeners();
    },
  );

  @override
  int get retrySeconds => retrySecondsUntil(failure?.retryAt);

  void _setFailure(ApiFailure error) {
    diagnose(DiagnosticArea.session, error.kind);
    _failure = error;
    _retryTimer.cancel();
    if (retrySeconds > 0) {
      _retryTimer.restart();
    }
  }

  @override
  Uri get apiOrigin => repository.api.origin;

  String get _origin => apiOrigin.toString();

  @override
  Future<Object?> publicJson(
    String path, {
    Map<String, String>? query,
    RequestCancellation? cancellation,
  }) => repository.api.requestJson(
    'GET',
    path,
    query: query,
    cancellation: cancellation,
  );

  @override
  bool get hasSession =>
      (_credentials.current != null || _credentials.recovering) && !_loggingOut;

  @override
  bool get eventsEnabled =>
      !_disposed && hasSession && phase == SessionPhase.ready;

  bool get hasPendingRefresh => _credentials.recovering;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() => _start ??= _restore();

  Future<void> _restore() async {
    if (hasSession || _establishing || _loggingOut || _disposed) return;
    final generation = _generation;
    bool stale() => !_canAuthorize(generation) || _establishing;
    try {
      final raw = await _vault.read();
      if (stale() || hasSession) return;
      final record = SessionRecord.decode(raw);
      if (record == null || record.phase == 'signed_out') {
        _phase = SessionPhase.signedOut;
      } else if (record.origin == _origin && record.phase == 'closing') {
        await _invalidate(const ApiFailure(ApiFailureKind.sessionUncertain));
      } else if (record.origin != _origin ||
          !['ready', 'refreshing'].contains(record.phase)) {
        await _invalidate(const ApiFailure(ApiFailureKind.sessionUncertain));
      } else {
        await _credentials.restore(record);
        if (hasSession) await synchronize();
      }
    } on ApiFailure catch (error) {
      if (stale()) return;
      if (_credentials.recovering) {
        _phase = error.kind == ApiFailureKind.secureStorage
            ? SessionPhase.storageFailure
            : SessionPhase.unavailable;
        _setFailure(error);
      } else if (error.kind == ApiFailureKind.secureStorage) {
        _phase = SessionPhase.storageFailure;
        _failure = error;
      } else if (phase != SessionPhase.signedOut &&
          phase != SessionPhase.storageFailure) {
        await _invalidate(error);
      }
    } catch (_) {
      if (stale()) return;
      _phase = SessionPhase.storageFailure;
      _failure = const ApiFailure(ApiFailureKind.secureStorage);
    }
    _notify();
  }

  Future<void> establish(TokenPair tokens) async {
    if (_disposed ||
        _establishing ||
        phase == SessionPhase.synchronizing ||
        _loggingOut ||
        _credentials.rotation != null ||
        hasSession) {
      return;
    }
    final generation = _generation;
    _establishing = true;
    _failure = null;
    _notice = null;
    try {
      await _storage.write('ready', tokens.refreshToken, null, generation);
      if (!_canAuthorize(generation)) return;
      _generation++;
      _credentials.establish(tokens);
      await synchronize();
    } on ApiFailure catch (error) {
      if (!_canAuthorize(generation)) return;
      // Do not publish credentials if their secure persistence failed.
      try {
        await repository.logout(tokens);
      } on ApiFailure {
        /* Best effort. */
      }
      if (_canAuthorize(generation)) await _invalidate(error);
    } finally {
      _establishing = false;
    }
  }

  bool _canAuthorize(int generation) =>
      !_disposed && !_loggingOut && generation == _generation;

  @override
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
  }) {
    if ((replay == ReplayPolicy.read && method != 'GET') ||
        (replay == ReplayPolicy.keyedWrite &&
            (idempotencyKey == null || idempotencyKey.isEmpty)) ||
        (replay == ReplayPolicy.idempotentWrite &&
            !const {'PUT', 'DELETE'}.contains(method))) {
      throw ArgumentError('Request method or key does not match replay policy');
    }
    final requestLanguage = language ?? this.language;
    return _credentials.authorized(
      (bearer, scope) => repository.api.requestJson(
        method,
        path,
        body: body,
        language: requestLanguage,
        query: query,
        upload: upload,
        idempotencyKey: idempotencyKey,
        bearer: bearer,
        cancellation: cancellation,
        sessionScope: scope,
        expectedStatus: expectedStatus,
        onServerDate: onServerDate,
      ),
      replay: replay,
      cancellation: cancellation,
    );
  }

  @override
  Future<ApiEventStream> openEvents(RequestCancellation cancellation) =>
      _credentials.authorized(
        (bearer, scope) => _account.events(bearer, cancellation, scope),
        cancellation: cancellation,
      );

  @override
  Future<ApiDownload> openDataExport(
    RequestCancellation cancellation, {
    String? assistedExportId,
  }) => _credentials.authorized(
    (bearer, scope) =>
        _account.export(bearer, cancellation, scope, assistedExportId),
    cancellation: cancellation,
  );

  // Deletion and logout-all check the access token while rotation is still
  // possible. After the durable closing marker, send the terminal call once.

  @override
  Future<void> eraseAccount(String confirmationToken) =>
      _closeRemote('erasure', confirmationToken: confirmationToken);

  @override
  Future<void> logoutEverywhere() => _closeRemote('all');

  @override
  Future<void> revokeCurrentSession(String id) =>
      _closeRemote('current', sessionId: id);

  Future<void> _closeRemote(
    String action, {
    String? confirmationToken,
    String? sessionId,
  }) {
    if (_terminal case final pending?) return pending;
    final task = _performRemoteClosure(
      action,
      confirmationToken: confirmationToken,
      sessionId: sessionId,
    );
    _terminal = task;
    return task.whenComplete(() {
      if (identical(_terminal, task)) _terminal = null;
    });
  }

  Future<void> _performRemoteClosure(
    String action, {
    String? confirmationToken,
    String? sessionId,
  }) async {
    if (!hasSession || _disposed) return;
    if (action == 'erasure' &&
        (confirmationToken == null ||
            !RegExp(r'^[a-fA-F0-9-]{36}:[A-Za-z0-9_-]{43}$')
                .hasMatch(confirmationToken))) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    if (action == 'current' && !isUuidV4(sessionId)) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    final generation = _generation;
    if (action != 'current') {
      DateTime? serverDate;
      final me = await _account.me(onServerDate: (date) => serverDate = date);
      if (_disposed || !hasSession || generation != _generation) return;
      if (identity != null && identity!.userId != me.userId) {
        await _invalidate(const ApiFailure(ApiFailureKind.sessionUncertain));
        return;
      }
      final tokens = _credentials.current;
      if (tokens != null &&
          tokens.accessExpiresWithin(
            const Duration(seconds: 15),
            serverDate ?? DateTime.now(),
          )) {
        await _credentials.rotate(tokens.refreshToken);
        if (_disposed || !hasSession || generation != _generation) return;
      }
    }
    _loggingOut = true;
    try {
      await _credentials.rotation;
    } on ApiFailure {
      if (action != 'current') {
        _loggingOut = false;
        rethrow;
      }
    }
    if (_credentials.current == null ||
        _disposed ||
        generation != _generation) {
      _loggingOut = false;
      return;
    }
    _credentials.cancelRequests();
    _phase = SessionPhase.synchronizing;
    _resourceRevision++;
    _notify();
    final used = _credentials.current!;
    try {
      await _storage.write('closing');
    } on ApiFailure catch (e) {
      _generation++;
      _credentials.clear();
      _identity = null;
      _consents = null;
      _loggingOut = false;
      _phase = SessionPhase.storageFailure;
      _setFailure(e);
      _notify();
      return;
    }
    if (_disposed || generation != _generation) {
      _loggingOut = false;
      return;
    }
    String? resultNotice = switch (action) {
      'erasure' => 'erasure_unconfirmed',
      'all' => 'logout_all_unconfirmed',
      _ => null,
    };
    try {
      resultNotice = await _account.close(
        action,
        used.accessToken,
        sessionId: sessionId,
        confirmationToken: confirmationToken,
      );
    } on ApiFailure catch (e) {
      final status = e.statusCode;
      final refused =
          e.isRequestBodyTimeout ||
          (status != null && status >= 400 && status < 500 && status != 408);
      if (action == 'erasure' &&
          (refused ||
              (status == 503 && e.code == 'account_deletion_unavailable'))) {
        resultNotice = 'erasure_not_accepted';
      } else if (action == 'all' && refused) {
        resultNotice = 'logout_all_not_accepted';
      }
    } catch (_) {
      diagnose(DiagnosticArea.session);
      /* Result remains unknown, never retry a terminal mutation. */
    }
    if (!_disposed && generation == _generation) {
      await _invalidate(const ApiFailure(ApiFailureKind.unauthenticated));
      _notice = resultNotice;
      if (phase == SessionPhase.signedOut) _failure = null;
    }
    _loggingOut = false;
    _notify();
  }

  void _acceptConsents(ConsentState state) {
    final fingerprint = ConsentType.values
        .map(state.forType)
        .map(
          (c) =>
              '${c.type.name}:${c.granted}:${c.documentVersion}:${c.requiredVersion}',
        )
        .join('|');
    if (_consentFingerprint != null && _consentFingerprint != fingerprint) {
      _resourceRevision++;
      _credentials.resetRequests();
    }
    if (_notice == 'withdrawal_saved') _notice = null;
    _consentFingerprint = fingerprint;
    _consents = state;
  }

  @override
  Future<bool> synchronize() {
    if (_sync case final pending?) return pending;
    final task = _synchronize();
    _sync = task;
    return task.whenComplete(() {
      if (identical(_sync, task)) _sync = null;
    });
  }

  Future<bool> _synchronize() async {
    if (!hasSession || _disposed || retrySeconds > 0) return false;
    final generation = _generation;
    final revision = localizationRevision;
    final writeRevision = _consentWriteRevision;
    final resources = resourceRevision;
    final requestLanguage = language;
    _synchronizing = true;
    // Keep the existing form alive when returning from a legal document.
    // Unsaved choices survive only while the server document versions match.
    if (identity == null || consents == null) {
      _phase = SessionPhase.synchronizing;
    }
    _failure = null;
    _notify();
    try {
      final me = await _account.me(language: requestLanguage);
      if (!_canAuthorize(generation)) return false;
      if (identity != null && identity!.userId != me.userId) {
        await _invalidate(const ApiFailure(ApiFailureKind.sessionUncertain));
        return false;
      }
      final state = await _account.consents(requestLanguage);
      if (generation != _generation || _loggingOut || _disposed) return false;
      if (writeRevision != _consentWriteRevision ||
          revision != localizationRevision ||
          resources != resourceRevision) {
        return false;
      }
      _identity = me;
      _acceptConsents(state);
      _applyConsentPhase(state);
      return true;
    } on ApiFailure catch (error) {
      if (generation != _generation || _loggingOut || _disposed) return false;
      if (writeRevision != _consentWriteRevision ||
          revision != localizationRevision ||
          resources != resourceRevision) {
        return false;
      }
      if (hasSession) {
        _phase = error.kind == ApiFailureKind.secureStorage
            ? SessionPhase.storageFailure
            : SessionPhase.unavailable;
        _setFailure(error);
      }
      return false;
    } finally {
      _synchronizing = false;
      _notify();
    }
  }

  void _applyConsentPhase(ConsentState state) {
    // No local inference of profile/discovery readiness.
    _phase = state.onboardingComplete && state.requiredActions.isEmpty
        ? SessionPhase.ready
        : SessionPhase.needsConsents;
  }

  @override
  Future<void> saveConsents(
    Map<ConsentType, bool> changes,
    Iterable<PublicConsent> displayedDocuments,
  ) async {
    if (_disposed || !hasSession) {
      throw const ApiFailure(ApiFailureKind.unauthenticated);
    }
    if (_savingGeneration == _generation) {
      throw const ApiFailure(ApiFailureKind.conflict);
    }
    if (changes.isEmpty) return;
    if (retrySeconds > 0) throw failure!;
    final requestLanguage = language;
    final locale = localizationRevision;
    final decisions = ConsentDecision.fromChoices(changes, displayedDocuments);
    final positive = decisions
        .map((d) => d.document)
        .whereType<PublicConsent>()
        .toList();
    final generation = _generation;
    _savingGeneration = generation;
    _failure = null;
    void checkOwner() {
      if (!_canAuthorize(generation) || !hasSession) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
    }

    void publish(ConsentState state) {
      checkOwner();
      _consentWriteRevision++;
      _acceptConsents(state);
      _identity = MobileIdentity(identity!.userId, state.onboardingComplete);
      _applyConsentPhase(state);
      _notify();
    }

    ConsentReview review(ConsentState? state, [ApiFailure? cause]) {
      final changed = positive.where(
        (d) => state == null || !d.sameDocument(state.forType(d.type)),
      );
      return ConsentReview(
        (changed.isEmpty ? positive : changed).map((d) => d.type),
        cause: cause,
      );
    }

    try {
      if (positive.isNotEmpty) {
        final current = await _account.consents(requestLanguage);
        checkOwner();
        if (locale != localizationRevision) throw review(null);
        if (positive.any((d) => !d.sameDocument(current.forType(d.type)))) {
          publish(current);
          throw review(current);
        }
      }
      const unknown = ApiFailure(
        ApiFailureKind.unavailable,
        code: 'consent_result_unknown',
      );
      ConsentState result;
      try {
        result = await _account.consents(requestLanguage, changes: decisions);
      } on ApiFailure catch (error) {
        checkOwner();
        if (error.statusCode == 204) {
          // The transport skipped JSON decoding. Only a pure withdrawal can commit without a snapshot.
          if (positive.isNotEmpty || decisions.isEmpty) rethrow;
          _consentWriteRevision++;
          _resourceRevision++;
          _credentials.resetRequests();
          _consents = null;
          _consentFingerprint = null;
          _phase = SessionPhase.synchronizing;
          _notice = 'withdrawal_saved';
          _notify();
          try {
            final refreshed = await _account.consents(language);
            checkOwner();
            if (!decisions.every(
              (d) => d.confirmedBy(refreshed.forType(d.type)),
            )) {
              throw const ApiFailure(ApiFailureKind.invalidResponse);
            }
            publish(refreshed);
          } on ApiFailure catch (readError) {
            checkOwner();
            _phase = SessionPhase.unavailable;
            _setFailure(readError);
            _notify();
          }
          return;
        }
        final conflict =
            error.statusCode == 409 &&
            error.code == 'legal_document_version_conflict';
        final uncertain =
            error.kind == ApiFailureKind.network ||
            (error.kind == ApiFailureKind.timeout &&
                !error.isRequestBodyTimeout) ||
            error.kind == ApiFailureKind.invalidResponse ||
            error.kind == ApiFailureKind.server;
        if (!conflict && !uncertain) rethrow;
        // A lost response is reconciled with a read, never another PUT.
        final ConsentState current;
        try {
          current = await _account.consents(language);
        } on ApiFailure catch (readError) {
          checkOwner();
          diagnose(DiagnosticArea.session, readError.kind);
          if (conflict) throw review(null, error);
          throw unknown;
        }
        if (conflict) {
          publish(current);
          throw review(current, error);
        }
        result = current;
      }
      checkOwner();
      if (!decisions.every((d) => d.confirmedBy(result.forType(d.type)))) {
        throw unknown;
      }
      publish(result);
    } on ApiFailure catch (error) {
      if (_canAuthorize(generation) && hasSession) {
        _setFailure(error);
        _notify();
      }
      rethrow;
    } finally {
      if (_savingGeneration == generation) {
        _savingGeneration = null;
        if (_canAuthorize(generation) && locale != localizationRevision) {
          await _reloadLanguage();
          checkOwner();
        }
      }
    }
  }

  Future<void> _invalidate(ApiFailure reason) async {
    diagnose(DiagnosticArea.session, reason.kind);
    _generation++;
    _credentials.clear();
    _identity = null;
    _consents = null;
    _consentFingerprint = null;
    _failure = reason;
    final generation = _generation;
    _phase = SessionPhase.synchronizing;
    _notify();
    try {
      await _storage.write('signed_out');
      if (_disposed || generation != _generation) return;
      _phase = SessionPhase.signedOut;
    } on ApiFailure catch (error) {
      if (_disposed || generation != _generation) return;
      _phase = SessionPhase.storageFailure;
      _failure = error;
    }
    _notify();
  }

  @override
  Future<void> logout() =>
      _terminal ??
      (_logout ??= _performLogout().whenComplete(() {
        _logout = null;
      }));

  Future<void> _performLogout() async {
    _loggingOut = true;
    _credentials.sealForLogout();
    _notice = null;
    _identity = null;
    _consents = null;
    _phase = SessionPhase.synchronizing;
    _notify();
    // Queue the marker before waiting on any remote call. Both operations
    // are observed immediately, even if a pending rotation fails first.
    try {
      await Future.wait<void>([
        _storage.write('closing'),
        ?_credentials.rotation,
      ]);
    } on ApiFailure catch (error) {
      diagnose(DiagnosticArea.session, error.kind);
      // Still try remote revocation and the final signed-out write.
    }
    final tokens = _credentials.current;
    if (tokens != null) {
      try {
        await _revokeForLogout(tokens);
      } on ApiFailure catch (error) {
        diagnose(DiagnosticArea.session, error.kind);
      }
    }
    await _invalidate(const ApiFailure(ApiFailureKind.unauthenticated));
    if (phase == SessionPhase.signedOut) {
      _failure = null;
    }
    _loggingOut = false;
    _notify();
  }

  Future<void> _revokeForLogout(TokenPair tokens) async {
    try {
      await repository.logout(tokens);
    } on ApiFailure catch (error) {
      if (error.statusCode != 401 ||
          error.code != 'invalid_or_expired_access_token') {
        rethrow;
      }
      await _credentials.rotate(tokens.refreshToken);
      if (_credentials.current case final renewed? when !_disposed) {
        await repository.logout(renewed);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer.cancel();
    _credentials.cancelRequests();
    _languageChanges?.removeListener(_languageChanged);
    repository.api.close();
    super.dispose();
  }
}
