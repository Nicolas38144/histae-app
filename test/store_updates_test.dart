import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/theme.dart';
import 'package:histae_app/core/l10n/generated/app_messages.dart';
import 'package:histae_app/core/network/request_cancellation.dart';
import 'package:histae_app/features/updates/application/store_update_controller.dart';
import 'package:histae_app/features/updates/data/store_update_gateway.dart';
import 'package:histae_app/features/updates/presentation/store_update_gate.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'support/store_update_fixture.dart';

void main() {
  for (final timeout in [true, false]) {
    testWidgets(
      'Apple lookup aborts an unfinished response, timeout = $timeout',
      (tester) async {
        final scope = RequestCancellation();
        var aborted = false;
        final client = MockClient.streaming((request, _) async {
          final trigger = (request as http.AbortableRequest).abortTrigger!;
          Stream<List<int>> body() async* {
            yield [123];
            await trigger;
            aborted = true;
            throw http.RequestAbortedException(request.url);
          }

          return http.StreamedResponse(body(), 200);
        });
        addTearDown(client.close);
        final check = lookupAppleUpdate(
          {
            'bundle': 'com.histae.example',
            'country': 'FRA',
            'version': '1.0.3',
            'os': '17.2',
          },
          client,
          cancellation: scope,
        );
        final failure = expectLater(
          check,
          throwsA(
            timeout
                ? isA<TimeoutException>()
                : isA<http.RequestAbortedException>(),
          ),
        );
        await tester.pump();
        expect(aborted, isFalse);
        if (timeout) {
          await tester.pump(const Duration(seconds: 8));
        } else {
          scope.cancel();
          await tester.pump();
        }
        await failure;
        expect(aborted, isTrue);
      },
    );
  }

  testWidgets(
    'only confirmed store updates block the navigator, preserving the current draft',
    (tester) async {
      final gateway = FakeStoreUpdateGateway();
      final c = StoreUpdateController(gateway);
      final draft = TextEditingController(text: 'Un brouillon à garder');
      final calls = ValueNotifier(0);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: histaeTheme(Brightness.dark),
          locale: const Locale('fr'),
          localizationsDelegates: AppMessages.localizationsDelegates,
          supportedLocales: AppMessages.supportedLocales,
          builder: (context, child) =>
              StoreUpdateGate(controller: c, child: child!),
          home: Scaffold(
            body: Column(
              children: [
                TextField(controller: draft),
                TextButton(
                  onPressed: () => calls.value++,
                  child: const Text('Underlying action'),
                ),
              ],
            ),
          ),
        ),
      );
      gateway.failCheck = true;
      await c.check();
      await tester.pumpAndSettle();
      expect(c.blocked, isFalse);
      gateway.failCheck = false;
      gateway.available = StoreUpdate(
        Uri.https('play.google.com', '/store/apps/details', {
          'id': 'com.histae.histae_app',
        }),
      );
      await c.check();
      await tester.pumpAndSettle();
      expect(c.blocked, isTrue);
      expect(find.byKey(const Key('store-update-open')), findsOneWidget);
      expect(find.text('Vérifier à nouveau'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(draft.text, 'Un brouillon à garder');
      await tester.tapAt(tester.getCenter(find.text('Underlying action')));
      expect(calls.value, 0);
      gateway.opens = false;
      await tester.tap(find.byKey(const Key('store-update-open')));
      await tester.pumpAndSettle();
      expect(c.openFailed, isTrue);
      expect(c.blocked, isTrue);
      expect(calls.value, 0);
      gateway.failCheck = true;
      await c.check();
      expect(c.blocked, isTrue);
      gateway.failCheck = false;
      gateway.available = null;
      c.setActive(false);
      c.setActive(true);
      await tester.pumpAndSettle();
      expect(c.blocked, isFalse);
      expect(draft.text, 'Un brouillon à garder');
      await tester.tap(find.text('Underlying action'));
      expect(calls.value, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
      draft.dispose();
      calls.dispose();
      expect(gateway.disposed, isTrue);
    },
  );

  test('Apple lookup uses the actual storefront and excludes unavailable, unrelated or incompatible releases', () async {
    final context = <String, dynamic>{
      'bundle': 'com.histae.example',
      'country': 'FRA',
      'version': '1.0.3',
      'os': '17.2',
    };
    var data = <String, dynamic>{
      'bundleId': 'com.histae.example',
      'kind': 'software',
      'trackId': 123456789,
      'version': '1.0.4',
      'minimumOsVersion': '15.0',
    };
    var count = 1, requests = 0;
    final client = MockClient((r) async {
      requests++;
      expect(r.url.host, 'itunes.apple.com');
      expect(r.url.queryParameters['country'], 'FR');
      expect(
        r.headers.keys.map((key) => key.toLowerCase()),
        isNot(contains('authorization')),
      );
      return http.Response(
        jsonEncode({
          'resultCount': count,
          'results': count == 0 ? <Object?>[] : [data],
        }),
        200,
      );
    });
    expect(
      (await lookupAppleUpdate(context, client))!.storeUri.toString(),
      'https://apps.apple.com/fr/app/id123456789',
    );
    data['minimumOsVersion'] = '18.0';
    expect(await lookupAppleUpdate(context, client), isNull);
    data['minimumOsVersion'] = '15.0';
    data['version'] = '1.0.3';
    expect(await lookupAppleUpdate(context, client), isNull);
    data['version'] = 'beta';
    await expectLater(
      lookupAppleUpdate(context, client),
      throwsFormatException,
    );
    data['version'] = '1.0.4';
    data['bundleId'] = 'unrelated.app';
    await expectLater(
      lookupAppleUpdate(context, client),
      throwsFormatException,
    );
    data['bundleId'] = context['bundle'];
    count = 0;
    expect(await lookupAppleUpdate(context, client), isNull);
    final previous = requests;
    var readPastLimit = false;
    Stream<List<int>> chunks() async* {
      yield List.filled(1024 * 1024, 32);
      yield [32];
      readPastLimit = true;
    }

    final large = MockClient.streaming(
      (r, _) async => http.StreamedResponse(chunks(), 200),
    );
    await expectLater(lookupAppleUpdate(context, large), throwsStateError);
    expect(readPastLimit, isFalse);
    large.close();
    expect(
      () => lookupAppleUpdate({...context, 'country': 'unknown'}, client),
      throwsFormatException,
    );
    expect(requests, previous);
    expect(compareStoreVersions('1.0.10', '1.0.3'), greaterThan(0));
    expect(compareStoreVersions('1.0', '1.0.0'), 0);
    expect(compareStoreVersions('1.0.4-beta', '1.0.3'), isNull);
    client.close();
  });
}
