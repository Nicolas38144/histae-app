import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../data/auth_repository.dart';
import '../data/session_vault.dart';
import '../domain/authenticated_session.dart';

/// Owns the sole live token pair, sealed refresh attempt and in-flight rotation.
/// Account transitions and presentation of a failed recovery belong to the session.
final class SessionCredentials {
  SessionCredentials(
    this.repository,
    this._storage, {
    required this.generation,
    required this.canAuthorize,
    required this.invalidate,
    required this.onUnavailable,
    required this.cooldown,
  });
  final AuthRepository repository;
  final SessionStorage _storage;
  final int Function() generation;
  final bool Function(int) canAuthorize;
  final Future<void> Function(ApiFailure) invalidate;
  final void Function(ApiFailure) onUnavailable;
  final ApiFailure? Function() cooldown;
  TokenPair? _tokens;
  SessionRecord? _pendingRefresh;
  Future<void>? _rotation;
  RequestCancellation _scope = RequestCancellation();
  bool _closingLocally = false;

  TokenPair? get current => _tokens;
  bool get recovering => _pendingRefresh != null;
  Future<void>? get rotation => _rotation;
  void sealForLogout() {
    _closingLocally = true;
    cancelRequests();
  }

  void cancelRequests() => _scope.cancel();
  void resetRequests() {
    cancelRequests();
    _scope = RequestCancellation();
  }

  void clear() {
    _tokens = null;
    _pendingRefresh = null;
    resetRequests();
  }

  void establish(TokenPair tokens) {
    resetRequests();
    _closingLocally = false;
    _tokens = tokens;
  }

  Future<void> restore(SessionRecord record) {
    if (record.phase == 'refreshing') _pendingRefresh = record;
    return rotate(record.refreshToken!);
  }

  int get _generation => generation();

  Future<void> rotate(String refresh) {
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
          SessionRecord(_storage.origin, 'refreshing', refresh, newUuidV4());
      if (!_closingLocally) {
        await _storage.write(
          'refreshing',
          attempt.refreshToken,
          attempt.attemptId,
          generation,
        );
      }
      if (!_storage.current(generation)) {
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
      if (!_storage.current(generation)) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      _pendingRefresh = null;
      _tokens = next; // Publish access only after the replacement is durable.
    } on ApiFailure catch (error) {
      if (!_storage.current(generation)) rethrow;
      final rejected =
          error.statusCode == 401 || error.code == 'account_unavailable';
      if (_pendingRefresh != null && !rejected) {
        onUnavailable(error);
      } else {
        await invalidate(error);
      }
      rethrow;
    }
  }

  // Repositories opt in only after a definitive expired-access 401. Never
  // replay a mutation after a timeout or a lost response.
  // A revoked session (authentication_required) is closed, never refreshed.

  Future<T> authorized<T>(
    Future<T> Function(String bearer, RequestCancellation session) call, {
    ReplayPolicy replay = ReplayPolicy.read,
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
    if (!canAuthorize(generation)) {
      throw const ApiFailure(ApiFailureKind.unauthenticated);
    }
    if (_pendingRefresh case final pending?) {
      if (cooldown() case final failure?) throw failure;
      await rotate(pending.refreshToken!);
    }
    final used = _tokens;
    if (used == null || !canAuthorize(generation)) {
      throw const ApiFailure(ApiFailureKind.unauthenticated);
    }
    Future<T> send(TokenPair tokens) async {
      if (scope.isCancelled || (cancellation?.isCancelled ?? false)) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      final result = await call(tokens.accessToken, scope);
      if (scope.isCancelled ||
          !canAuthorize(generation) ||
          cancellation?.isCancelled == true) {
        if (result is ApiEventStream) result.close();
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      return result;
    }

    try {
      return await send(used);
    } on ApiFailure catch (error) {
      if (!canAuthorize(generation)) rethrow;
      if (scope.isCancelled) throw const ApiFailure(ApiFailureKind.cancelled);
      if (error.statusCode == 401 &&
          error.code == 'invalid_or_expired_access_token' &&
          replay != ReplayPolicy.never) {
        if (cancellation?.isCancelled == true) {
          throw const ApiFailure(ApiFailureKind.cancelled);
        }
        if (_tokens?.accessToken == used.accessToken) {
          await rotate(used.refreshToken);
        }
        if (_tokens == null || !canAuthorize(generation)) {
          rethrow;
        }
        try {
          return await send(_tokens!);
        } on ApiFailure catch (again) {
          if (!scope.isCancelled &&
              canAuthorize(generation) &&
              (again.statusCode == 401 ||
                  again.code == 'account_unavailable')) {
            await invalidate(again);
          }
          rethrow;
        }
      }
      if (error.statusCode == 401 &&
          error.code == 'invalid_or_expired_access_token' &&
          replay == ReplayPolicy.never) {
        rethrow;
      }
      if (error.statusCode == 401 || error.code == 'account_unavailable') {
        await invalidate(error);
      }
      rethrow;
    }
  }
}
