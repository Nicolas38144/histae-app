import 'dart:async';

import '../../../core/network/api_failure.dart';

/// Owns the bounded network retry policy; the caller checks access before sending.
final class MessageRetryScheduler {
  MessageRetryScheduler({required this.onRetry});
  final void Function() onRetry;
  static const _delays = [2, 5, 10, 20];
  Timer? _timer;
  int _attempt = 0;

  bool get isActive => _timer?.isActive == true;

  static bool isRecoverable(ApiFailure? error) => switch (error?.kind) {
    ApiFailureKind.network ||
    ApiFailureKind.timeout ||
    ApiFailureKind.server ||
    ApiFailureKind.unavailable => true,
    _ => false,
  };

  // Invalid or absent Retry-After uses the same steps, capped at 20s.
  Duration nextDelay() {
    final delay = Duration(
      seconds: _delays[_attempt.clamp(0, _delays.length - 1)],
    );
    if (_attempt < _delays.length) _attempt++;
    return delay;
  }

  void defer(Duration remaining) {
    if (isActive) return;
    // Keep platform timers in range. The owner checks the absolute deadline
    // again on each wake-up, including after suspension.
    const chunk = Duration(days: 1);
    _timer = Timer(remaining > chunk ? chunk : remaining, onRetry);
  }

  void schedule() {
    if (isActive || _attempt >= _delays.length) return;
    defer(nextDelay());
  }

  // Reconnection can bring a scheduled retry forward, without granting
  // a fresh budget each time the connection drops.
  void retryOnReconnect() {
    if (!isActive) return;
    cancel();
    onRetry();
  }

  void cancel() => _timer?.cancel();

  void reset() {
    cancel();
    _attempt = 0;
  }
}
