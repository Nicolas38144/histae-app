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
    unawaited(_reloadLanguage());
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
    _localizedReads++;
    _notify();
    try {
      final state = await _account.consents(requestLanguage);
      if (_disposed ||
          generation != _generation ||
          revision != localizationRevision) {
        return;
      }
      _acceptConsents(state);
      _applyConsentPhase(state);
    } on ApiFailure catch (error) {
      if (!_disposed &&
          hasSession &&
          generation == _generation &&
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
  TokenPair? _tokens;
  SessionRecord? _pendingRefresh;
  late final _account = AccountApi(this, repository.api);
  late final _storage = SessionStorage(
    _vault,
    _origin,
    (generation) => !_disposed && generation == _generation,
  );
  RequestCancellation _scope = RequestCancellation();
  Future<void>? _start;
  Future<void>? _sync;
  Future<void>? _rotation;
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
  bool _closingLocally = false;
  bool _establishing = false;
  bool _saving = false;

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
    RequestCancellation? cancellation,
  }) => repository.api.getJson(path, cancellation: cancellation);

  @override
  bool get hasSession =>
      (_tokens != null || _pendingRefresh != null) && !_loggingOut;

  @override
  bool get eventsEnabled =>
      !_disposed && hasSession && phase == SessionPhase.ready;

  bool get hasPendingRefresh => _pendingRefresh != null;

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
        if (record.phase == 'refreshing') _pendingRefresh = record;
        await _rotate(record.refreshToken!);
        if (hasSession) await synchronize();
      }
    } on ApiFailure catch (error) {
      if (stale()) return;
      if (_pendingRefresh != null) {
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
        _rotation != null ||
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
      _scope.cancel();
      _scope = RequestCancellation();
      _tokens = tokens;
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

  Future<void> _rotate(String refresh) {
    if (_rotation case final pending?) return pending;
    final task = _performRotation(refresh);
    _rotation = task;
    return task.whenComplete(() {
      if (identical(_rotation, task)) _rotation = null;
    });
  }

  Future<void> _performRotation(String refresh) async {
    final generation = _generation;
    try {
      // Persist before sending, including on restart. Never generate another
      // attempt key for a credential whose first result could have been lost.
      final attempt =
          _pendingRefresh ??
          SessionRecord(_origin, 'refreshing', refresh, newUuidV4());
      if (!_closingLocally) {
        await _storage.write(
          'refreshing',
          attempt.refreshToken,
          attempt.attemptId,
          generation,
        );
      }
      if (_disposed || generation != _generation) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      _pendingRefresh = attempt;
      final next = await repository.refresh(
        attempt.refreshToken!,
        attemptId: attempt.attemptId!,
      );
      // A late rotation may supply the last credentials for remote logout,
      // but must never overwrite a local closing marker.
      if (!_closingLocally) {
        await _storage.write('ready', next.refreshToken, null, generation);
      }
      if (_disposed || generation != _generation) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      _pendingRefresh = null;
      _tokens = next; // Publish access only after the replacement is durable.
    } on ApiFailure catch (error) {
      if (_disposed || generation != _generation) rethrow;
      final rejected =
          error.statusCode == 401 || error.code == 'account_unavailable';
      if (_pendingRefresh != null && !rejected) {
        // No authenticated screen is shown while recovery is unresolved. Keep
        // the sealed attempt for an explicit retry or the next foreground/start.
        _phase = error.kind == ApiFailureKind.secureStorage
            ? SessionPhase.storageFailure
            : SessionPhase.unavailable;
        _setFailure(error);
        _notify();
      } else {
        await _invalidate(error);
      }
      rethrow;
    }
  }

  bool _canAuthorize(int generation) =>
      !_disposed && !_loggingOut && generation == _generation;

  // Repositories opt in only after a definitive expired-access 401. Never
  // replay a mutation after a timeout or a lost response.
  // A revoked session (authentication_required) is closed, never refreshed.

  Future<T> _authorized<T>(
    Future<T> Function(String bearer, RequestCancellation session) call, {
    bool replayAfterRefresh = true,
    RequestCancellation? cancellation,
  }) async {
    final generation = _generation;
    final scope = _scope;
    if (cancellation?.isCancelled == true) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
    if (_rotation case final pending?) await pending;
    // A sealed refresh can still be in memory during terminal closure.
    // Recovering it here would overwrite the durable closing marker.
    if (!_canAuthorize(generation)) {
      throw const ApiFailure(ApiFailureKind.unauthenticated);
    }
    if (_pendingRefresh case final pending?) {
      if (retrySeconds > 0) throw failure!;
      await _rotate(pending.refreshToken!);
    }
    final used = _tokens;
    if (used == null || !_canAuthorize(generation)) {
      throw const ApiFailure(ApiFailureKind.unauthenticated);
    }
    Future<T> send(TokenPair tokens) async {
      if (scope.isCancelled || (cancellation?.isCancelled ?? false)) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      final result = await call(tokens.accessToken, scope);
      if (scope.isCancelled ||
          !_canAuthorize(generation) ||
          cancellation?.isCancelled == true) {
        if (result is ApiEventStream) result.close();
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      return result;
    }

    try {
      return await send(used);
    } on ApiFailure catch (error) {
      if (!_canAuthorize(generation)) rethrow;
      if (scope.isCancelled) throw const ApiFailure(ApiFailureKind.cancelled);
      if (error.statusCode == 401 &&
          error.code == 'invalid_or_expired_access_token' &&
          replayAfterRefresh) {
        if (cancellation?.isCancelled == true) {
          throw const ApiFailure(ApiFailureKind.cancelled);
        }
        if (_tokens?.accessToken == used.accessToken) {
          await _rotate(used.refreshToken);
        }
        if (_tokens == null || !_canAuthorize(generation)) {
          rethrow;
        }
        try {
          return await send(_tokens!);
        } on ApiFailure catch (again) {
          if (!scope.isCancelled &&
              _canAuthorize(generation) &&
              (again.statusCode == 401 ||
                  again.code == 'account_unavailable')) {
            await _invalidate(again);
          }
          rethrow;
        }
      }
      if (error.statusCode == 401 || error.code == 'account_unavailable') {
        await _invalidate(error);
      }
      rethrow;
    }
  }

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
    required bool replayAfterRefresh,
    RequestCancellation? cancellation,
    void Function(DateTime)? onServerDate,
  }) {
    final requestLanguage = language ?? this.language;
    return _authorized(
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
      replayAfterRefresh: replayAfterRefresh,
      cancellation: cancellation,
    );
  }

  @override
  Future<ApiEventStream> openEvents(RequestCancellation cancellation) =>
      _authorized(
        (bearer, scope) => _account.events(bearer, cancellation, scope),
        cancellation: cancellation,
      );

  @override
  Future<ApiDownload> openDataExport(
    RequestCancellation cancellation, {
    String? assistedExportId,
  }) => _authorized(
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
      final tokens = _tokens;
      if (tokens != null &&
          tokens.accessExpiresWithin(
            const Duration(seconds: 15),
            serverDate ?? DateTime.now(),
          )) {
        await _rotate(tokens.refreshToken);
        if (_disposed || !hasSession || generation != _generation) return;
      }
    }
    _loggingOut = true;
    try {
      await _rotation;
    } on ApiFailure {
      if (action != 'current') {
        _loggingOut = false;
        rethrow;
      }
    }
    if (_tokens == null || _disposed || generation != _generation) {
      _loggingOut = false;
      return;
    }
    _scope.cancel();
    _phase = SessionPhase.synchronizing;
    _resourceRevision++;
    _notify();
    final used = _tokens!;
    try {
      await _storage.write('closing');
    } on ApiFailure catch (e) {
      _generation++;
      _tokens = null;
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
    final fingerprint = state.consents
        .map(
          (c) =>
              '${c.type.name}:${c.granted}:${c.documentVersion}:${c.requiredVersion}',
        )
        .join('|');
    if (_consentFingerprint != null && _consentFingerprint != fingerprint) {
      _resourceRevision++;
      _scope.cancel();
      _scope = RequestCancellation();
    }
    _consentFingerprint = fingerprint;
    _consents = state;
  }

  @override
  Future<void> synchronize() {
    if (_sync case final pending?) return pending;
    final task = _synchronize();
    _sync = task;
    return task.whenComplete(() {
      if (identical(_sync, task)) _sync = null;
    });
  }

  Future<void> _synchronize() async {
    if (!hasSession || _disposed || retrySeconds > 0) return;
    final generation = _generation;
    final revision = localizationRevision;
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
      if (!_canAuthorize(generation)) return;
      if (identity != null && identity!.userId != me.userId) {
        await _invalidate(const ApiFailure(ApiFailureKind.sessionUncertain));
        return;
      }
      final state = await _account.consents(requestLanguage);
      if (generation != _generation || _loggingOut || _disposed) return;
      if (revision != localizationRevision || resources != resourceRevision) {
        return;
      }
      _identity = me;
      _acceptConsents(state);
      _applyConsentPhase(state);
    } on ApiFailure catch (error) {
      if (generation != _generation || _loggingOut || _disposed) return;
      if (revision != localizationRevision || resources != resourceRevision) {
        return;
      }
      if (hasSession) {
        _phase = error.kind == ApiFailureKind.secureStorage
            ? SessionPhase.storageFailure
            : SessionPhase.unavailable;
        _setFailure(error);
      }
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
    Map<ConsentType, String> displayedVersions, {
    Map<ConsentType, PublicConsent>? displayedDocuments,
  }) async {
    if (_disposed || !hasSession) {
      throw const ApiFailure(ApiFailureKind.unauthenticated);
    }
    if (_saving) throw const ApiFailure(ApiFailureKind.conflict);
    if (changes.isEmpty) return;
    if (retrySeconds > 0) throw failure!;
    final requestLanguage = language;
    final documents =
        displayedDocuments ??
        {
          for (final consent in consents?.consents ?? <PublicConsent>[])
            consent.type: consent,
        };
    _saving = true;
    _failure = null;
    final generation = _generation;
    try {
      final current = await _account.consents(requestLanguage);
      if (!_canAuthorize(generation)) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      if (requestLanguage != language ||
          changes.keys.any((type) {
            final next = current.consents.firstWhere((c) => c.type == type);
            final shown = documents[type];
            return next.requiredVersion != displayedVersions[type] ||
                shown == null ||
                next.documentUrl != shown.documentUrl ||
                next.documentLanguage != shown.documentLanguage;
          })) {
        if (requestLanguage == language) {
          _acceptConsents(current);
          _applyConsentPhase(current);
          _notify();
        }
        throw const ApiFailure(
          ApiFailureKind.conflict,
          code: 'legal_documents_changed',
        );
      }
      final state = await _account.consents(requestLanguage, changes: changes);
      if (generation != _generation || _loggingOut || _disposed) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      if (requestLanguage != language) {
        await _reloadLanguage();
        return;
      }
      _acceptConsents(state);
      _identity = MobileIdentity(identity!.userId, state.onboardingComplete);
      _applyConsentPhase(state);
      _notify();
    } on ApiFailure catch (error) {
      if (generation == _generation && hasSession) {
        _setFailure(error);
        _notify();
      }
      rethrow;
    } finally {
      _saving = false;
    }
  }

  Future<void> _invalidate(ApiFailure reason) async {
    diagnose(DiagnosticArea.session, reason.kind);
    _generation++;
    _scope.cancel();
    _scope = RequestCancellation();
    _tokens = null;
    _pendingRefresh = null;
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
    _closingLocally = true;
    _notice = null;
    _identity = null;
    _consents = null;
    _scope.cancel();
    _phase = SessionPhase.synchronizing;
    _notify();
    // Queue the marker before waiting on any remote call. Both operations
    // are observed immediately, even if a pending rotation fails first.
    try {
      await Future.wait<void>([_storage.write('closing'), ?_rotation]);
    } on ApiFailure catch (error) {
      diagnose(DiagnosticArea.session, error.kind);
      // Still try remote revocation and the final signed-out write.
    }
    final tokens = _tokens;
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
    _closingLocally = false;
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
      await _rotate(tokens.refreshToken);
      if (_tokens case final renewed? when !_disposed) {
        await repository.logout(renewed);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer.cancel();
    _scope.cancel();
    _languageChanges?.removeListener(_languageChanged);
    repository.api.close();
    super.dispose();
  }
}
