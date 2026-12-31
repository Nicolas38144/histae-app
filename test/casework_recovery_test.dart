import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/l10n/app_strings.dart';
import 'package:histae_app/core/l10n/generated/app_messages.dart';
import 'package:histae_app/core/widgets/histae_button.dart';
import 'package:histae_app/features/help/presentation/casework_page.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/auth_fixture.dart';
import 'support/privacy_fixture.dart';

const _message = 'Voici le contenu de ma demande.';
const _code = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

String _path(CaseworkView view) => switch (view) {
  CaseworkView.support => '/api/users/me/support-cases',
  CaseworkView.thread =>
    '/api/users/me/data-subject-requests/$privacyId/messages',
  CaseworkView.receipt => '/api/users/me/erasure-receipt',
  _ => throw ArgumentError.value(view),
};

http.Response _written(CaseworkView view) => switch (view) {
  CaseworkView.support => jsonResponse({'id': otherSessionId}, 201),
  CaseworkView.thread => http.Response('', 204),
  CaseworkView.receipt => jsonResponse({
    'code': _code,
    'expires_at': DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 1))
        .toIso8601String(),
  }),
  _ => throw ArgumentError.value(view),
};

http.Response _history(CaseworkView view, {bool posted = false}) =>
    jsonResponse(switch (view) {
      CaseworkView.support => {
        'cases': [
          if (posted)
            {
              'id': otherSessionId,
              'body': _message,
              'category': 'login',
              'status': 'pending',
            },
        ],
      },
      CaseworkView.thread => {
        'status': 'pending',
        'messages': [
          if (posted)
            {'id': otherSessionId, 'body': _message, 'author': 'user'},
        ],
      },
      _ => throw ArgumentError.value(view),
    });

Future<void> _open(
  WidgetTester tester,
  CaseworkView view,
  Future<http.Response> Function(http.Request) handle,
) async {
  final session = testSession(handle);
  addTearDown(session.dispose);
  await session.establish(testTokens);
  await tester.binding.setSurfaceSize(const Size(480, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppMessages.localizationsDelegates,
      supportedLocales: AppMessages.supportedLocales,
      locale: const Locale('fr'),
      home: CaseworkPage(
        view: view,
        session: session,
        requestId: view == CaseworkView.thread ? privacyId : null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  final text = const AppStrings().messages;
  for (final write in [false, true]) {
    testWidgets('support honors cooldown after write = $write', (tester) async {
      var calls = 0;
      await _open(tester, CaseworkView.support, (request) async {
        if (request.url.path != _path(CaseworkView.support)) {
          return defaultAuthResponse(request);
        }
        calls++;
        if (write && request.method == 'GET') {
          return _history(CaseworkView.support);
        }
        return apiError(429, 'rate_limited', retryAfter: '30');
      });
      await tester.enterText(find.byType(TextField), _message);
      await tester.pump();
      if (write) await _tap(tester, find.text(text.caseworkSend));
      await _tap(tester, find.text(text.caseworkSend));
      await _tap(tester, find.byTooltip(text.caseworkRefresh));
      expect(calls, write ? 2 : 1);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        _message,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  for (final chain in [
    [privacyId, privacyId],
    [privacyId, otherSessionId, privacyId],
  ]) {
    testWidgets('casework rejects cursor cycle $chain', (tester) async {
      var reads = 0;
      await _open(tester, CaseworkView.support, (request) async {
        if (request.url.path != _path(CaseworkView.support)) {
          return defaultAuthResponse(request);
        }
        return jsonResponse({
          'cases': [
            {
              'id': otherSessionId,
              'body': _message,
              'category': 'login',
              'status': 'pending',
            },
          ],
          'next_cursor': reads < chain.length ? chain[reads++] : null,
        });
      });
      for (var i = 1; i < chain.length; i++) {
        await _tap(tester, find.text(text.caseworkMore));
      }
      expect(find.text(text.caseworkMore), findsNothing);
      expect(find.text(_message), findsOneWidget);
      await _tap(tester, find.byTooltip(text.caseworkRefresh));
      expect(find.text(_message), findsOneWidget);
    });
  }

  for (final view in [
    CaseworkView.support,
    CaseworkView.thread,
    CaseworkView.receipt,
  ]) {
    testWidgets(
      '${view.name} replays an expired-access write once with the same body',
      (tester) async {
        final writes = <http.Request>[];
        var refreshes = 0;
        await _open(tester, view, (request) async {
          if (request.url.path == '/api/auth/refresh') refreshes++;
          if (request.url.path != _path(view)) {
            return defaultAuthResponse(request);
          }
          if (request.method == 'GET') {
            return _history(view, posted: writes.length == 2);
          }
          writes.add(request);
          return writes.length == 1
              ? apiError(401, 'invalid_or_expired_access_token')
              : _written(view);
        });

        if (view == CaseworkView.receipt) {
          await _tap(tester, find.text(text.caseworkGenerate));
          expect(find.text(_code), findsOneWidget);
          expect(writes.first.body, isEmpty);
        } else {
          await tester.enterText(find.byType(TextField), _message);
          await tester.pump();
          await _tap(tester, find.text(text.caseworkSend));
          expect(find.text(_message), findsOneWidget);
          expect(jsonDecode(writes.first.body), {
            'message': _message,
            if (view == CaseworkView.support) 'category': 'login',
          });
        }
        expect(refreshes, 1);
        expect(writes.map((r) => r.headers['Authorization']), [
          'Bearer ${testTokens.accessToken}',
          'Bearer ${rotatedTokens.accessToken}',
        ]);
        expect(writes.last.body, writes.first.body);
      },
    );
  }

  for (final (code, expectedWrites, expectedRefreshes) in [
    ('invalid_or_expired_access_token', 2, 1),
    ('other_auth_error', 1, 0),
  ]) {
    testWidgets('receipt stops on $code after its permitted attempts', (
      tester,
    ) async {
      var writes = 0, refreshes = 0;
      await _open(tester, CaseworkView.receipt, (request) async {
        if (request.url.path == '/api/auth/refresh') refreshes++;
        if (request.url.path == _path(CaseworkView.receipt)) {
          writes++;
          return apiError(401, code);
        }
        return defaultAuthResponse(request);
      });
      await _tap(tester, find.text(text.caseworkGenerate));
      expect(writes, expectedWrites);
      expect(refreshes, expectedRefreshes);
      expect(find.text(_code), findsNothing);
    });
  }

  for (final view in [CaseworkView.support, CaseworkView.thread]) {
    testWidgets(
      '${view.name} keeps the draft after a lost response and reviews the history without resending',
      (tester) async {
        var reads = 0, writes = 0;
        await _open(tester, view, (request) async {
          if (request.url.path != _path(view)) {
            return defaultAuthResponse(request);
          }
          if (request.method == 'GET') {
            reads++;
            if (reads == 2) return apiError(503, 'unavailable');
            return _history(view, posted: writes > 0);
          }
          writes++;
          if (view == CaseworkView.support) {
            throw http.ClientException('offline');
          }
          throw TimeoutException('response timed out');
        });

        await tester.enterText(find.byType(TextField), _message);
        await tester.pump();
        final send = find.widgetWithText(HistaeButton, text.caseworkSend);
        await _tap(tester, send);
        expect(find.text(text.caseworkWriteUnconfirmed), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).readOnly,
          isTrue,
        );
        expect(tester.widget<HistaeButton>(send).onPressed, isNull);
        expect(writes, 1);
        expect(reads, 1);

        final refresh = view == CaseworkView.support
            ? find.byTooltip(text.caseworkRefresh)
            : find.text(text.caseworkRefresh);
        await _tap(tester, refresh);
        expect(find.text(text.caseworkWriteUnconfirmed), findsOneWidget);
        expect(tester.widget<HistaeButton>(send).onPressed, isNull);
        await _tap(tester, refresh);
        expect(find.text(text.caseworkWriteReviewed), findsOneWidget);
        expect(find.widgetWithText(SelectableText, _message), findsOneWidget);
        await _tap(tester, find.text(text.caseworkDiscardDraft));
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
        expect(writes, 1);
        expect(reads, 3);
      },
    );
  }

  testWidgets(
    'a failed history refresh keeps an acknowledged ticket out of the composer',
    (tester) async {
      var writes = 0;
      await _open(tester, CaseworkView.support, (request) async {
        if (request.url.path != _path(CaseworkView.support)) {
          return defaultAuthResponse(request);
        }
        if (request.method == 'POST') {
          writes++;
          return _written(CaseworkView.support);
        }
        return writes == 0
            ? _history(CaseworkView.support)
            : apiError(503, 'unavailable');
      });

      await tester.enterText(find.byType(TextField), _message);
      await tester.pump();
      await _tap(tester, find.text(text.caseworkSend));
      expect(writes, 1);
      expect(find.text(text.caseworkWriteUnconfirmed), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets('a body timeout lets the user retry a support draft', (
    tester,
  ) async {
    var writes = 0;
    await _open(tester, CaseworkView.support, (request) async {
      if (request.url.path != _path(CaseworkView.support)) {
        return defaultAuthResponse(request);
      }
      if (request.method == 'GET') return _history(CaseworkView.support);
      writes++;
      return apiError(408, 'request_body_timeout');
    });

    await tester.enterText(find.byType(TextField), _message);
    await tester.pump();
    final send = find.widgetWithText(HistaeButton, text.caseworkSend);
    await _tap(tester, send);
    expect(writes, 1);
    expect(find.text(text.caseworkWriteUnconfirmed), findsNothing);
    expect(tester.widget<HistaeButton>(send).onPressed, isNotNull);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      _message,
    );
  });

  testWidgets('a lost receipt is reissued only by an explicit action', (
    tester,
  ) async {
    final calls = <String>[];
    await _open(tester, CaseworkView.receipt, (request) async {
      if (request.url.path == _path(CaseworkView.receipt)) {
        calls.add(request.method);
        if (calls.length == 1) {
          return jsonResponse({
            'code': 'malformed-code',
            'expires_at': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 1))
                .toIso8601String(),
          });
        }
        if (calls.length == 2) throw http.ClientException('offline');
        return _written(CaseworkView.receipt);
      }
      return defaultAuthResponse(request);
    });
    await _tap(tester, find.text(text.caseworkGenerate));
    expect(find.text(text.caseworkReceiptUnconfirmed), findsOneWidget);
    expect(calls, ['POST']);
    expect(find.text('malformed-code'), findsNothing);
    await _tap(tester, find.text(text.caseworkGenerateNewReceipt));
    expect(find.text(text.caseworkReceiptUnconfirmed), findsOneWidget);
    expect(calls, ['POST', 'POST']);
    await _tap(tester, find.text(text.caseworkGenerateNewReceipt));
    expect(find.text(_code), findsOneWidget);
    expect(calls, ['POST', 'POST', 'POST']);
    await tester.pump(const Duration(minutes: 2));
    expect(find.text(_code), findsNothing);
    expect(find.text(text.caseworkCopy), findsNothing);
  });
}
