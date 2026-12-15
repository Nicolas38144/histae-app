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
    events.onState = (connected, _) {
      if (connected) reconnect();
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
    events.stop();
    _debounce?.cancel();
    _retryLookup.reset();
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

  RequestCancellation? _recovering;
  Future<void> _recover(RequestCancellation scope) async {
    if (scope.isCancelled || !_enabled) return;
    final ids = _outbox.pendingIds
        .where((id) => !_grants.containsKey(id))
        .toSet();
    if (ids.isEmpty || identical(_recovering, scope)) return;
    _recovering = scope;
    events.start();
    try {
      final grants = await lookup(ids, scope);
      if (scope.isCancelled) return;
      _retryLookup.reset();
      for (final grant in grants) {
        ids.remove(grant.id);
        if (!_grants.containsKey(grant.id)) authorize(grant);
      }
      for (final id in ids) {
        if (!_grants.containsKey(id)) revoke(id);
      }
      resume();
    } on ApiFailure catch (error) {
      if (scope.isCancelled) return;
      if (MessageRetryScheduler.isRecoverable(error)) _retryLookup.schedule();
    } finally {
      if (identical(_recovering, scope)) _recovering = null;
    }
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
      _grants.clear();
      _debounce?.cancel();
      if (_outbox.pendingIds.isNotEmpty) {
        _debounce = Timer(
          const Duration(milliseconds: 300),
          () => unawaited(_recover(_scope)),
        );
      }
    } else if (signal.type == 'connected') {
      unawaited(_recover(_scope));
    }
  }

  void reconnect() {
    for (final retry in _retries.values.toList()) {
      retry.retryOnReconnect();
    }
    _retryLookup.retryOnReconnect();
  }

  void authorize(DeliveryGrant grant) {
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
    if (_outbox.pendingIds.isEmpty) events.stop();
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
    _grants[id] = grant;
    events.start();
    if (_outbox.failureFor(id) != null || _outbox.sending(id)) {
      _updates.add(DeliveryUpdate(id));
      final scope = _scope;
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

  void resume() {
    for (final id in _grants.keys.toList()) {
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
    return _deliver(id);
  }

  void _schedule(String id) {
    (_retries[id] ??= MessageRetryScheduler(
      onRetry: () => unawaited(_deliver(id)),
    )).schedule();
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
          _outbox.acknowledge(id, next);
          _retries[id]?.reset();
          _updates.add(DeliveryUpdate(id, confirmed: message));
          if (!await drafts.flush() && !scope.isCancelled) {
            _updates.add(
              DeliveryUpdate(
                id,
                error: const ApiFailure(ApiFailureKind.secureStorage),
              ),
            );
            return;
          }
        } on ApiFailure catch (error) {
          if (scope.isCancelled) return;
          diagnose(DiagnosticArea.delivery, error.kind);
          _outbox.fail(id, next, error);
          final denied = messagingDenied(error);
          if (denied) {
            revoke(id);
          } else if (error.retryAt case final until?
              when error.kind == ApiFailureKind.rateLimited &&
                  until.isAfter(_now())) {
            _limited[id] = Timer(until.difference(_now()), () {
              _limited.remove(id);
              unawaited(_deliver(id));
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
