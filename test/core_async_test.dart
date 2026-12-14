import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/async/serial_executor.dart';
import 'package:histae_app/core/network/request_cancellation.dart';
import 'package:histae_app/core/network/retry_after.dart';

void main() {
  test('linked requests detach on completion and cancel from either owner', () {
    final session = RequestCancellation(), page = RequestCancellation();
    final done = RequestCancellation.linked(session, page)..detach();
    final active = RequestCancellation.linked(session, page);
    final other = RequestCancellation.linked(session);
    page.cancel();
    expect(active.isCancelled, isTrue);
    expect(other.isCancelled, isFalse);
    expect(RequestCancellation.linked(session, page).isCancelled, isTrue);
    session.cancel();
    expect(other.isCancelled, isTrue);
    expect(done.isCancelled, isFalse);
  });

  test('serialized storage failure reaches its caller and does not bypass or poison the next operation', () async {
    final executor = SerialExecutor();
    final release = Completer<void>();
    final events = <String>[];
    final first = executor.run<void>(() async {
      events.add('write');
      await release.future;
      throw StateError('Synthetic failed write');
    });
    final failure = expectLater(first, throwsStateError);
    final next = executor.run(() async {
      events.add('clear');
      return 'cleared';
    });
    await Future<void>.delayed(Duration.zero);
    expect(events, ['write']);
    release.complete();
    await failure;
    expect(await next, 'cleared');
    expect(events, ['write', 'clear']);
  });

  testWidgets(
    'retry countdown expires, rounds partial seconds up and stops notifying after cancellation',
    (tester) async {
      final now = DateTime.utc(2026, 10, 17);
      expect(
        retrySecondsUntil(now.add(const Duration(milliseconds: 1)), now: now),
        1,
      );
      expect(
        retrySecondsUntil(now.subtract(const Duration(seconds: 1)), now: now),
        0,
      );
      var remaining = 2, ticks = 0;
      final ticker = RetryTicker(
        remaining: () => remaining,
        onTick: () => ticks++,
      );
      ticker.restart();
      await tester.pump(const Duration(seconds: 1));
      expect(ticks, 1);
      remaining = 0;
      await tester.pump(const Duration(seconds: 1));
      expect(ticks, 2);
      await tester.pump(const Duration(seconds: 5));
      expect(ticks, 2);
      remaining = 3;
      ticker.restart();
      ticker.cancel();
      await tester.pump(const Duration(seconds: 5));
      expect(ticks, 2);
    },
  );
}
