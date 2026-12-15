import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/app/session_repositories.dart';
import 'package:histae_app/core/network/request_cancellation.dart';
import 'package:histae_app/core/realtime/realtime_client.dart';
import 'package:histae_app/features/drafts/application/draft_controller.dart';
import 'package:histae_app/features/drafts/application/message_outbox.dart';
import 'package:histae_app/features/drafts/data/draft_snapshot.dart';
import 'package:histae_app/features/drafts/data/draft_vault.dart';
import 'package:histae_app/features/matches/data/matches_repository.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/matches_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a retry outside the send window never extends the grant', (
    tester,
  ) async {
    var attempts = 0;
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        attempts++;
        throw http.ClientException('offline');
      }
      return defaultMatchesResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    var now = DateTime.now().toUtc();
    final c = testMatches(
      MatchesRepository(session),
      realtime: QuietRealtime(session),
      now: () => now,
    );
    await c.activate();
    await c.openChat(testMatch);
    await c.send('one');
    expect(attempts, 1);
    c.dispose();
    now = now.add(const Duration(days: 365));
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, 1);
  });

  test(
    'session restores and verifies delivery without a match controller',
    () async {
      final sent = <String>[];
      final session = testSession((r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
          sent.add(r.headers['Idempotency-Key']!);
          return jsonResponse(
            messageJson(id: outgoingId, sender: testUser, content: 'later'),
            201,
          );
        }
        return defaultMatchesResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final vault = MemoryDraftVault();
      final initial = DraftController(session, vault);
      await initial.ready;
      initial.outbox.prepare(testMatch, 'later');
      await initial.flush();
      final key = initial.outbox.pendingFor(testMatch)!.key;
      initial.dispose();
      final scope = SessionRepositories(session, draftVault: vault);
      addTearDown(scope.dispose);
      await scope.drafts.ready;
      await pumpEventQueue();
      expect(sent, [key]);
      expect(vault.value, isNull);
    },
  );

  test(
    'a restored send waits for a verified match without opening a chat',
    () async {
      final sent = <String>[];
      final session = testSession((r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
          sent.add(r.headers['Idempotency-Key']!);
          return jsonResponse(
            messageJson(id: outgoingId, sender: testUser, content: 'later'),
            201,
          );
        }
        return defaultMatchesResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final vault = MemoryDraftVault();
      final initial = DraftController(session, vault);
      await initial.ready;
      initial.outbox.prepare(testMatch, 'later');
      await initial.flush();
      final key = initial.outbox.pendingFor(testMatch)!.key;
      initial.dispose();
      final restored = DraftController(session, vault);
      addTearDown(restored.dispose);
      await restored.ready;
      expect(sent, isEmpty);
      final c = testMatches(
        MatchesRepository(session),
        drafts: restored,
        realtime: QuietRealtime(session),
      );
      addTearDown(c.dispose);
      await c.activate();
      await pumpEventQueue();
      expect(c.selectedId, isNull);
      expect(sent, [key]);
      expect(vault.value, isNull);
    },
  );

  test('overflow preserves the draft and all earlier intent keys', () {
    final outbox = MessageOutbox();
    for (var i = 0; i < MessageOutbox.maxPending; i++) {
      expect(outbox.prepare(testMatch, 'item $i'), isTrue);
    }
    final before = outbox.pendingMessages(testMatch);
    outbox.setDraft(testMatch, 'last');
    expect(outbox.prepare(testMatch, 'last'), isFalse);
    expect(outbox.pendingMessages(testMatch), before);
    expect(outbox.draftFor(testMatch), 'last');
  });

  test('revocation cancels the worker and rejects late confirmation', () async {
    final reply = Completer<http.Response>(), started = Completer<void>();
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        started.complete();
        return reply.future;
      }
      return defaultMatchesResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final vault = MemoryDraftVault();
    final scope = SessionRepositories(session, draftVault: vault);
    addTearDown(scope.dispose);
    await scope.drafts.ready;
    final grant = (await scope.delivery.lookup({
      testMatch,
    }, RequestCancellation())).single;
    final confirmed = <String>[];
    final sub = scope.delivery.updates.listen((e) {
      if (e.confirmed != null) confirmed.add(e.id);
    });
    addTearDown(sub.cancel);
    final sending = scope.delivery.submit(grant, 'later');
    await started.future;
    await Future.wait([
      scope.delivery.retry(testMatch),
      scope.delivery.retry(testMatch),
    ]);
    scope.delivery.signal(
      const MobileSignal('match.ended', matchId: testMatch, ended: true),
    );
    reply.complete(
      jsonResponse(
        messageJson(id: outgoingId, sender: testUser, content: 'later'),
        201,
      ),
    );
    await sending;
    await scope.drafts.flush();
    expect(confirmed, isEmpty);
    expect(vault.value, isNull);
    expect(scope.drafts.outbox.pendingIds, isEmpty);
  });

  test('queued sends survive closing the chat and are stored before the first response', () async {
    final first = Completer<http.Response>(), started = Completer<void>();
    final sent = <String>[];
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        sent.add(r.headers['Idempotency-Key']!);
        if (sent.length == 1) {
          started.complete();
          return first.future;
        }
        return jsonResponse(
          messageJson(id: incomingId, sender: testUser, content: 'two'),
          201,
        );
      }
      return defaultMatchesResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final vault = MemoryDraftVault();
    final drafts = DraftController(session, vault);
    addTearDown(drafts.dispose);
    final c = testMatches(
      MatchesRepository(session),
      drafts: drafts,
      realtime: QuietRealtime(session),
    );
    addTearDown(c.dispose);
    await c.activate();
    await c.openChat(testMatch);
    final sending = c.send('one');
    await started.future;
    await c.send('two');
    final saved = DraftSnapshot.decode(vault.value!);
    expect(saved.pending, hasLength(2));
    c.closeChat(testMatch);
    first.complete(
      jsonResponse(
        messageJson(id: outgoingId, sender: testUser, content: 'one'),
        201,
      ),
    );
    await sending;
    expect(sent, saved.pending.map((i) => i.key));
    expect(vault.value, isNull);
    expect(c.messages, isEmpty);
  });

  test('global invalidation hides work until a fresh grant and permanent removal purges it', () async {
    final sent = <String>[];
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        sent.add(r.headers['Idempotency-Key']!);
        throw http.ClientException('synthetic');
      }
      return defaultMatchesResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final vault = MemoryDraftVault();
    final drafts = DraftController(session, vault);
    addTearDown(drafts.dispose);
    final realtime = QuietRealtime(session);
    final c = testMatches(
      MatchesRepository(session),
      drafts: drafts,
      realtime: realtime,
    );
    addTearDown(c.dispose);
    await c.activate();
    await c.openChat(testMatch);
    await c.send('one');
    c.setDraft(testMatch, 'two');
    await drafts.flush();
    realtime.emit(const MobileSignal('matches.invalidated'));
    expect(c.pendingMessage, isNull);
    expect(c.draftFor(testMatch), isEmpty);
    expect(drafts.messages, isEmpty);
    await c.resumeSend();
    expect(sent, hasLength(1));
    await c.refresh();
    expect(c.pendingMessage?.key, sent.first);
    expect(c.draftFor(testMatch), 'two');
    realtime.emit(
      const MobileSignal('match.updated', matchId: testMatch, ended: true),
    );
    await drafts.flush();
    expect(vault.value, isNull);
    expect(c.pendingMessage, isNull);
    expect(c.draftFor(testMatch), isEmpty);
  });

  testWidgets('history reads per event after loading twelve pages', (
    tester,
  ) async {
    int lists = 0, histories = 0;
    final session = testSession((r) async {
      if (r.url.path == '/api/matches/me') lists++;
      if (r.url.path.endsWith('/messages')) {
        histories++;
        final i = int.parse(r.url.queryParameters['cursor'] ?? '0');
        return jsonResponse({
          'messages': [
            messageJson(
              id: '00000000-0000-4000-8000-${i.toString().padLeft(12, "0")}',
            ),
          ],
          'next_cursor': i < 11 ? '${i + 1}' : null,
        });
      }
      return defaultMatchesResponse(r);
    });
    await session.establish(testTokens);
    final rt = QuietRealtime(session);
    final c = testMatches(MatchesRepository(session), realtime: rt);
    try {
      await c.activate();
      await c.openChat(testMatch);
      for (var i = 0; i < 11; i++) {
        await c.older();
      }
      expect(c.messages, hasLength(12));
      for (final type in [
        'message.created',
        'burst',
        'duplicate',
        'reversed',
        'message.read',
        'connected',
        'matches.invalidated',
      ]) {
        lists = 0;
        histories = 0;
        final count = switch (type) {
          'burst' => 100,
          'duplicate' || 'reversed' => 2,
          _ => 1,
        };
        for (var i = 0; i < count; i++) {
          rt.emit(
            MobileSignal(
              switch (type) {
                'burst' || 'duplicate' => 'message.created',
                'reversed' => i == 0 ? 'message.read' : 'message.created',
                _ => type,
              },
              id: type == 'duplicate' ? 'same' : 'event-${count - i}',
              matchId: type == 'connected' || type == 'matches.invalidated'
                  ? null
                  : testMatch,
            ),
          );
        }
        await tester.pump(const Duration(milliseconds: 181));
        await tester.pump();
        debugPrint('MEASURE $type $lists $histories');
        expect(lists, 1);
        expect(histories, type == 'connected' ? 12 : 1);
        expect(c.messages, hasLength(type == 'matches.invalidated' ? 1 : 12));
      }
    } finally {
      c.dispose();
      session.dispose();
    }
  });

  testWidgets('a burst of match events schedules a single list read', (
    tester,
  ) async {
    var reads = 0;
    final session = testSession((r) async {
      if (r.url.path == '/api/matches/me') reads++;
      return defaultMatchesResponse(r);
    });
    await session.establish(testTokens);
    final realtime = QuietRealtime(session);
    final c = testMatches(MatchesRepository(session), realtime: realtime);
    await c.activate();
    final initial = reads;
    for (var i = 0; i < 100; i++) {
      realtime.emit(const MobileSignal('message.created', matchId: testMatch));
    }
    await tester.pump(const Duration(milliseconds: 181));
    expect(reads, initial + 1);
    c.dispose();
    session.dispose();
  });

  test('reconnected realtime resumes a pending send immediately with its original key', () async {
    final keys = <String?>[];
    final session = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        keys.add(r.headers['Idempotency-Key']);
        if (keys.length == 1) {
          throw http.ClientException('Synthetic connection switch');
        }
        return jsonResponse(
          messageJson(
            id: outgoingId,
            sender: testUser,
            content: 'Changement de réseau',
          ),
          201,
        );
      }
      return defaultMatchesResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final realtime = QuietRealtime(session);
    final c = testMatches(MatchesRepository(session), realtime: realtime);
    addTearDown(c.dispose);
    await c.activate();
    await c.openChat(testMatch);
    await c.send('Changement de réseau');
    c.delivery.events.onState?.call(false, null);
    c.delivery.events.onState?.call(true, null);
    await pumpEventQueue();
    expect(keys, hasLength(2));
    expect(keys.first, keys.last);
    expect(c.pendingMessages, isEmpty);
  });

  test(
    'repeated reconnects share the same bounded retry budget and key',
    () async {
      final keys = <String>[];
      final session = testSession((r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
          keys.add(r.headers['Idempotency-Key']!);
          throw http.ClientException('Synthetic outage');
        }
        return defaultMatchesResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final realtime = QuietRealtime(session);
      final c = testMatches(MatchesRepository(session), realtime: realtime);
      addTearDown(c.dispose);
      await c.activate();
      await c.openChat(testMatch);
      await c.send('Offline');
      for (var i = 0; i < 7; i++) {
        c.delivery.events.onState?.call(false, null);
        c.delivery.events.onState?.call(true, null);
        await pumpEventQueue();
      }
      expect(keys, hasLength(5));
      expect(c.pendingMessages, hasLength(1));
      await c.resumeSend();
      expect(keys, hasLength(6));
      expect(keys.toSet(), hasLength(1));
    },
  );

  test('process loss restores ordered send keys, including a message queued before the lower limit', () async {
    final vault = MemoryDraftVault();
    final lostResponse = Completer<http.Response>();
    final keys = <String>[];
    final server = <String, Map<String, dynamic>>{};
    final firstSession = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        final key = r.headers['Idempotency-Key']!;
        keys.add(key);
        server[key] = messageJson(
          id: outgoingId,
          sender: testUser,
          content:
              (jsonDecode(r.body) as Map<String, dynamic>)['content'] as String,
        );
        return lostResponse.future;
      }
      return defaultMatchesResponse(r);
    });
    await firstSession.establish(testTokens);
    final local = DraftController(firstSession, vault);
    final first = testMatches(
      MatchesRepository(firstSession),
      drafts: local,
      realtime: QuietRealtime(firstSession),
    );
    await first.activate();
    await first.openChat(testMatch);
    final sending = first.send('Premier message');
    await pumpEventQueue();
    expect(keys, hasLength(1));
    await first.send('Deuxième message');
    first.setDraft(testMatch, 'Mon texte suivant');
    await local.flush();
    // The second process starts from the last durable bytes, without relying on
    // any dispose callback from the killed process.
    final beforeUpdate = DraftSnapshot.decode(vault.value!);
    expect(beforeUpdate.pending.map((i) => i.content), [
      'Premier message',
      'Deuxième message',
    ]);
    // The previous app version accepted this message before its response was lost.
    final legacyText = 'a' * 501;
    final encoded = jsonDecode(vault.value!) as Map<String, dynamic>;
    final queue = encoded['pending'] as List<dynamic>;
    (queue.first as Map<String, dynamic>)['content'] = legacyText;
    final legacyKey = beforeUpdate.pending.first.key;
    server[legacyKey]!['content'] = legacyText;
    final afterKill = MemoryDraftVault()..value = jsonEncode(encoded);
    final snapshot = DraftSnapshot.decode(afterKill.value!);
    first.dispose();
    lostResponse.completeError(http.ClientException('Synthetic lost response'));
    await sending;
    local.dispose();
    firstSession.dispose();

    final restoredSession = testSession((r) async {
      if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
        final key = r.headers['Idempotency-Key']!;
        keys.add(key);
        if (key == legacyKey) {
          expect(jsonDecode(r.body), {'content': legacyText});
        }
        final value = server.putIfAbsent(
          key,
          () => messageJson(
            id: incomingId,
            sender: testUser,
            content:
                (jsonDecode(r.body) as Map<String, dynamic>)['content']
                    as String,
          ),
        );
        return jsonResponse(value, 201);
      }
      return defaultMatchesResponse(r);
    });
    addTearDown(restoredSession.dispose);
    await restoredSession.establish(rotatedTokens);
    final restoredDrafts = DraftController(restoredSession, afterKill);
    addTearDown(restoredDrafts.dispose);
    final restored = testMatches(
      MatchesRepository(restoredSession),
      drafts: restoredDrafts,
      realtime: QuietRealtime(restoredSession),
    );
    addTearDown(restored.dispose);
    await restored.activate();
    await restored.openChat(testMatch);
    await pumpEventQueue();
    expect(keys, [
      snapshot.pending[0].key,
      snapshot.pending[0].key,
      snapshot.pending[1].key,
    ]);
    expect(server, hasLength(2));
    expect(restored.pendingMessages, isEmpty);
    expect(restored.draftFor(testMatch), 'Mon texte suivant');
    await restoredDrafts.flush();
    expect(DraftSnapshot.decode(afterKill.value!).pending, isEmpty);
    await restoredSession.logout();
    await restoredDrafts.ready;
    expect(afterKill.value, isNull);
  });

  testWidgets(
    'transient network failure retries with the same key without clearing the next draft',
    (tester) async {
      final keys = <String?>[];
      final session = testSession((r) async {
        if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
          keys.add(r.headers['Idempotency-Key']);
          if (keys.length == 1) {
            throw http.ClientException('Synthetic Wi-Fi loss');
          }
          return jsonResponse(
            messageJson(id: outgoingId, sender: testUser, content: 'À envoyer'),
            201,
          );
        }
        return defaultMatchesResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final c = testMatches(
        MatchesRepository(session),
        realtime: QuietRealtime(session),
      );
      addTearDown(c.dispose);
      await c.activate();
      await c.openChat(testMatch);
      await c.send('À envoyer');
      c.setDraft(testMatch, 'Je continue à écrire');
      expect(keys, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(keys, hasLength(2));
      expect(keys.first, keys.last);
      expect(c.pendingMessages, isEmpty);
      expect(c.draftFor(testMatch), 'Je continue à écrire');
      c.suspend();
    },
  );
}
