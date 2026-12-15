import 'dart:async';

import '../data/discovery_models.dart';

/// Use the earliest credible estimate for each server deadline.
final class DiscoveryExpiry {
  DiscoveryExpiry(this._now, this._elapsed, this.onExpiry);
  final DateTime Function() _now;
  final Duration Function() _elapsed;
  final void Function() onExpiry;
  Timer? _expiryTimer;
  DateTime? _checkedExpiry, _timedDeadline, _wallExpiry;
  Duration? _expiresAt;
  bool _serverTimed = false;
  void cancel() => _expiryTimer?.cancel();
  void checked(DiscoveryStatus? status) =>
      _checkedExpiry = status?.discoveryUntil;
  void reset() {
    cancel();
    _checkedExpiry = null;
    _timedDeadline = null;
    _wallExpiry = null;
    _serverTimed = false;
    _expiresAt = null;
  }

  Duration? get _timeUntilExpiry {
    final end = _expiresAt;
    final wall = _wallExpiry;
    if (end == null || wall == null) return null;
    final elapsedRemaining = end - _elapsed();
    // The wall clock can account for device sleep on platforms whose
    // monotonic clock stops in suspend. A rollback never increases the budget.
    final wallRemaining = wall.difference(_now().toUtc());
    return elapsedRemaining < wallRemaining ? elapsedRemaining : wallRemaining;
  }

  bool reached(DiscoveryStatus? status) =>
      status?.ready == true &&
      (_checkedExpiry == status?.discoveryUntil ||
          (_timeUntilExpiry ?? Duration.zero) <= Duration.zero);

  void accept(DiscoveryStatus next, Duration readStarted) {
    if (next.discoveryUntil case final deadline?) {
      // The HTTP Date comes from the response. Counting time from the start
      // of the read also accounts for the follow-up profile reads.
      final elapsed = _elapsed();
      final now = _now().toUtc();
      final sameDeadline = _timedDeadline == deadline;
      final estimate = next.serverDate == null
          ? elapsed + deadline.difference(now)
          : readStarted + deadline.difference(next.serverDate!);
      if (!sameDeadline ||
          (next.serverDate != null && !_serverTimed) ||
          _expiresAt == null ||
          estimate < _expiresAt!) {
        _expiresAt = estimate;
      }
      if (!sameDeadline || next.serverDate != null) {
        _wallExpiry = now.add(_expiresAt! - elapsed);
      }
      if (next.serverDate != null && _expiresAt! > elapsed) {
        // A trusted read can correct an early wall-clock expiry.
        _checkedExpiry = null;
      }
      _timedDeadline = deadline;
      _serverTimed = next.serverDate != null || (sameDeadline && _serverTimed);
    }
  }

  void arm(DiscoveryStatus? status) {
    _expiryTimer?.cancel();
    final deadline = status?.discoveryUntil;
    final wait = _timeUntilExpiry;
    if (status?.ready != true ||
        deadline == null ||
        deadline == _checkedExpiry ||
        wait == null) {
      return;
    }
    _expiryTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (!reached(status)) {
        arm(status);
        return;
      }
      onExpiry();
    });
  }
}
