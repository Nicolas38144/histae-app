import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/theme.dart';
import 'package:histae_app/core/realtime/realtime_client.dart';
import 'package:histae_app/features/matches/data/matches_repository.dart';
import 'package:histae_app/features/matches/presentation/matches_page.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/auth_fixture.dart';
import 'support/continuation_fixture.dart';
import 'support/matches_fixture.dart';

void main() {
  testWidgets('a throttled activation starts one stream after cooldown', (
    tester,
  ) async {
    var reads = 0;
    var now = DateTime.now();
    final session = testSession((r) async {
      if (r.url.path == '/api/matches/me' && ++reads == 1) {
        return apiError(429, 'rate_limited', retryAfter: '2');
      }
      return defaultContinuationResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final stream = QuietRealtime(session);
    final c = testMatches(
      MatchesRepository(session),
      realtime: stream,
      now: () => now,
    );
    addTearDown(c.dispose);
    await c.activate();
    expect(stream.startCount, 0);
    c.setRealtimeEnabled(false);
    c.setRealtimeEnabled(true);
    expect(stream.startCount, 0);
    now = now.add(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(stream.startCount, 1);
    expect(reads, 2);
    c.suspend();
  });
  testWidgets(
    'a stream interruption marks the balance stale and reconnect reloads it',
    (tester) async {
      var quotas = 0;
      final session = testSession((r) async {
        if (r.url.path.endsWith('/continuation-quota')) quotas++;
        return defaultContinuationResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final realtime = QuietRealtime(session);
      final c = testMatches(MatchesRepository(session), realtime: realtime);
      addTearDown(c.dispose);
      await c.activate();
      await c.continuation.activate();
      expect(quotas, 1);
      realtime.onState!(true, null);
      realtime.onState!(false, null);
      expect(c.streamInterrupted, isTrue);
      realtime.onState!(true, null);
      realtime.emit(const MobileSignal('connected'));
      expect(c.continuation.quotaReadAt, isNull);
      expect(c.streamInterrupted, isFalse);
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump();
      expect(quotas, 2);
      expect(c.continuation.quotaReadAt, isNotNull);
      c.continuation.suspend();
      c.suspend();
    },
  );

  testWidgets(
    'matches and quota share a fixed initial indicator; realtime revalidation stays silent',
    (tester) async {
      final matches = [Completer<http.Response>(), Completer<http.Response>()];
      final quotas = [Completer<http.Response>(), Completer<http.Response>()];
      var matchReads = 0, quotaReads = 0;
      final session = testSession((r) async {
        if (r.url.path == '/api/matches/me') {
          return matches[matchReads++].future;
        }
        if (r.url.path.endsWith('/continuation-quota')) {
          return quotas[quotaReads++].future;
        }
        return defaultContinuationResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final realtime = QuietRealtime(session);
      final controller = testMatches(
        MatchesRepository(session),
        realtime: realtime,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: histaeTheme(Brightness.dark),
          home: MatchesPage(controller: controller),
        ),
      );
      await tester.pump();
      const key = Key('matches-loading');
      final position = tester.getTopLeft(find.byKey(key));
      void fixedIndicator() {
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(tester.getTopLeft(find.byKey(key)), position);
      }

      await tester.tap(find.byKey(const Key('matches-credits-toggle')));
      await tester.pump(const Duration(milliseconds: 250));
      fixedIndicator();
      expect(
        find.text('Votre solde ne peut pas être vérifié pour le moment.'),
        findsNothing,
      );
      expect(find.text('Actualisation de vos crédits…'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsNothing);
      expect(matchReads, 1);
      matches[0].complete(
        jsonResponse({
          'matches': [publicMatchJson()],
          'next_cursor': null,
        }),
      );
      await tester.pump();
      await tester.pump();
      expect(quotaReads, 1);
      fixedIndicator();
      quotas[0].complete(jsonResponse(quotaJson()));
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byKey(const Key('free-credits-remaining')), findsOneWidget);
      realtime.emit(const MobileSignal('connected'));
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      matches[1].complete(
        jsonResponse({
          'matches': [publicMatchJson()],
          'next_cursor': null,
        }),
      );
      await tester.pump();
      await tester.pump();
      expect(quotaReads, 1);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      // A subscription event refreshes only the independent credit balance.
      realtime.emit(const MobileSignal('subscription.updated'));
      await tester.pump();
      await tester.pump();
      expect(quotaReads, 2);
      fixedIndicator();
      quotas[1].complete(apiError(503, 'service_unavailable'));
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byKey(const Key('free-credits-remaining')), findsNothing);
      expect(
        find.text('Votre solde ne peut pas être vérifié pour le moment.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
