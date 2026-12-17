import 'dart:async';

import '../../../core/diagnostics.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../auth/domain/authenticated_session.dart';
import '../../drafts/application/draft_controller.dart';
import '../../drafts/data/message_intent.dart';
import '../data/message_models.dart';
import 'message_retry_scheduler.dart';

/// Immutable permission and transport for a single verified conversation.
class DeliveryGrant {
  const DeliveryGrant(
    this.id,
    this.allowsHistory,
    this.allowsSend,
    this.transmit,
  );
  final String id;
  final bool Function(DateTime) allowsHistory, allowsSend;
  final Future<ChatMessage> Function(MessageIntent, RequestCancellation)
  transmit;
}

bool messagingDenied(ApiFailure e) => const {
  'match_not_found',
  'match_expired',
  'messaging_not_available',
  'invalid_match_state',
  'match_blocked',
}.contains(e.code);

class DeliveryUpdate {
  const DeliveryUpdate(
    this.id, {
    this.confirmed,
    this.error,
    this.removed = false,
  });
  final String id;
  final ChatMessage? confirmed;
  final ApiFailure? error;
  final bool removed;
}

/// Session worker. A screen can observe a delivery but cannot own its lifetime.
final class MessageDelivery {
  MessageDelivery(
    this.drafts, {
    required this.lookup,
    required this.events,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    events.onSignal = signal;
    events.onState = (connected, failure) {
      // The hub synchronously reports its initial state when we subscribe.
      if (!_listening || !_enabled) return;
      if (!connected) {
        _connectionLost = true;
        _invalidateGrants();
      } else if (_connectionLost) {
        reconnect();
      }
    };
    drafts.session.addListener(_changed);
    _changed();
  }
  final DraftController drafts;
  final RealtimeSubscription events;
  final Future<List<DeliveryGrant>> Function(Set<String>, RequestCancellation)
  lookup;
  final DateTime Function() _now;
  final _updates = StreamController<DeliveryUpdate>.broadcast(sync: true);
  Stream<DeliveryUpdate> get updates => _updates.stream;
  final _grants = <String, DeliveryGrant>{};
  final _blocked = <String>{};
  final _retries = <String, MessageRetryScheduler>{};
  final _limited = <String, Timer>{};
  final _revoked = <String>{};
  late final _retryLookup = MessageRetryScheduler(
    onRetry: () => unawaited(_recover(_scope)),
  );
  bool _listening = false, _connectionLost = false;
  int _revision = 0;
  int get revision => _revision;

  void _listen() {
    if (_listening) return;
    events.start();
    _listening = true;
  }

  void _stop() {
    _listening = false;
    _connectionLost = false;
    events.stop();
    _debounce?.cancel();
    _retryLookup.reset();
    _recovering?.request.cancel();
    _recovering = null;
  }

  void _invalidateGrants() {
    _revision++;
    _grants.clear();
    _recovering?.request.cancel();
    _recovering = null;
  }

  Timer? _debounce;
  Duration _offset = Duration.zero;
  DateTime get _time => _now().toUtc().add(_offset);
  bool _foreground = true, _disposed = false;
  String? _key;
  RequestCancellation _scope = RequestCancellation();
  bool get _enabled =>
      !_disposed && _foreground && drafts.session.phase == SessionPhase.ready;
  late final _outbox = drafts.outbox;

  void _changed() {
    final key = drafts.session.phase == SessionPhase.ready
        ? drafts.session.resourceKey
        : null;
    if (_key == key) return;
    _key = key;
    _reset();
    _revoked.clear();
    _blocked.clear();
    _offset = Duration.zero;
    if (_enabled) unawaited(_restore(_scope));
  }

  void setForeground(bool value) {
    if (_foreground == value) return;
    _foreground = value;
    _reset();
    if (_enabled) unawaited(_restore(_scope));
  }

  void _reset() {
    _stop();
    _revision++;
    _scope.cancel();
    _scope = RequestCancellation();
    _outbox.quarantine();
    _grants.clear();
    for (final retry in _retries.values) {
      retry.cancel();
    }
    _retries.clear();
    for (final timer in _limited.values) {
      timer.cancel();
    }
    _limited.clear();
  }

  Future<void> _restore(RequestCancellation scope) async {
    await drafts.ready;
    if (scope.isCancelled || !_enabled || !drafts.loaded) return;
    await _recover(scope);
  }

  ({RequestCancellation request, Set<String> ids})? _recovering;

  DateTime? get lookupRetryAt {
    final until = _outbox.lookupNotBefore;
    return until != null && until.isAfter(_now()) ? until : null;
  }

  // Both the list view and the worker can receive the first 429.
  void deferLookup(DateTime? retryAt) {
    if (!_enabled || _outbox.pendingIds.isEmpty) return;
    final now = _now();
    final until = retryAt != null && retryAt.isAfter(now)
        ? retryAt
        : now.add(_retryLookup.nextDelay());
    _outbox.deferLookup(until);
    _debounce?.cancel();
    _recovering?.request.cancel();
    _recovering = null;
    _retryLookup.defer(until.difference(now));
    unawaited(drafts.flush());
  }

  // The lookup is one paginated endpoint for the account, not one request
  // per recipient. All triggers go through the same deadline and single flight.
  Future<void> _recover(RequestCancellation scope, {String? retryId}) async {
    if (scope.isCancelled ||
        !_enabled ||
        _recovering != null ||
        _retryLookup.isActive) {
      return;
    }
    final ids = _outbox.pendingIds
        .where((id) => !_grants.containsKey(id) && !_blocked.contains(id))
        .toSet();
    if (ids.isEmpty) return;
    _listen();
    if (lookupRetryAt case final until?) {
      _retryLookup.defer(until.difference(_now()));
      return;
    }
    final request = RequestCancellation.linked(scope);
    _recovering = (request: request, ids: ids);
    try {
      // A late send failure can invalidate one recipient during pagination.
      // Keep the lookup input stable while narrowing which results can apply.
      final grants = await lookup(Set.unmodifiable(ids), request);
      if (request.isCancelled) return;
      _retryLookup.reset();
      final found = {for (final grant in grants) grant.id: grant};
      for (final id in ids.toList()) {
        if (request.isCancelled) return;
        if (!_outbox.pendingIds.contains(id) || _blocked.contains(id)) continue;
        final grant = found[id];
        if (grant == null) {
          revoke(id);
          continue;
        }
        _accept(grant);
      }
      if (request.isCancelled) return;
      _resume(except: retryId);
      // A new conversation can join while pagination is already in progress.
      if (_outbox.pendingIds.any(
        (id) =>
            !ids.contains(id) &&
            !_grants.containsKey(id) &&
            _retries[id]?.isActive != true,
      )) {
        scheduleMicrotask(() => unawaited(_recover(scope)));
      }
    } on ApiFailure catch (error) {
      if (request.isCancelled) return;
      diagnose(DiagnosticArea.delivery, error.kind);
      if (error.kind == ApiFailureKind.rateLimited) {
        deferLookup(error.retryAt);
      } else if (MessageRetryScheduler.isRecoverable(error) ||
          error.kind == ApiFailureKind.cancelled) {
        // A write can invalidate the list snapshot while this owner is still
        // live. Lifecycle cancellations already returned above.
        _retryLookup.schedule();
      }
      return;
    } finally {
      request.detach();
      if (identical(_recovering?.request, request)) _recovering = null;
    }
    // A caller awaiting retry() waits for its own send, never for other chats.
    if (retryId != null && !scope.isCancelled) await _deliver(retryId);
  }

  void updateServerTime(DateTime server) {
    _offset = server.difference(_now().toUtc());
  }

  void signal(MobileSignal signal) {
    if (!_enabled) return;
    if (signal.serverTime case final server?) updateServerTime(server);
    if (signal.ended && signal.matchId != null) {
      revoke(signal.matchId!);
    } else if (signal.type == 'matches.invalidated') {
      _scope.cancel();
      _scope = RequestCancellation();
      _outbox.quarantine();
      _invalidateGrants();
      _debounce?.cancel();
      if (_outbox.pendingIds.isNotEmpty && !_retryLookup.isActive) {
        _debounce = Timer(
          const Duration(milliseconds: 300),
          () => unawaited(_recover(_scope)),
        );
      }
    } else if (signal.type == 'connected' && _connectionLost) {
      reconnect();
    }
  }

  void reconnect() {
    if (!_enabled || _outbox.pendingIds.isEmpty) return;
    _connectionLost = false;
    // A retry may have started a lookup while the stream was disconnected.
    _invalidateGrants();
    // The hub publishes state before the connected frame. Wait for all views
    // to invalidate their list snapshots, coalescing any further transitions.
    final scope = _scope, revision = _revision;
    scheduleMicrotask(() {
      if (scope.isCancelled || _connectionLost || revision != _revision) return;
      for (final retry in _retries.values.toList()) {
        retry.retryOnReconnect();
      }
      unawaited(_recover(scope));
    });
  }

  void authorize(DeliveryGrant grant, {int? readRevision}) {
    if (_outbox.pendingIds.contains(grant.id) &&
        (readRevision != _revision ||
            _recovering != null ||
            _connectionLost ||
            lookupRetryAt != null ||
            _retryLookup.isActive)) {
      return;
    }
    _accept(grant);
  }

  void _accept(DeliveryGrant grant) {
    final id = grant.id;
    if (!_enabled || _revoked.contains(id) || _blocked.contains(id)) return;
    if (!grant.allowsHistory(_time)) {
      revoke(id, permanent: false);
      return;
    }
    _outbox.authorize(id);
    if (_outbox.pendingFor(id) != null) _grants[id] = grant;
  }

  bool revoked(String id) => _revoked.contains(id);

  void quarantine(String id) {
    _grants.remove(id);
    _outbox.quarantineMatch(id);
    _retries[id]?.cancel();
  }

  void freeze(String id) {
    _blocked.add(id);
    quarantine(id);
  }

  void revoke(String id, {bool permanent = true}) {
    if (permanent) _revoked.add(id);
    _blocked.remove(id);
    _outbox.forget(id);
    _finish(id);
    unawaited(drafts.flush());
  }

  void _finish(String id) {
    _grants.remove(id);
    _retries.remove(id)?.cancel();
    _limited.remove(id)?.cancel();
    if (_outbox.pendingIds.isEmpty) _stop();
  }

  bool _allowed(String id) =>
      _enabled &&
      drafts.loaded &&
      !_blocked.contains(id) &&
      !_revoked.contains(id) &&
      !_limited.containsKey(id) &&
      _grants[id]?.allowsSend(_time) == true;

  Future<void> submit(DeliveryGrant grant, String text) async {
    final id = grant.id;
    if (!_enabled ||
        !drafts.loaded ||
        _blocked.contains(id) ||
        _revoked.contains(id) ||
        !grant.allowsSend(_time) ||
        validateMessage(text) != null) {
      return;
    }
    final queued = _outbox.pendingIds.contains(id);
    final uncertain =
        _connectionLost ||
        _recovering != null ||
        _retryLookup.isActive ||
        lookupRetryAt != null ||
        _debounce?.isActive == true;
    if (!_outbox.prepare(id, text)) {
      _updates.add(
        DeliveryUpdate(
          id,
          error: const ApiFailure(ApiFailureKind.secureStorage),
        ),
      );
      return;
    }
    if (_outbox.pendingFor(id) == null) return;
    if (!queued && !uncertain) _grants[id] = grant;
    _listen();
    if (!_grants.containsKey(id) ||
        _outbox.failureFor(id) != null ||
        _outbox.sending(id)) {
      _updates.add(DeliveryUpdate(id));
      final scope = _scope;
      if (!queued && uncertain) unawaited(_recover(_scope));
      if (!await drafts.flush() && !scope.isCancelled) {
        _updates.add(
          DeliveryUpdate(
            id,
            error: const ApiFailure(ApiFailureKind.secureStorage),
          ),
        );
      }
      return;
    }
    await _deliver(id);
  }

  void resume() => _resume();

  void _resume({String? except}) {
    for (final id in _grants.keys.toList()) {
      if (id == except) continue;
      final error = _outbox.failureFor(id);
      if (error == null ||
          error.kind == ApiFailureKind.cancelled ||
          (error.kind == ApiFailureKind.rateLimited &&
              error.retryAt?.isAfter(_now()) == false)) {
        unawaited(_deliver(id));
      } else if (MessageRetryScheduler.isRecoverable(error)) {
        _schedule(id);
      }
    }
  }

  Future<void> retry(String id) {
    _retries[id]?.reset();
    return _retrySend(id);
  }

  Future<void> _retrySend(String id) async {
    if (!_enabled ||
        _blocked.contains(id) ||
        _limited.containsKey(id) ||
        !_outbox.pendingIds.contains(id)) {
      return;
    }
    if (!_grants.containsKey(id)) {
      _outbox.clearFailure(id);
      await _recover(_scope, retryId: id);
    } else {
      await _deliver(id);
    }
  }

  void _schedule(String id) {
    (_retries[id] ??= MessageRetryScheduler(
      onRetry: () => unawaited(_retrySend(id)),
    )).schedule();
  }

  Future<bool> _retire(
    MessageIntent intent,
    DeliveryUpdate result,
    RequestCancellation scope,
  ) async {
    _outbox.acknowledge(intent.matchId, intent);
    _retries[intent.matchId]?.reset();
    _updates.add(result);
    final persisted = await drafts.flush();
    if (scope.isCancelled) return false;
    if (!persisted) {
      _updates.add(
        DeliveryUpdate(
          intent.matchId,
          error: const ApiFailure(ApiFailureKind.secureStorage),
        ),
      );
    }
    return persisted;
  }

  Future<void> _deliver(String id) async {
    if (!_allowed(id) || _outbox.pendingFor(id) == null) return;
    final scope = _outbox.claim(id, _scope);
    if (scope == null) return;
    _outbox.clearFailure(id);
    _updates.add(DeliveryUpdate(id));
    try {
      while (!scope.isCancelled && _allowed(id)) {
        final next = _outbox.pendingFor(id);
        if (next == null) break;
        try {
          if (!await drafts.flush()) {
            throw const ApiFailure(ApiFailureKind.secureStorage);
          }
          if (scope.isCancelled ||
              !_allowed(id) ||
              !identical(next, _outbox.pendingFor(id))) {
            return;
          }
          final grant = _grants[id];
          if (grant == null) return;
          final message = await grant.transmit(next, scope);
          if (scope.isCancelled) return;
          if (!await _retire(
            next,
            DeliveryUpdate(id, confirmed: message),
            scope,
          )) {
            return;
          }
        } on ApiFailure catch (error) {
          if (scope.isCancelled) return;
          diagnose(DiagnosticArea.delivery, error.kind);
          if (error.kind == ApiFailureKind.network ||
              error.kind == ApiFailureKind.timeout) {
            _revision++;
            _recovering?.ids.remove(id);
            _grants.remove(id);
          }
          if (error.statusCode == 409 &&
              error.code == 'idempotency_key_conflict') {
            // This key cannot represent this payload. Retire only that intent
            // from the durable queue, never turn it into a new submission.
            if (!await _retire(next, DeliveryUpdate(id, error: error), scope)) {
              return;
            }
            continue;
          }
          _outbox.fail(id, next, error);
          final denied = messagingDenied(error);
          if (denied) {
            revoke(id);
          } else if (error.retryAt case final until?
              when error.kind == ApiFailureKind.rateLimited &&
                  until.isAfter(_now())) {
            _limited[id] = Timer(until.difference(_now()), () {
              _limited.remove(id);
              unawaited(_retrySend(id));
            });
          } else if (MessageRetryScheduler.isRecoverable(error)) {
            _schedule(id);
          }
          _updates.add(DeliveryUpdate(id, error: error, removed: denied));
          return;
        }
      }
    } finally {
      _outbox.release(id, scope);
      if (!scope.isCancelled) {
        if (_outbox.pendingFor(id) == null) _finish(id);
        _updates.add(DeliveryUpdate(id));
      }
    }
  }

  void dispose() {
    _disposed = true;
    drafts.session.removeListener(_changed);
    _reset();
    events.dispose();
    unawaited(_updates.close());
  }
}
