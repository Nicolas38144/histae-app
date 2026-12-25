import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/features/auth/application/session_controller.dart';
import 'package:histae_app/features/privacy/application/privacy_controller.dart';
import 'package:histae_app/features/privacy/presentation/privacy_detail_page.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'support/auth_fixture.dart';
import 'support/privacy_fixture.dart';

String _id(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

http.Response _page(Iterable<int> ids, [String? cursor]) => jsonResponse({
  'blocks': [
    for (final n in ids)
      {
        'user_id': _id(n),
        'firstname': null,
        'photo': null,
        'blocked_at': '2026-10-16T00:00:00Z',
      },
  ],
  'next_cursor': ?cursor,
});

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  const cursor = 'a:+/?&%=:b';
  late PrivacyController controller;
  late SessionController session;
  late Future<http.Response> Function(String?) page;
  final reads = <String?>[];
  setUp(() async {
    reads.clear();
    session = testSession((r) async {
      if (r.url.path == '/api/users/me/blocks') {
        final query = r.url.queryParameters;
        expect(query['limit'], '50');
        reads.add(query['cursor']);
        return page(query['cursor']);
      }
      if (r.method == 'DELETE' &&
          r.url.path == '/api/users/me/blocks/${_id(1)}') {
        return http.Response('', 204);
      }
      if (r.url.path == '/api/auth/me' &&
          r.headers['authorization'] == 'Bearer ${rotatedTokens.accessToken}') {
        return jsonResponse(identityJson(user: _id(999), complete: true));
      }
      return defaultPrivacyResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    controller = PrivacyController(session, exportStore: PreviewExportStore());
    addTearDown(controller.dispose);
  });

  testWidgets(
    'block cards are built lazily and the last row loads the next page on demand',
    (tester) async {
      page = (key) async => key == null
          ? _page(List.generate(50, (n) => n), cursor)
          : _page([51]);
      await tester.pumpWidget(
        MaterialApp(
          home: PrivacyDetailPage(
            controller: controller,
            section: PrivacySection.blocks,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.blocks, hasLength(50));
      expect(find.byType(Card).evaluate().length, inInclusiveRange(1, 10));
      final more = find.text('Charger la suite');
      await tester.scrollUntilVisible(more, 650);
      await tester.pumpAndSettle();
      expect(reads, [null]);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(controller.blocks, hasLength(51));
      expect(reads, [null, cursor]);
      expect(more, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    '101 blocks retain server order and encode the opaque cursor only once',
    () async {
      page = (key) async => switch (key) {
        null => _page(List.generate(50, (i) => 100 - i), cursor),
        cursor => _page(List.generate(50, (i) => 50 - i), 'last'),
        'last' => _page([0]),
        _ => throw StateError('unexpected cursor'),
      };
      await controller.enter(PrivacySection.blocks);
      expect(reads, [null]);
      expect(controller.blocks, hasLength(50));
      await controller.load(more: true);
      expect(controller.blocks, hasLength(100));
      await controller.load(more: true);
      await controller.load(more: true);
      expect(
        controller.blocks.map((b) => b.id),
        List.generate(101, (i) => _id(100 - i)),
      );
      expect(controller.hasMoreBlocks, isFalse);
      expect(reads, [null, cursor, 'last']);
    },
  );

  test('retry keeps prior rows, suppresses duplicate UUIDs and breaks cursor cycles', () async {
    page = (key) async => switch (reads.length) {
      1 => _page([1], cursor),
      2 => apiError(503, 'unavailable'),
      3 => _page([1, 2], 'b'),
      _ => _page([3], cursor),
    };
    await controller.enter(PrivacySection.blocks);
    await controller.load(more: true);
    expect(controller.failure?.statusCode, 503);
    expect(controller.hasMoreBlocks, isTrue);
    expect(controller.blocks.single.id, _id(1));
    await controller.load(more: true);
    expect(controller.blocks.map((b) => b.id), [_id(1), _id(2)]);
    await controller.load(more: true);
    expect(controller.failure?.code, 'invalid_pagination');
    expect(controller.hasMoreBlocks, isFalse);
    await controller.load(more: true);
    expect(reads, [null, cursor, cursor, 'b']);
  });

  for (final error in {
    400: 'invalid_pagination',
    409: 'block_pagination_required',
  }.entries) {
    test(
      'pagination error ${error.key} allows a fresh empty first page',
      () async {
        page = (_) async =>
            reads.length == 1 ? apiError(error.key, error.value) : _page([]);
        await controller.enter(PrivacySection.blocks);
        expect(controller.failure?.code, error.value);
        await controller.load();
        expect(controller.failure, isNull);
        expect(controller.blocks, isEmpty);
        expect(controller.hasMoreBlocks, isFalse);
      },
    );
  }

  for (final change in ['refresh', 'unblock', 'account']) {
    test('one request per cursor and no stale rows after $change', () async {
      final started = Completer<void>(), latePage = Completer<http.Response>();
      page = (key) async {
        if (key == null) {
          return reads.length == 1 ? _page([1], cursor) : _page([9]);
        }
        started.complete();
        return latePage.future;
      };
      await controller.enter(PrivacySection.blocks);
      final loading = controller.load(more: true);
      await started.future;
      await controller.load(more: true);
      expect(reads, [null, cursor]);
      switch (change) {
        case 'refresh':
          await controller.load();
        case 'unblock':
          await controller.unblock(_id(1));
        case 'account':
          await session.logout();
          await session.establish(rotatedTokens);
          await controller.enter(PrivacySection.blocks);
      }
      latePage.complete(_page([1, 2], 'stale'));
      await loading;
      expect(controller.blocks.single.id, _id(9));
      expect(controller.hasMoreBlocks, isFalse);
      expect(reads, [null, cursor, null]);
    });
  }
}
