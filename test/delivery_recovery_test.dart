import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/realtime/realtime_client.dart';
import 'package:histae_app/core/realtime/realtime_hub.dart';
import 'package:histae_app/features/auth/application/session_controller.dart';
import 'package:histae_app/features/drafts/application/draft_controller.dart';
import 'package:histae_app/features/drafts/data/draft_snapshot.dart';
import 'package:histae_app/features/drafts/data/draft_vault.dart';
import 'package:histae_app/features/drafts/data/message_intent.dart';
import 'package:histae_app/features/matches/application/match_delivery.dart';
import 'package:histae_app/features/matches/application/matches_controller.dart';
import 'package:histae_app/features/matches/data/match_models.dart'
    show UserMatch;
import 'package:histae_app/features/matches/data/matches_repository.dart';
import 'package:histae_app/features/messaging/application/message_delivery.dart';
import 'package:histae_app/features/messaging/data/message_models.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/matches_fixture.dart';

class _Scenario {
  _Scenario(this.tester);
  final WidgetTester tester;
  DateTime now() => tester.binding.clock.now().toUtc();
  final vault = MemoryDraftVault();
  late final SessionController session;
  late DraftController drafts;
  late QuietRealtime events;
  late MatchesRepository repo;
  late MessageDelivery delivery;
  final sends = <MessageIntent>[];
  final reads = <Set<String>>[];
  String user = testUser;
  bool offline = true;
  Future<http.Response> Function()? response;
  Future<ChatMessage> Function(MessageIntent)? transmit;
  Future<List<DeliveryGrant>> Function(Set<String>)? lookup;
  List<String> get keys => vault.value == null
      ? []
      : DraftSnapshot.decode(vault.value!).pending.map((m) => m.key).toList();
  ChatMessage confirmed(MessageIntent intent) => ChatMessage(
    outgoingId,
    intent.matchId,
    user,
    intent.content,
    now(),
    null,
  );
  DeliveryGrant grant(String id) =>
      DeliveryGrant(id, (_) => true, (_) => true, (intent, _) async {
        sends.add(intent);
        if (offline) throw const ApiFailure(ApiFailureKind.network);
        return transmit?.call(intent) ?? confirmed(intent);
      });
  Future<void> start() async {
    session = testSession((r) async {
      if (r.url.path == '/api/auth/me') {
        return jsonResponse(identityJson(user: user, complete: true));
      }
      if (r.url.path == '/api/matches/me' && response != null) {
        return response!();
      }
      return defaultMatchesResponse(r);
    }, now: now);
    await session.establish(testTokens);
    await mount();
    addTearDown(() {
      if (!closed) close();
      session.dispose();
    });
  }

  bool closed = false;
  void close() {
    delivery.dispose();
    drafts.dispose();
    closed = true;
  }

  Future<void> mount() async {
    closed = false;
    drafts = DraftController(session, vault);
    events = QuietRealtime(session);
    repo = MatchesRepository(session);
    delivery = MessageDelivery(
      drafts,
      events: events,
      now: now,
      lookup: (ids, scope) async {
        reads.add(ids.toSet());
        if (lookup != null) return lookup!(ids);
        if (response != null) {
          final grants = await lookupPending(repo, ids, scope);
          return grants.map((g) => grant(g.id)).toList();
        }
        return ids.map(grant).toList();
      },
    );
    await drafts.ready;
    await tester.pump();
  }

  Future<void> queue([String id = testMatch]) =>
      delivery.submit(grant(id), 'text');
  void reconnect() {
    offline = false;
    events.onState?.call(false, null);
    events.onState?.call(true, null);
    events.emit(const MobileSignal('connected'));
  }

  void revoke() => events.emit(
    const MobileSignal('match.updated', matchId: testMatch, ended: true),
  );
  void invalidate() => events.emit(const MobileSignal('matches.invalidated'));
  Future<void> advance(int milliseconds) =>
      tester.pump(Duration(milliseconds: milliseconds));
}

void main() {
  testWidgets('409 retires only the conflicting key even after restart', (
    tester,
  ) async {
    final f = _Scenario(tester);
    await f.start();
    await f.queue();
    await f.queue();
    final keys = f.keys;
    final failures = <String?>[];
    final sub = f.delivery.updates.listen((update) {
      if (update.error != null) failures.add(update.error!.code);
    });
    f.transmit = (intent) async {
      if (intent.key == keys.first) {
        throw const ApiFailure(
          ApiFailureKind.conflict,
          statusCode: 409,
          code: 'idempotency_key_conflict',
        );
      }
      return f.confirmed(intent);
    };
    f.reconnect();
    await tester.pump();
    expect(failures, ['idempotency_key_conflict']);
    expect(f.sends.map((intent) => intent.key), [keys.first, ...keys]);
    expect(f.keys, isEmpty);
    unawaited(sub.cancel());
    f.close();
    await f.mount();
    f.reconnect();
    await f.advance(30000);
    expect(f.sends, hasLength(3));
  });

  testWidgets(
    'SSE reconnect supersedes a permission lookup started during the outage',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      await f.queue(secondMatch);
      final keys = f.keys;
      final stale = Completer<List<DeliveryGrant>>();
      final fresh = Completer<List<DeliveryGrant>>();
      f.lookup = (_) => f.reads.length == 1 ? stale.future : fresh.future;

      f.events.onState?.call(false, null);
      // The send retry fires while the event stream is still disconnected.
      await f.advance(2000);
      expect(f.reads, [
        {testMatch, secondMatch},
      ]);

      f.offline = false;
      f.events.onState?.call(true, null);
      f.events.emit(const MobileSignal('connected'));
      await tester.pump();
      f.events.onState?.call(true, null);
      f.events.emit(const MobileSignal('connected'));
      stale.complete([f.grant(testMatch), f.grant(secondMatch)]);
      await tester.pump();
      expect(f.sends, hasLength(2));
      expect(f.keys, keys);
      expect(f.reads, hasLength(2));

      f.revoke();
      fresh.complete([f.grant(testMatch), f.grant(secondMatch)]);
      await tester.pump();
      expect(f.delivery.revoked(testMatch), isTrue);
      expect(f.sends.map((intent) => intent.key), [...keys, keys.last]);
      expect(f.keys, isEmpty);
      expect(f.reads, hasLength(2));
    },
  );

  testWidgets(
    'A01-A03 A07 A11 A12: a reconnect gates retries and new text behind one fresh read',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final key = f.keys.single;
      final gate = Completer<List<DeliveryGrant>>();
      f.lookup = (_) => gate.future;
      f.reconnect();
      await tester.pump();
      f.events.emit(const MobileSignal('connected'));
      f.events.onState?.call(true, null);
      await f.queue();
      await f.delivery.retry(testMatch);
      f.delivery.resume();
      await f.advance(5000);
      expect(f.sends, hasLength(1));
      expect(f.reads, hasLength(1));
      final keys = f.keys;
      expect(keys, hasLength(2));
      expect(keys.first, key);
      gate.complete([f.grant(testMatch)]);
      await tester.pump();
      expect(f.sends.skip(1).map((m) => m.key), keys);
      expect(f.keys, isEmpty);
    },
  );
  testWidgets(
    'A04 A08: one revoked recipient does not block the rest of the batch',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      await f.queue(secondMatch);
      f.lookup = (_) async => [f.grant(secondMatch)];
      f.reconnect();
      await tester.pump();
      expect(f.reads, [
        {testMatch, secondMatch},
      ]);
      expect(f.sends.map((m) => m.matchId), [
        testMatch,
        secondMatch,
        secondMatch,
      ]);
      expect(f.delivery.revoked(testMatch), isTrue);
      expect(f.keys, isEmpty);
    },
  );
  for (final header in ['seconds', 'date', 'missing', 'malformed', 'past']) {
    testWidgets('B01-B07 C01 C05-C08: recovery respects $header Retry-After', (
      tester,
    ) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      await f.queue();
      final keys = f.keys;
      final value = switch (header) {
        'seconds' => '17',
        'date' => HttpDate.format(f.now().add(const Duration(seconds: 17))),
        'past' => HttpDate.format(f.now().subtract(const Duration(minutes: 1))),
        'malformed' => 'not-a-date',
        _ => null,
      };
      f.response = () async => f.reads.length == 1
          ? http.Response('{}', 429, headers: {'retry-after': ?value})
          : jsonResponse({
              'matches': [publicMatchJson()],
              'next_cursor': null,
            });
      f.reconnect();
      await tester.pump();
      expect(f.reads, hasLength(1));
      await f.advance(
        (header == 'seconds' || header == 'date' ? 17000 : 2000) - 1,
      );
      expect(f.reads, hasLength(1));
      expect(f.sends, hasLength(1));
      expect(f.keys, keys);
      await f.advance(1);
      expect(f.reads, hasLength(2));
      expect(f.sends.skip(1).map((m) => m.key), keys);
      expect(f.keys, isEmpty);
    });
  }
  testWidgets(
    'B08 B09 B14 C04: a restored 429 survives repeated reconnects and suspension',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final key = f.keys.single;
      f.offline = false;
      f.lookup = (ids) async {
        if (f.reads.length <= 2) {
          throw ApiFailure(
            ApiFailureKind.rateLimited,
            retryAt: f.now().add(const Duration(seconds: 10)),
          );
        }
        return ids.map(f.grant).toList();
      };
      f.delivery.setForeground(false);
      f.delivery.setForeground(true);
      await tester.pump();
      expect(f.reads, hasLength(1));
      await f.advance(2000);
      f.delivery.setForeground(false);
      await f.advance(1000);
      f.delivery.setForeground(true);
      f.reconnect();
      f.invalidate();
      await f.advance(6999);
      expect(f.reads, hasLength(1));
      expect(f.keys, [key]);
      await f.advance(1);
      expect(f.reads, hasLength(2));
      f.reconnect();
      f.reconnect();
      await f.advance(9999);
      expect(f.reads, hasLength(2));
      expect(f.sends, hasLength(1));
      await f.advance(1);
      await f.advance(60000);
      expect(f.reads, hasLength(3));
      expect(f.sends.map((m) => m.key), [key, key]);
    },
  );

  testWidgets(
    'B01: restoration retries a throttled lookup even without another signal',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      f.offline = false;
      f.lookup = (ids) async {
        if (f.reads.length == 1) {
          throw ApiFailure(
            ApiFailureKind.rateLimited,
            retryAt: f.now().add(const Duration(seconds: 7)),
          );
        }
        return ids.map(f.grant).toList();
      };
      f.close();
      await f.mount();
      await f.advance(6999);
      expect(f.reads, hasLength(1));
      expect(f.sends, hasLength(1));
      await f.advance(1);
      expect(f.reads, hasLength(2));
      expect(f.sends, hasLength(2));
    },
  );

  testWidgets(
    'A05: a temporary verification failure keeps the key and delays the next lookup',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final key = f.keys.single;
      f.lookup = (ids) async {
        if (f.reads.length == 1) throw const ApiFailure(ApiFailureKind.network);
        return ids.map(f.grant).toList();
      };
      f.reconnect();
      await tester.pump();
      f.delivery.authorize(f.grant(testMatch));
      f.delivery.resume();
      await f.advance(1999);
      expect(f.sends, hasLength(1));
      expect(f.keys, [key]);
      expect(f.reads, hasLength(1));
      await f.advance(1);
      expect(f.reads, hasLength(2));
      expect(f.sends.map((m) => m.key), [key, key]);
    },
  );

  testWidgets(
    'A06: a newer invalidation wins over a late positive lookup and old list',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final old = Completer<List<DeliveryGrant>>(),
          fresh = Completer<List<DeliveryGrant>>();
      f.lookup = (_) => f.reads.length == 1 ? old.future : fresh.future;
      f.reconnect();
      await tester.pump();
      final revision = f.delivery.revision;
      f.invalidate();
      await f.advance(300);
      old.complete([f.grant(testMatch)]);
      await tester.pump();
      f.delivery.authorize(f.grant(testMatch), readRevision: revision);
      f.delivery.resume();
      expect(f.sends, hasLength(1));
      expect(f.keys, hasLength(1));
      fresh.complete([]);
      await tester.pump();
      expect(f.delivery.revoked(testMatch), isTrue);
      expect(f.keys, isEmpty);
    },
  );

  testWidgets('A09: a late lookup cannot affect a new account', (tester) async {
    final f = _Scenario(tester);
    await f.start();
    await f.queue();
    final old = Completer<List<DeliveryGrant>>();
    f.lookup = (_) => old.future;
    f.reconnect();
    await tester.pump();
    await f.session.logout();
    await f.drafts.ready;
    f.user = secondMatch;
    await f.session.establish(rotatedTokens);
    await f.drafts.ready;
    await tester.pump();
    expect(f.session.identity?.userId, secondMatch);
    old.complete([f.grant(testMatch)]);
    await tester.pump();
    expect(f.sends, hasLength(1));
    expect(f.keys, isEmpty);
    await f.queue();
    expect(f.sends, hasLength(2));
    expect(f.sends.last.key, isNot(f.sends.first.key));
  });

  testWidgets(
    'A10: revocation after confirmation cancels the send before transport',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final subscription = f.delivery.updates.listen((event) {
        if (f.drafts.outbox.sending(event.id)) f.revoke();
      });
      addTearDown(subscription.cancel);
      f.reconnect();
      await tester.pump();
      expect(f.reads, hasLength(1));
      expect(f.sends, hasLength(1));
      expect(f.keys, isEmpty);
    },
  );

  testWidgets(
    'A11: new recipients wait for their own batch while a lookup is running',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final first = Completer<List<DeliveryGrant>>();
      f.lookup = (ids) async =>
          f.reads.length == 1 ? first.future : ids.map(f.grant).toList();
      f.reconnect();
      await tester.pump();
      await f.queue(secondMatch);
      expect(f.keys, hasLength(2));
      expect(f.sends, hasLength(1));
      first.complete([f.grant(testMatch)]);
      await tester.pump();
      expect(f.reads, [
        {testMatch},
        {secondMatch},
      ]);
      expect(f.keys, isEmpty);
      expect(f.sends, hasLength(3));
    },
  );

  testWidgets(
    'A01 A04: a stream gap invalidates a still-cached grant after a server error',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      f.offline = false;
      f.transmit = (_) async => throw const ApiFailure(ApiFailureKind.server);
      await f.queue();
      expect(f.reads, isEmpty);
      f.lookup = (_) async => [];
      f.reconnect();
      await tester.pump();
      await f.advance(30000);
      expect(f.reads, hasLength(1));
      expect(f.sends, hasLength(1));
      expect(f.keys, isEmpty);
    },
  );

  testWidgets(
    'A06 A13: a send timeout during a lookup makes that result stale for its recipient',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      f.offline = false;
      final result = Completer<ChatMessage>();
      final old = Completer<List<DeliveryGrant>>();
      f.transmit = (_) => result.future;
      f.lookup = (_) async => f.reads.length == 1 ? old.future : [];
      final sending = f.queue();
      await tester.pump();
      f.reconnect();
      await tester.pump();
      expect(f.reads, hasLength(1));
      result.completeError(const ApiFailure(ApiFailureKind.timeout));
      await sending;
      f.transmit = null;
      old.complete([f.grant(testMatch)]);
      await tester.pump();
      await f.advance(2000);
      expect(f.sends, hasLength(1));
      expect(f.reads, hasLength(2));
      expect(f.delivery.revoked(testMatch), isTrue);
    },
  );

  testWidgets(
    'A13: late acknowledgement settles only the original claim while permission is unknown',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      f.offline = false;
      final result = Completer<ChatMessage>();
      final check = Completer<List<DeliveryGrant>>();
      f.transmit = (_) => result.future;
      f.lookup = (_) => check.future;
      final sending = f.queue();
      await tester.pump();
      await f.queue();
      final keys = f.keys;
      f.reconnect();
      await tester.pump();
      expect(f.sends, hasLength(1));
      result.complete(f.confirmed(f.sends.single));
      await sending;
      await tester.pump();
      expect(f.keys, [keys.last]);
      expect(f.sends, hasLength(1));
      check.complete([]);
      await tester.pump();
      expect(f.keys, isEmpty);
      expect(f.sends, hasLength(1));
    },
  );

  for (final action in ['logout', 'switch', 'revoke', 'dispose', 'denied']) {
    testWidgets('B10-B13 C02 C03 C09: $action stops automatic recovery', (
      tester,
    ) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final key = f.keys.single;
      f.lookup = (_) async {
        if (action == 'denied') {
          throw const ApiFailure(ApiFailureKind.forbidden, statusCode: 403);
        }
        throw ApiFailure(
          ApiFailureKind.rateLimited,
          retryAt: f.now().add(const Duration(seconds: 10)),
        );
      };
      f.reconnect();
      await tester.pump();
      switch (action) {
        case 'logout':
        case 'switch':
          await f.session.logout();
          await f.drafts.ready;
          if (action == 'switch') {
            f.user = secondMatch;
            await f.session.establish(rotatedTokens);
            await f.drafts.ready;
          }
        case 'revoke':
          f.revoke();
        case 'dispose':
          f.close();
      }
      await f.advance(60000);
      expect(f.reads, hasLength(1));
      expect(f.sends, hasLength(1));
      if (action == 'denied' || action == 'dispose') {
        expect(f.keys, [key]);
      } else {
        expect(f.keys, isEmpty);
      }
    });
  }

  testWidgets(
    'B09 B14: a cold restart honors the remainder of an account deadline',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final key = f.keys.single;
      f.lookup = (ids) async {
        if (f.reads.length == 1) {
          throw ApiFailure(
            ApiFailureKind.rateLimited,
            retryAt: f.now().add(const Duration(seconds: 50)),
          );
        }
        return ids.map(f.grant).toList();
      };
      f.reconnect();
      await tester.pump();
      await f.advance(10000);
      f.close();
      await f.mount();
      await f.advance(39999);
      expect(f.reads, hasLength(1));
      expect(f.keys, [key]);
      await f.advance(1);
      expect(f.sends.map((m) => m.key), [key, key]);
      expect(f.keys, isEmpty);
    },
  );

  testWidgets('B05 B06: a huge numeric delay never wraps to a short timer', (
    tester,
  ) async {
    final f = _Scenario(tester);
    await f.start();
    await f.queue();
    f.response = () async =>
        http.Response('{}', 429, headers: {'retry-after': '9' * 50});
    f.reconnect();
    await tester.pump();
    await f.advance(86400001);
    expect(f.reads, hasLength(1));
    expect(f.sends, hasLength(1));
    expect(f.delivery.lookupRetryAt?.year, 9999);
    f.close();
  });

  testWidgets(
    'A05 A06: snapshot invalidation during a lookup discards stale access and retries while live',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      final key = f.keys.single;
      final stale = Completer<http.Response>();
      f.response = () async => f.reads.length == 1
          ? stale.future
          : jsonResponse({
              'matches': [publicMatchJson()],
              'next_cursor': null,
            });
      f.reconnect();
      await tester.pump();
      f.repo.invalidate();
      stale.complete(
        jsonResponse({'matches': <Object>[], 'next_cursor': null}),
      );
      await tester.pump();
      await f.advance(1999);
      expect(f.keys, [key]);
      expect(f.reads, hasLength(1));
      await f.advance(1);
      expect(f.reads, hasLength(2));
      expect(f.sends.map((m) => m.key), [key, key]);
    },
  );

  testWidgets(
    'B09 C04: a list refresh throttled before the worker runs shares its deadline',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      final c = MatchesController(
        f.repo,
        delivery: f.delivery,
        realtime: QuietRealtime(f.session),
        now: f.now,
      );
      addTearDown(c.dispose);
      await c.activate();
      await f.queue();
      f.invalidate();
      f.offline = false;
      var requests = 0;
      f.response = () async => ++requests == 1
          ? http.Response('{}', 429, headers: {'retry-after': '10'})
          : jsonResponse({
              'matches': [publicMatchJson()],
              'next_cursor': null,
            });
      await c.refresh();
      await f.advance(300);
      expect(requests, 1);
      c.suspend();
      f.reconnect();
      await f.advance(9699);
      expect(requests, 1);
      expect(f.sends, hasLength(1));
      await f.advance(1);
      expect(requests, 2);
      expect(f.sends, hasLength(2));
    },
  );

  testWidgets(
    'C04: manual match refresh and send cannot bypass a shared endpoint cooldown',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      final c = MatchesController(
        MatchesRepository(f.session),
        delivery: f.delivery,
        realtime: QuietRealtime(f.session),
        now: f.now,
      );
      addTearDown(c.dispose);
      await c.activate();
      await c.openChat(testMatch);
      await f.queue();
      var requests = 0;
      f.response = () async {
        if (++requests == 1) {
          return http.Response('{}', 429, headers: {'retry-after': '10'});
        }
        return defaultMatchesResponse(
          http.Request('GET', Uri.parse('https://api.example/api/matches/me')),
        );
      };
      f.reconnect();
      await tester.pump();
      await c.refresh();
      await f.delivery.retry(testMatch);
      await f.advance(9999);
      expect(requests, 1);
      expect(f.sends, hasLength(1));
      await f.advance(1);
      expect(requests, 2);
      expect(f.sends, hasLength(2));
      c.suspend();
    },
  );

  testWidgets(
    'A07: stream state and connected frame share one verification even when the worker subscribed first',
    (tester) async {
      final requests = <String>[];
      var outage = true;
      final session = testSession((r) async {
        if (r.url.path == '/api/matches/me') requests.add('list');
        if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
          requests.add('send');
          if (outage) throw http.ClientException('offline');
          return jsonResponse(
            messageJson(id: outgoingId, sender: testUser, content: 'text'),
            201,
          );
        }
        return defaultMatchesResponse(r);
      });
      await session.establish(testTokens);
      addTearDown(session.dispose);
      final source = QuietRealtime(session);
      final hub = RealtimeHub(session, source: source);
      addTearDown(hub.dispose);
      final drafts = DraftController(session, MemoryDraftVault());
      addTearDown(drafts.dispose);
      final repo = MatchesRepository(session);
      final delivery = MessageDelivery(
        drafts,
        events: hub.channel(),
        lookup: (ids, scope) => lookupPending(repo, ids, scope),
      );
      addTearDown(delivery.dispose);
      await drafts.ready;
      final item = UserMatch.fromJson(
        publicMatchJson(),
        testUser,
        photoUrls: session.photoUrls,
      );
      await delivery.submit(permissionFor(repo, item), 'text');
      final view = MatchesController(
        repo,
        realtime: hub.channel(),
        delivery: delivery,
      );
      addTearDown(view.dispose);
      await view.activate();
      expect(requests, ['send', 'list']);
      requests.clear();
      outage = false;
      for (var i = 0; i < 3; i++) {
        source.onState?.call(false, null);
        source.onState?.call(true, null);
        source.emit(const MobileSignal('connected'));
      }
      await tester.pump();
      expect(requests, ['list', 'send']);
      expect(drafts.outbox.pendingIds, isEmpty);
      view.suspend();
    },
  );

  testWidgets('a normal queue does not require an extra lookup for each send', (
    tester,
  ) async {
    final f = _Scenario(tester);
    await f.start();
    f.offline = false;
    await f.queue();
    await f.queue();
    f.reconnect();
    await tester.pump();
    expect(f.sends, hasLength(2));
    expect(f.reads, isEmpty);
  });

  testWidgets(
    'B04 B08: repeated unhelpful 429 headers follow one bounded backoff sequence',
    (tester) async {
      final f = _Scenario(tester);
      await f.start();
      await f.queue();
      f.lookup = (ids) async {
        if (f.reads.length <= 5) {
          throw const ApiFailure(ApiFailureKind.rateLimited);
        }
        return ids.map(f.grant).toList();
      };
      f.reconnect();
      await tester.pump();
      var calls = 1;
      for (final delay in [2, 5, 10, 20, 20]) {
        f.reconnect();
        await f.advance(delay * 1000 - 1);
        expect(f.reads, hasLength(calls));
        expect(f.sends, hasLength(1));
        await f.advance(1);
        expect(f.reads, hasLength(++calls));
      }
      expect(f.sends, hasLength(2));
      expect(f.keys, isEmpty);
    },
  );
}
