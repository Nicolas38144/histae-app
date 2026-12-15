import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/main_shell.dart';
import 'package:histae_app/app/theme.dart';
import 'package:histae_app/core/l10n/app_strings.dart';
import 'package:histae_app/core/l10n/generated/app_messages.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/features/consents/domain/consent_state.dart';
import 'package:histae_app/features/discovery/application/discovery_controller.dart';
import 'package:histae_app/features/discovery/data/device_location.dart';
import 'package:histae_app/features/discovery/data/discovery_models.dart';
import 'package:histae_app/features/discovery/data/discovery_repository.dart';
import 'package:histae_app/features/discovery/presentation/discovery_page.dart';
import 'package:histae_app/features/discovery/presentation/discovery_strings.dart';
import 'package:histae_app/features/discovery/presentation/feed_profile_card.dart';
import 'package:histae_app/features/profile/application/profile_controller.dart';
import 'package:histae_app/features/profile/data/profile_repository.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/continuation_fixture.dart';
import 'support/discovery_fixture.dart';
import 'support/matches_fixture.dart';
import 'support/profile_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('status parses UTC deadlines and prefers eligibility to freshness and legacy', () {
    final fresh = DateTime.utc(2026, 12, 8, 8);
    final deadline = DateTime.utc(2026, 12, 9, 7);
    final value = discoveryStatusJson(legacy: true, expiresAt: fresh)
      ..['location'] = <String, Object?>{
        'status': 'valid_zone',
        'fresh_until': '2026-12-08T09:00:00+01:00',
        'discovery_until': deadline.toIso8601String(),
      };
    final status = DiscoveryStatus.fromJson(value);
    expect(status.location?.status, DiscoveryLocationStatus.validZone);
    expect(status.location?.freshUntil, fresh);
    expect(status.location?.freshUntil?.isUtc, isTrue);
    expect(status.discoveryUntil, deadline);
    expect(status.ready, isTrue);

    final location = value['location'] as Map<String, Object?>;
    location['discovery_until'] = null;
    expect(DiscoveryStatus.fromJson(value).discoveryUntil, fresh);
    value.remove('location');
    expect(DiscoveryStatus.fromJson(value).discoveryUntil, fresh);
  });

  test('unknown, contradictory and malformed location data fail closed', () {
    final invalid = isA<ApiFailure>().having(
      (error) => error.kind,
      'kind',
      ApiFailureKind.invalidResponse,
    );
    for (final location in [
      {'status': 'future_state'},
      {'status': 'expired'},
      {'status': 'recent', 'discovery_until': '2026-12-09T08:00:00'},
      {
        'status': 'recent',
        'fresh_until': '2026-12-09T09:00:00Z',
        'discovery_until': '2026-12-09T08:00:00Z',
      },
    ]) {
      expect(
        () => DiscoveryStatus.fromJson(
          discoveryStatusJson(legacy: true)..['location'] = location,
        ),
        throwsA(invalid),
      );
    }
    expect(
      () => DiscoveryStatus.fromJson(
        discoveryStatusJson(legacy: true)..['presence_expires_at'] = null,
      ),
      throwsA(invalid),
    );
  });

  testWidgets(
    'freshness expires without replacing the card, and resume checks status once',
    (tester) async {
      final env = await _LocationScenario.start();
      await env.mount(tester);
      expect(
        env.controller.status?.location?.status,
        DiscoveryLocationStatus.recent,
      );
      final before = env.controller.current;
      expect(before, isNotNull);

      env.advance(const Duration(hours: 1));
      await tester.pump(const Duration(hours: 1));
      expect(env.controller.current, same(before));
      expect(env.controller.canChoose, isTrue);
      expect(env.statusReads, 1);
      expect(env.source.calls, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      env.advance(const Duration(hours: 7), sleeping: true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      env.controller.setForeground(true);
      await tester.pumpAndSettle();
      expect(
        env.controller.status?.location?.status,
        DiscoveryLocationStatus.validZone,
      );
      expect(env.controller.current, same(before));
      expect(env.statusReads, 2);
      expect(env.feedReads, 1);
      expect(env.source.calls, 0);
      await env.controller.decide(SwipeDecision.pass);
      expect(env.swipes, 1);
      expect(env.controller.current?.id, candidateTwo);
    },
  );

  testWidgets(
    'a swipe admitted before expiry settles while new actions stop at the deadline',
    (tester) async {
      final env = await _LocationScenario.start();
      env.discoveryUntil = env.serverNow.add(const Duration(seconds: 10));
      env.freshUntil = env.serverNow;
      final response = Completer<http.Response>();
      env.swipeResponse = response.future;
      await env.mount(tester);
      expect(env.statusReads, 1);

      env.advance(const Duration(seconds: 9));
      await tester.pump(const Duration(seconds: 9));
      expect(env.controller.canChoose, isTrue);
      final sending = env.controller.decide(SwipeDecision.pass);
      await tester.pump();
      expect(env.controller.sending, isTrue);
      env.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(env.controller.ready, isFalse);
      expect(env.controller.canChoose, isFalse);
      expect(env.controller.canResume, isFalse);
      expect(find.text('Actualisez votre position'), findsOneWidget);
      expect(find.byType(FeedProfileCard), findsNothing);
      expect(env.statusReads, 1);
      expect(env.swipes, 1);
      response.complete(
        jsonResponse({'decision': 'pass', 'matched': false}, 201),
      );
      await sending;
      await tester.pumpAndSettle();
      expect(env.controller.pending, isNull);
      expect(env.controller.completedProfiles, 1);
      expect(env.statusReads, 2);
      expect(env.source.calls, 0);
    },
  );

  testWidgets(
    'a slept-through deadline and clock rollback cannot reopen discovery',
    (tester) async {
      final env = await _LocationScenario.start();
      env.phoneOffset = const Duration(hours: -4);
      await env.mount(tester);
      expect(env.controller.ready, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      env.advance(const Duration(hours: 25), sleeping: true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(env.statusReads, 2);
      expect(env.controller.ready, isFalse);
      expect(find.text('Actualisez votre position'), findsOneWidget);

      env.phoneOffset = const Duration(days: -2);
      env.statusOffline = true;
      await env.controller.refresh();
      await tester.pumpAndSettle();
      expect(env.controller.ready, isFalse);
      expect(find.byType(FeedProfileCard), findsNothing);
      expect(env.source.calls, 0);
    },
  );

  testWidgets(
    'a server Date and elapsed time enforce expiry offline after clock rollback',
    (tester) async {
      final env = await _LocationScenario.start();
      env.discoveryUntil = env.serverNow.add(const Duration(seconds: 10));
      env.freshUntil = env.serverNow;
      env.phoneOffset = const Duration(days: -4);
      await env.mount(tester);
      expect(env.controller.ready, isTrue);
      env.phoneOffset = const Duration(days: -5);
      env.statusOffline = true;
      env.advance(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(env.controller.ready, isFalse);
      expect(env.controller.current, isNull);
      expect(env.statusReads, 2);
      expect(env.source.calls, 0);
    },
  );

  testWidgets(
    'location actions distinguish missing, consent and the system denial',
    (tester) async {
      final env = await _LocationScenario.start();
      env.locationStatus = 'consent_required';
      await env.mount(tester, textScale: 2);
      expect(find.text('Actualiser ma position'), findsNothing);
      expect(env.source.calls, 0);

      env.locationStatus = 'missing';
      await env.controller.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Votre position'), findsOneWidget);
      env.source.handler = () async =>
          throw const LocationFailure(LocationIssue.deniedForever);
      await env.controller.publishLocation();
      await tester.pumpAndSettle();
      expect(find.text('Ouvrir les réglages'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(env.locationWrites, 0);

      env.source.handler = () async => LocationFix(48.85, 2.35, env.now);
      await env.controller.publishLocation();
      await tester.pumpAndSettle();
      expect(env.locationWrites, 1);
      expect(env.controller.ready, isTrue);
      expect(find.byType(FeedProfileCard), findsOneWidget);
    },
  );

  test(
    'rate limiting location leaves the same card and allows swipes',
    () async {
      final env = await _LocationScenario.start();
      await env.controller.activate();
      final before = env.controller.current;
      final deadline = env.controller.status?.discoveryUntil;
      env.locationResponse = apiError(
        429,
        'presence_update_limited',
        retryAfter: '300',
      );

      await env.controller.publishLocation();
      expect(env.controller.current, same(before));
      expect(env.controller.status?.discoveryUntil, deadline);
      expect(env.controller.locationFailure?.code, 'presence_update_limited');
      expect(env.controller.locationRetrySeconds, 300);
      expect(env.controller.retrySeconds, 0);
      expect(env.controller.canChoose, isTrue);
      await env.controller.publishLocation();
      expect(env.source.calls, 1);
      await env.controller.decide(SwipeDecision.pass);
      expect(env.swipes, 1);
      env.advance(const Duration(minutes: 5));
      expect(env.controller.canUpdateLocation, isTrue);
    },
  );

  test('a lost write response and failed status read preserve only the prior eligibility', () async {
    final env = await _LocationScenario.start();
    await env.controller.activate();
    final before = env.controller.current;
    final deadline = env.controller.status?.discoveryUntil;
    env.locationOffline = true;
    env.statusOffline = true;
    await env.controller.publishLocation();
    expect(env.locationWrites, 1);
    expect(env.controller.locationIssue, isNull);
    expect(env.controller.locationFailure?.kind, ApiFailureKind.network);
    expect(env.controller.current, same(before));
    expect(env.controller.status?.discoveryUntil, deadline);
    expect(env.controller.canChoose, isTrue);
    expect(env.feedReads, 1);
    env.advance(const Duration(hours: 24));
    expect(env.controller.canChoose, isFalse);
  });

  test(
    'legacy expiry, unknown state and other requirements retain their gates',
    () async {
      final env = await _LocationScenario.start();
      env.legacy = true;
      env.discoveryUntil = env.freshUntil;
      await env.controller.activate();
      expect(env.controller.ready, isTrue);
      env.advance(const Duration(hours: 1));
      expect(env.controller.canChoose, isFalse);
      env.legacy = false;
      env.discoveryUntil = env.serverNow.add(const Duration(hours: 23));
      env.locationStatus = 'future_state';
      await env.controller.refresh();
      expect(env.controller.status, isNull);
      expect(env.controller.current, isNull);
      expect(env.controller.failure?.kind, ApiFailureKind.invalidResponse);
      env.locationStatus = 'valid_zone';
      env.otherActions = ['photo'];
      await env.controller.refresh();
      expect(env.controller.requiredActions, [DiscoveryAction.photo]);
      expect(env.controller.canChoose, isFalse);
      expect(env.feedReads, 1);
    },
  );

  test('a late write cannot restore location after withdrawal or account replacement', () async {
    final env = await _LocationScenario.start();
    await env.controller.activate();
    final response = Completer<http.Response>();
    env.delayedLocationResponse = response.future;
    final write = env.controller.publishLocation();
    await Future<void>.delayed(Duration.zero);
    expect(env.locationWrites, 1);
    env.locationConsent = false;
    await env.session.synchronize();
    expect(env.source.scope?.isCancelled, isTrue);
    await env.session.logout();
    env.owner = '33333333-3333-4333-8333-333333333333';
    await env.session.establish(rotatedTokens);
    await env.controller.activate();
    response.complete(jsonResponse({'message': 'presence updated'}));
    await write;
    expect(env.controller.ready, isFalse);
    expect(env.controller.current, isNull);
    expect(
      env.controller.status?.location?.status,
      DiscoveryLocationStatus.consentRequired,
    );
    expect(env.feedReads, 1);
  });

  testWidgets(
    'an expired zone leaves an active conversation and composer available',
    (tester) async {
      final env = await _LocationScenario.start();
      env.locationStatus = 'expired';
      await tester.pumpWidget(
        MaterialApp(
          theme: histaeTheme(Brightness.dark),
          home: MainShell(session: env.session),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Actualisez votre position'), findsOneWidget);
      await tester.tap(find.byKey(const Key('main-tab-matches')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(testMatch)));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('every locale describes the upper distance tier as approximate', (
    tester,
  ) async {
    for (final (language, copy) in [
      ('fr', 'Dans un rayon d’environ'),
      ('en', 'Within about'),
      ('es', 'En un radio de unos'),
      ('it', 'Entro circa'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: AppMessages.supportedLocales,
          localizationsDelegates: AppMessages.localizationsDelegates,
          home: Builder(
            builder: (context) => Column(
              children: [
                for (final km in [5.0, 10.0, 15.0])
                  Text(DiscoveryStrings(AppStrings.of(context)).distance(km)),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final km in [5, 10, 15]) {
        expect(find.text('$copy $km km'), findsOneWidget);
      }
    }
  });
}

class _LocationScenario {
  final initial = DateTime.utc(2026, 12, 8, 7);
  Duration elapsed = Duration.zero;
  Duration _wallElapsed = Duration.zero;
  Duration phoneOffset = Duration.zero;
  DateTime get serverNow => initial.add(_wallElapsed);
  DateTime get now => serverNow.add(phoneOffset);
  late DateTime freshUntil = initial.add(const Duration(hours: 1));
  late DateTime discoveryUntil = initial.add(const Duration(hours: 24));

  late final session = testSession(_handle, now: () => now);
  late final source = TestLocationSource()
    ..handler = () async => LocationFix(48.85, 2.35, now);
  late final controller = DiscoveryController(
    DiscoveryRepository(session),
    source,
    now: () => now,
    elapsed: () => elapsed,
  );
  String owner = testUser;
  bool legacy = false, locationConsent = true;
  bool locationOffline = false, statusOffline = false;
  String? locationStatus;
  List<String> otherActions = [];
  int statusReads = 0, feedReads = 0, locationWrites = 0, swipes = 0;
  http.Response? locationResponse;
  Future<http.Response>? swipeResponse, delayedLocationResponse;

  static Future<_LocationScenario> start() async {
    final scenario = _LocationScenario();
    addTearDown(scenario.session.dispose);
    addTearDown(scenario.controller.dispose);
    await scenario.session.establish(testTokens);
    return scenario;
  }

  Future<void> mount(WidgetTester tester, {double textScale = 1}) async {
    final profile = ProfileController(ProfileRepository(session));
    addTearDown(profile.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: histaeTheme(Brightness.dark),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: DiscoveryPage(
            session: session,
            controller: controller,
            profile: profile,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void advance(Duration duration, {bool sleeping = false}) {
    _wallElapsed += duration;
    if (!sleeping) elapsed += duration;
  }

  Future<http.Response> _handle(http.Request request) async {
    switch (request.url.path) {
      case '/api/auth/me':
        return jsonResponse(identityJson(complete: true, user: owner));
      case '/api/users/me':
        return jsonResponse(ownerJson()..['user_id'] = owner);
      case '/api/users/me/consents':
        return jsonResponse(
          consentJson(
            complete: true,
            grants: {
              ConsentType.sensitive: true,
              ConsentType.location: locationConsent,
            },
          ),
        );
      case '/api/users/me/discovery-status':
        statusReads++;
        if (statusOffline) throw const SocketException('test offline');
        final state = !locationConsent
            ? 'consent_required'
            : locationStatus ??
                  (!serverNow.isBefore(discoveryUntil)
                      ? 'expired'
                      : serverNow.isBefore(freshUntil)
                      ? 'recent'
                      : 'valid_zone');
        final actions = [
          ...otherActions,
          if (state == 'consent_required') 'location_consent',
          if (['expired', 'missing', 'consent_required'].contains(state))
            'fresh_presence',
        ];
        final hasDates = !['missing', 'consent_required'].contains(state);
        return jsonResponse(
          {
            'ready': actions.isEmpty,
            'required_actions': actions,
            'presence_expires_at': hasDates
                ? discoveryUntil.toIso8601String()
                : null,
            if (!legacy)
              'location': {
                'status': state,
                'fresh_until': hasDates ? freshUntil.toIso8601String() : null,
                'discovery_until': hasDates
                    ? discoveryUntil.toIso8601String()
                    : null,
              },
          },
          200,
          {'date': HttpDate.format(serverNow)},
        );
      case '/api/users/me/presence':
        locationWrites++;
        if (locationOffline) throw const SocketException('test offline');
        if (delayedLocationResponse case final pending?) return pending;
        if (locationResponse case final response?) return response;
        locationStatus = null;
        freshUntil = serverNow.add(const Duration(hours: 1));
        discoveryUntil = serverNow.add(const Duration(hours: 24));
      case '/api/feed':
        feedReads++;
      case '/api/swipes':
        swipes++;
        if (swipeResponse case final pending?) return pending;
      case '/api/matches/me':
        return jsonResponse({
          'matches': [publicMatchJson()],
          'next_cursor': null,
        });
      default:
        if (request.url.path.startsWith('/api/matches/')) {
          return defaultContinuationResponse(request);
        }
    }
    return defaultDiscoveryResponse(request);
  }
}
