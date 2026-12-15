import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/network/read_snapshots.dart';
import 'package:histae_app/core/network/request_cancellation.dart';

void main() {
  final cancelledRead = throwsA(
    isA<ApiFailure>().having((e) => e.kind, 'kind', ApiFailureKind.cancelled),
  );

  for (final reverse in [true, false]) {
    for (final cancel in [
      'neither',
      'first',
      'second',
      'invalidate',
      'switch',
    ]) {
      test('independent readers reverse=$reverse cancel=$cancel', () async {
        final cache = ReadSnapshots();
        final gates = [Completer<int>(), Completer<int>()];
        final owners = [RequestCancellation(), RequestCancellation()];
        final seen = <int>[];
        final tasks = [
          for (var i = 0; i < 2; i++)
            cache.read<int>(
              scope: 'a',
              key: 'key',
              tags: {'tag'},
              cancellation: owners[i],
              fetch: () => gates[i].future,
            ),
        ];
        if (cancel == 'first') owners[0].cancel();
        if (cancel == 'second') owners[1].cancel();
        if (cancel == 'invalidate') cache.invalidate({'tag'});
        if (cancel == 'switch') {
          await cache.read<int>(scope: 'b', key: 'key', fetch: () async => 7);
        }
        for (final i in reverse ? [1, 0] : [0, 1]) {
          gates[i].complete(i + 1);
          if (cancel == 'invalidate' ||
              cancel == 'switch' ||
              owners[i].isCancelled) {
            await expectLater(tasks[i], cancelledRead);
          } else {
            seen.add(await tasks[i]);
          }
        }
        final latest = await cache.read<int>(
          scope: cancel == 'switch' ? 'b' : 'a',
          key: 'key',
          policy: ReadPolicy.cached,
          fetch: () async => 99,
        );
        expect(latest, switch (cancel) {
          'invalidate' => 99,
          'switch' => 7,
          'second' => 1,
          _ => 2,
        });
        if (cancel == 'neither') expect(seen, reverse ? [2, 2] : [1, 2]);
      });
    }
  }

  test('a late failure cannot overwrite the result of a mutation', () async {
    final cache = ReadSnapshots();
    final pending = Completer<int>();
    final first = cache.read(
      scope: 'a',
      key: 'x',
      tags: {'x'},
      fetch: () => pending.future,
    );
    await cache.mutate({'x'}, () async => 42);
    pending.completeError(const ApiFailure(ApiFailureKind.network));
    await expectLater(first, cancelledRead);
  });

  test('one logical key can hold different validated result types', () async {
    final cache = ReadSnapshots();
    await cache.read<int>(scope: 'a', key: 'x', fetch: () async => 5);
    expect(
      await cache.read<String>(
        scope: 'a',
        key: 'x',
        policy: ReadPolicy.cached,
        fetch: () async => 'five',
      ),
      'five',
    );
    expect(
      await cache.read<int>(
        scope: 'a',
        key: 'x',
        policy: ReadPolicy.cached,
        fetch: () async => 7,
      ),
      5,
    );
  });

  test('concurrent reads share one request and invalidation starts a fresh generation', () async {
    final cache = ReadSnapshots(), cancellation = RequestCancellation();
    final old = Completer<int>(), fresh = Completer<int>();
    var reads = 0;
    Future<int> read() => cache.read(
      scope: 'owner:fr',
      key: DataResource.profile,
      tags: {DataResource.profile},
      cancellation: cancellation,
      fetch: () => ++reads == 1 ? old.future : fresh.future,
    );
    final first = read(), joined = read();
    expect(reads, 1);
    cache.invalidate({DataResource.profile});
    final replacement = read();
    expect(reads, 2);
    fresh.complete(2);
    expect(await replacement, 2);
    old.complete(1);
    await Future.wait([
      expectLater(first, cancelledRead),
      expectLater(joined, cancelledRead),
    ]);
    expect(
      await cache.read<int>(
        scope: 'owner:fr',
        key: DataResource.profile,
        policy: ReadPolicy.cached,
        fetch: () async => fail('late response replaced the fresh snapshot'),
      ),
      2,
    );
  });

  test(
    'independent cancellation owners never share a cancellable request',
    () async {
      final cache = ReadSnapshots();
      final cancelled = RequestCancellation(), retained = RequestCancellation();
      final firstResponse = Completer<int>(), nextResponse = Completer<int>();
      final first = cache.read(
        scope: 'owner',
        key: 'profile',
        cancellation: cancelled,
        fetch: () => firstResponse.future,
      );
      final next = cache.read(
        scope: 'owner',
        key: 'profile',
        cancellation: retained,
        fetch: () => nextResponse.future,
      );
      cancelled.cancel();
      firstResponse.complete(1);
      nextResponse.complete(2);
      await expectLater(first, cancelledRead);
      expect(await next, 2);
      expect(
        await cache.read<int>(
          scope: 'owner',
          key: 'profile',
          policy: ReadPolicy.cached,
          fetch: () async => fail('missing retained snapshot'),
        ),
        2,
      );
    },
  );

  test('cached reads reuse the value and its original timestamp', () async {
    final cache = ReadSnapshots();
    var reads = 0;
    Future<int> read(ReadPolicy policy) => cache.read(
      scope: 'owner:fr',
      key: DataResource.profile,
      policy: policy,
      fetch: () async => ++reads,
    );
    expect(await read(ReadPolicy.cached), 1);
    final timestamp = cache.readAt<int>(DataResource.profile);
    expect(timestamp, isNotNull);
    expect(await read(ReadPolicy.cached), 1);
    expect(cache.readAt<int>(DataResource.profile), timestamp);
    expect(reads, 1);
    expect(await read(ReadPolicy.refresh), 2);
    expect(await read(ReadPolicy.cached), 2);
    expect(reads, 2);
  });

  test('changing the cache scope discards the previous snapshot', () async {
    final cache = ReadSnapshots();
    var reads = 0;
    Future<int> read(String scope) => cache.read(
      scope: scope,
      key: DataResource.profile,
      policy: ReadPolicy.cached,
      fetch: () async => ++reads,
    );
    expect(await read('scope-a'), 1);
    expect(await read('scope-a'), 1);
    expect(await read('scope-b'), 2);
    expect(await read('scope-a'), 3);
  });

  test('targeted invalidation rejects late fills without discarding unrelated in-flight reads', () async {
    final cache = ReadSnapshots();
    final old = Completer<int>(), device = Completer<int>();
    Future<int> read(Object key, Future<int> Function() fetch) => cache.read(
      scope: 'owner',
      key: key,
      tags: {key},
      policy: ReadPolicy.cached,
      fetch: fetch,
    );
    final oldRead = read(DataResource.messages, () => old.future);
    final deviceRead = read(DataResource.devices, () => device.future);
    cache.invalidate({DataResource.messages});
    old.complete(1);
    device.complete(2);
    await expectLater(oldRead, cancelledRead);
    expect(await deviceRead, 2);
    expect(await read(DataResource.messages, () async => 3), 3);
    expect(
      await read(
        DataResource.devices,
        () async => fail('unrelated device snapshot was invalidated'),
      ),
      2,
    );
  });

  test('failed refreshes, cancelled requests and uncertain writes cannot resurrect snapshots', () async {
    final cache = ReadSnapshots();
    Future<int> read({
      ReadPolicy policy = ReadPolicy.cached,
      RequestCancellation? cancellation,
      bool failRead = false,
    }) => cache.read(
      scope: 'owner',
      key: DataResource.profile,
      tags: {DataResource.profile},
      policy: policy,
      cancellation: cancellation,
      fetch: () async {
        if (failRead) throw const ApiFailure(ApiFailureKind.network);
        return 1;
      },
    );
    await read();
    await expectLater(
      read(cancellation: RequestCancellation()..cancel()),
      throwsA(isA<ApiFailure>()),
    );
    await expectLater(
      read(policy: ReadPolicy.refresh, failRead: true),
      throwsA(isA<ApiFailure>()),
    );
    expect(cache.readAt<int>(DataResource.profile), isNull);
    await read();
    final late = Completer<int>();
    await expectLater(
      cache.mutate({DataResource.profile}, () async {
        final pending = cache.read(
          scope: 'owner',
          key: DataResource.profile,
          tags: {DataResource.profile},
          fetch: () => late.future,
        );
        unawaited(expectLater(pending, cancelledRead));
        throw const ApiFailure(ApiFailureKind.network);
      }),
      throwsA(isA<ApiFailure>()),
    );
    late.complete(9);
    await Future<void>.delayed(Duration.zero);
    expect(cache.readAt<int>(DataResource.profile), isNull);
    expect(await read(), 1);
    cache.clear();
    expect(cache.readAt<int>(DataResource.profile), isNull);
  });
}
