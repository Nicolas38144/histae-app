import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/media/private_photo_cache.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/widgets/private_photo.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final pixels = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jLZkAAAAASUVORK5CYII=',
  );
  const url = 'https://photos.example/portrait?X-Amz-Signature=one';

  testWidgets(
    'memory pressure cancels queued downloads before opening a client',
    (tester) async {
      final cache = PrivatePhotoCache();
      addTearDown(cache.dispose);
      final gate = Completer<http.Response>();
      var opened = 0;
      final reads = List.generate(
        12,
        (i) => expectLater(
          cache.load(
            key: i.toString(),
            url: url,
            width: 144,
            photoClient: () {
              opened++;
              return MockClient((_) => gate.future);
            },
          ),
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.kind,
              'kind',
              ApiFailureKind.cancelled,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(opened, 3);
      cache.didHaveMemoryPressure();
      gate.complete(http.Response.bytes(pixels, 200));
      await tester.pump();
      await Future.wait(reads);
      expect(opened, 3);
    },
  );

  testWidgets(
    'three slots cover all caches, including during memory pressure',
    (tester) async {
      final budget = PrivatePhotoBudget();
      final cache = PrivatePhotoCache(budget: budget),
          other = PrivatePhotoCache(budget: budget);
      addTearDown(other.dispose);
      addTearDown(cache.dispose);
      final gate = Completer<http.Response>();
      var opened = 0;
      final reads = List.generate(
        12,
        (i) => expectLater(
          (i.isEven ? cache : other).load(
            key: i.toString(),
            url: url,
            width: 144,
            photoClient: () {
              opened++;
              return MockClient((_) => gate.future);
            },
          ),
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.kind,
              'kind',
              ApiFailureKind.cancelled,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(opened, 3);
      cache.didHaveMemoryPressure();
      other.didHaveMemoryPressure();
      gate.complete(http.Response.bytes(pixels, 200));
      await tester.pump();
      await Future.wait(reads);
      expect(opened, 3);
    },
  );

  testWidgets('eviction crosses caches without sharing their keys', (
    tester,
  ) async {
    final budget = PrivatePhotoBudget(limit: 100000);
    final a = PrivatePhotoCache(budget: budget),
        b = PrivatePhotoCache(budget: budget);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    for (final cache in [a, b]) {
      await cache.load(
        key: 'same',
        url: url,
        width: 144,
        photoClient: () =>
            MockClient((_) async => http.Response.bytes(pixels, 200)),
      );
    }
    expect(a.lookup('same', url, 144), isNull);
    expect(b.lookup('same', url, 144), isNotNull);
    expect(budget.retainedBytes, 144 * 144 * 4 + pixels.length);
    b.clear();
    expect(budget.retainedBytes, 0);
  });

  test('clock rollback cannot extend a grant, nor can suspension', () {
    var now = DateTime.utc(2026), elapsed = Duration.zero;
    final budget = PrivatePhotoBudget(now: () => now, elapsed: () => elapsed);
    final stamp = now;
    budget.remember(stamp);
    now = now.add(const Duration(seconds: 1));
    expect(budget.fresh(stamp), isTrue);
    elapsed = const Duration(hours: 1);
    expect(budget.fresh(stamp), isFalse);
    budget.remember(now);
    budget.suspend();
    expect(budget.fresh(now), isFalse);
  });

  testWidgets(
    'a future timestamp cannot extend a grant and memory pressure releases entries',
    (tester) async {
      final cache = PrivatePhotoCache();
      addTearDown(cache.dispose);
      final image = await cache.load(
        key: 'id',
        url: url,
        width: 144,
        photoClient: () =>
            MockClient((_) async => http.Response.bytes(pixels, 200)),
      );
      expect(cache.owns('id', image), isTrue);
      cache.didHaveMemoryPressure();
      expect(cache.owns('id', image), isFalse);
      await expectLater(
        cache.loadWithRenewal(
          key: 'id',
          width: 144,
          readAccess: () =>
              (url: url, readAt: DateTime.now().add(const Duration(hours: 1))),
          photoClient: () => fail('future grant'),
        ),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.kind,
            'kind',
            ApiFailureKind.expired,
          ),
        ),
      );
    },
  );

  testWidgets('network, server and malformed responses never renew a grant', (
    tester,
  ) async {
    final cache = PrivatePhotoCache();
    addTearDown(cache.dispose);
    var renewals = 0;
    for (final (kind, response) in <(ApiFailureKind, http.Response?)>[
      (ApiFailureKind.network, null),
      (ApiFailureKind.server, http.Response('', 500)),
      (ApiFailureKind.notFound, http.Response('', 404)),
      (ApiFailureKind.invalidResponse, http.Response('error', 200)),
      (
        ApiFailureKind.invalidResponse,
        http.Response.bytes(
          pixels,
          200,
          headers: {'content-type': 'text/html'},
        ),
      ),
      (
        ApiFailureKind.invalidResponse,
        http.Response.bytes(
          pixels,
          200,
          headers: {'content-type': 'image/jpeg'},
        ),
      ),
      (ApiFailureKind.invalidResponse, http.Response.bytes([], 200)),
    ]) {
      final image = cache.loadWithRenewal(
        key: 'id',
        width: 144,
        readAccess: () => (url: url, readAt: DateTime.now()),
        renewAccess: () async {
          renewals++;
        },
        photoClient: () => MockClient(
          (_) async => response ?? (throw http.ClientException('offline')),
        ),
      );
      await expectLater(
        image,
        throwsA(isA<ApiFailure>().having((e) => e.kind, 'kind', kind)),
      );
    }
    expect(renewals, 0);
    expect(cache.lookup('id', url, 144), isNull);
  });

  testWidgets('revoking access during renewal prevents a late download', (
    tester,
  ) async {
    final cache = PrivatePhotoCache();
    addTearDown(cache.dispose);
    final renewal = Completer<void>();
    final image = cache.loadWithRenewal(
      key: 'id',
      width: 144,
      readAccess: () =>
          (url: url, readAt: renewal.isCompleted ? DateTime.now() : null),
      renewAccess: () => renewal.future,
      photoClient: () => fail('revoked grant'),
    );
    cache.retainAuthorized({});
    renewal.complete();
    expect(await image, isNull);
  });

  testWidgets(
    'cache budget includes the decoded frame and constrains both axes',
    (tester) async {
      final cache = PrivatePhotoCache(maxBytes: 144 * 144 * 4);
      addTearDown(cache.dispose);
      final image = await cache.load(
        key: 'id',
        url: url,
        width: 144,
        photoClient: () =>
            MockClient((_) async => http.Response.bytes(pixels, 200)),
      );
      expect((image as ResizeImage).height, 144);
      expect(image.policy, ResizeImagePolicy.fit);
      expect(cache.owns('id', image), isFalse);
    },
  );

  testWidgets(
    'hidden thumbnails reuse authorized pixels without refreshing an expired URL; backgrounding purges them',
    (tester) async {
      final cache = PrivatePhotoCache();
      addTearDown(cache.dispose);
      var visible = true, downloads = 0, refreshes = 0;
      var readAt = DateTime.now().toUtc();
      Widget photo() => MaterialApp(
        home: TickerMode(
          enabled: visible,
          child: PrivatePhoto(
            url: url,
            readAt: readAt,
            allowed: true,
            decodeWidth: 144,
            memoryCache: cache,
            cacheKey: 'match',
            refreshAccess: () async {
              refreshes++;
            },
            photoClient: () => MockClient((_) async {
              downloads++;
              return http.Response.bytes(pixels, 200);
            }),
            builder: (_, image, _, _) =>
                image == null ? const SizedBox() : Image(image: image),
          ),
        ),
      );
      await tester.pumpWidget(photo());
      await tester.pumpAndSettle();
      final original = tester.widget<Image>(find.byType(Image)).image;
      visible = false;
      await tester.pumpWidget(photo());
      expect(find.byType(Image), findsNothing);
      readAt = readAt.subtract(const Duration(minutes: 2));
      visible = true;
      await tester.pumpWidget(photo());
      expect(tester.widget<Image>(find.byType(Image)).image, same(original));
      expect(downloads, 1);
      expect(refreshes, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(cache.lookup('match', url, 144), isNull);
      await tester.pumpWidget(const SizedBox());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    },
  );

  testWidgets(
    'one thumbnail download serves concurrent views and late cancelled bytes cannot refill it',
    (tester) async {
      final cache = PrivatePhotoCache();
      addTearDown(cache.dispose);
      final response = Completer<http.Response>();
      var downloads = 0;
      Future<ImageProvider> load() => cache.load(
        key: 'match',
        url: url,
        width: 144,
        photoClient: () => MockClient((request) {
          downloads++;
          expectSync(request.followRedirects, isFalse);
          expectSync(
            request.headers.keys.map((key) => key.toLowerCase()),
            isNot(contains('authorization')),
          );
          return response.future;
        }),
      );
      final first = load(), second = load();
      await tester.pump();
      expect(downloads, 1);
      response.complete(http.Response.bytes(pixels, 200));
      final images = await Future.wait([first, second]);
      expect(images.first, same(images.last));
      final lateResponse = Completer<http.Response>();
      final pending = cache.load(
        key: 'late',
        url: url,
        width: 144,
        photoClient: () => MockClient((_) => lateResponse.future),
      );
      final failure = expectLater(pending, throwsA(anything));
      cache.clear();
      lateResponse.complete(http.Response.bytes(pixels, 200));
      await failure;
      expect(cache.lookup('match', url, 144), isNull);
      expect(cache.lookup('late', url, 144), isNull);
    },
  );

  testWidgets(
    'LRU, resource changes and server grants bound thumbnail retention',
    (tester) async {
      final cache = PrivatePhotoCache(maxEntries: 2);
      addTearDown(cache.dispose);
      Future<ImageProvider> load(String key) => cache.load(
        key: key,
        url: url,
        width: 144,
        photoClient: () =>
            MockClient((_) async => http.Response.bytes(pixels, 200)),
      );
      final a = await load('a');
      await load('b');
      expect(cache.lookup('a', url, 144), same(a));
      await load('c');
      expect(cache.lookup('b', url, 144), isNull);
      expect(cache.lookup('a', '$url&versionId=replaced', 144), isNull);
      cache.retainAuthorized({
        'c': 'https://photos.example/portrait?X-Amz-Signature=renewed',
      });
      expect(cache.lookup('c', url, 144), isNotNull);
      cache.retainAuthorized({});
      expect(cache.lookup('c', url, 144), isNull);
    },
  );
}
