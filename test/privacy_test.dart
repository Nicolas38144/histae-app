import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/api_client.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/features/auth/application/session_controller.dart';
import 'package:histae_app/features/auth/data/session_vault.dart';
import 'package:histae_app/features/auth/domain/auth_models.dart';
import 'package:histae_app/features/auth/domain/authenticated_session.dart'
    show ReplayPolicy;
import 'package:histae_app/features/privacy/application/privacy_controller.dart';
import 'package:histae_app/features/privacy/application/report_controller.dart';
import 'package:histae_app/features/privacy/data/privacy_models.dart';
import 'package:histae_app/features/privacy/data/privacy_repository.dart';
import 'package:histae_app/features/privacy/data/private_export_store.dart';
import 'package:http/http.dart' as http;

import 'support/auth_fixture.dart';
import 'support/discovery_fixture.dart';
import 'support/privacy_fixture.dart';

class _CancelOnRename extends RequestCancellation {
  _CancelOnRename(this.folder);
  final Directory folder;

  @override
  bool get isCancelled =>
      folder.existsSync() &&
      folder.listSync().any((file) => file.path.endsWith('.json'));
}

void main() {
  test(
    'streamed UTF-8 JSON is validated and partial files are removed',
    () async {
      final dir = await Directory.systemTemp.createTemp('histae-json-');
      addTearDown(() => dir.delete(recursive: true));
      final store = PrivateExportStore(temporaryDirectory: () async => dir);
      Future<String> save(List<int> bytes) => store.save(
        ApiDownload(
          Stream.fromIterable(bytes.map((b) => [b])),
          () {},
          bytes.length,
        ),
        RequestCancellation(),
      );
      for (final bytes in [
        for (final bad in [
          '{invalid}',
          '{"a":[1,]}',
          '{"a":01}',
          '{"a":1e}',
          '{"a":false,}',
          '{"a": "x}',
          '{}{}',
          r'{"b":"\u12z4"}',
          '{"x": [true, falsx, null]}',
          '{"x": 1.}',
        ])
          utf8.encode(bad),
        [123, 34, 255, 34, 58, 48, 125],
      ]) {
        await expectLater(
          save(bytes),
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.kind,
              'kind',
              ApiFailureKind.invalidResponse,
            ),
          ),
        );
        expect(
          await dir.list(recursive: true).where((e) => e is File).toList(),
          isEmpty,
        );
      }
      const good = r'{"clé":[true,null,false,-0.41e+5,{},[],{"a":"\u00AA😺"}]}';
      final path = await save(utf8.encode(good));
      expect(await File(path).readAsString(), good);
      final second = await save(utf8.encode('{}'));
      final session = testSession((r) async => defaultPrivacyResponse(r));
      await session.establish(testTokens);
      addTearDown(session.dispose);
      final parent = PrivacyController(session, exportStore: store)
        ..exportPath = second;
      final assisted = PrivacyController(session, exportStore: store)
        ..exportPath = path;
      addTearDown(parent.dispose);
      addTearDown(assisted.dispose);
      final chooser = Completer<void>();
      final sharing = assisted.shareExport((_) => chooser.future);
      parent.suspend();
      assisted.suspend();
      await store.clean(path: second);
      expect(await File(second).exists(), isFalse);
      expect(await File(path).exists(), isTrue);
      chooser.complete();
      await sharing;
      await assisted.resume();
      expect(assisted.exportPath, isNull);
      expect(await File(path).exists(), isFalse);
    },
  );
  for (final chain in [
    ['A', 'A'],
    ['A', 'B', 'A'],
  ]) {
    test('session pagination stops at $chain until refresh', () async {
      var reads = 0;
      final session = testSession((r) async {
        if (r.url.path == '/api/auth/sessions') {
          return jsonResponse({
            'sessions': [mobileSessionJson()],
            'next_cursor': reads < chain.length ? chain[reads++] : null,
          });
        }
        return defaultPrivacyResponse(r);
      });
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final c = PrivacyController(session);
      addTearDown(c.dispose);
      await c.enter(PrivacySection.sessions);
      for (var i = 1; i < chain.length; i++) {
        await c.load(more: true);
      }
      expect(c.failure?.code, 'invalid_pagination');
      expect(c.cursor, isNull);
      expect(c.sessions, hasLength(1));
      await c.load(more: true);
      expect(c.failure?.code, 'invalid_pagination');
      await c.load();
      expect(c.failure, isNull);
    });
  }

  test('an export cancelled during rename leaves no shareable file', () async {
    final dir = await Directory.systemTemp.createTemp('histae-rename-');
    final store = PrivateExportStore(temporaryDirectory: () async => dir);
    final folder = Directory(
      '${dir.path}${Platform.pathSeparator}histae_private_exports',
    );
    final download = ApiDownload(Stream.value([123, 125]), () {}, 2);
    await expectLater(
      store.save(download, _CancelOnRename(folder)),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.kind,
          'kind',
          ApiFailureKind.cancelled,
        ),
      ),
    );
    expect(await folder.list().toList(), isEmpty);
    await folder.delete();
    await dir.delete();
  });

  test('report 201 validates owner and match, while 429 blocks repeated sends until Retry-After', () async {
    var limited = false, calls = 0;
    final session = testSession((r) async {
      if (r.url.path == '/api/reports') {
        calls++;
        if (limited) {
          return apiError(429, 'report_rate_limit_exceeded', retryAfter: '30');
        }
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        expect(body['match_id'], privacyId);
        expect(body.containsKey('description'), isFalse);
        return jsonResponse({
          'id': otherSessionId,
          'reporter_id': testUser,
          'reported_id': candidateOne,
          'match_id': privacyId,
          'reason': 'spam',
          'status': 'pending',
          'created_at': '2026-10-16T00:00:00Z',
        }, 201);
      }
      return defaultPrivacyResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final accepted = ReportController(
      PrivacyRepository(session),
      candidateOne,
      matchId: privacyId,
    );
    addTearDown(accepted.dispose);
    await accepted.submit(ReportReason.spam, '  ');
    expect(accepted.submitted, isTrue);
    expect(accepted.alreadyPending, isFalse);
    limited = true;
    final held = ReportController(PrivacyRepository(session), candidateTwo);
    addTearDown(held.dispose);
    await held.submit(ReportReason.other, 'description');
    expect(held.retrySeconds, greaterThan(0));
    await held.submit(ReportReason.spam, 'autre');
    expect(calls, 2);
    expect(held.pending!.reason, ReportReason.other);
  });
  test('account deletion crosses durable closing barrier once, accepts 202 then purges tokens and resources', () async {
    final vault = MemorySessionVault();
    var deletes = 0;
    final result = Completer<http.Response>();
    final session = testSession((r) async {
      if (r.method == 'DELETE' && r.url.path == '/api/users/me') {
        deletes++;
        expect(SessionRecord.decode(vault.value)!.phase, 'closing');
        expect(vault.value, isNot(contains(testTokens.refreshToken)));
        expect(vault.value, isNot(contains(deletionToken)));
        expect(jsonDecode(r.body), {'confirmation_token': deletionToken});
        expect(r.headers['Authorization'], 'Bearer ${testTokens.accessToken}');
        return result.future;
      }
      return defaultPrivacyResponse(r);
    }, vault: vault);
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final controller = PrivacyController(
      session,
      exportStore: PreviewExportStore(),
    );
    addTearDown(controller.dispose);
    await controller.enter(PrivacySection.sessions);
    expect(controller.sessions, isNotEmpty);
    final first = session.eraseAccount(deletionToken),
        second = session.eraseAccount(deletionToken);
    await Future<void>.delayed(Duration.zero);
    expect(controller.sessions, isEmpty);
    expect(session.resourceRevision, greaterThan(0));
    await expectLater(
      session.request(
        'GET',
        '/api/auth/me',
        expectedStatus: 200,
        replay: ReplayPolicy.read,
      ),
      throwsA(isA<ApiFailure>()),
    );
    result.complete(
      jsonResponse({'request_id': privacyId, 'status': 'in_progress'}, 202),
    );
    await Future.wait([first, second]);
    expect(deletes, 1);
    expect(session.phase, SessionPhase.signedOut);
    expect(session.notice, 'erasure_accepted');
    expect(session.identity, isNull);
    expect(SessionRecord.decode(vault.value)!.phase, 'signed_out');
  });
  test('lost deletion response is not replayed or probed, closing marker cold restore never refreshes', () async {
    final calls = <String>[];
    final vault = MemorySessionVault();
    final session = testSession((r) async {
      calls.add(r.url.path);
      if (r.method == 'DELETE') {
        throw const SocketException('synthetic lost response');
      }
      return defaultPrivacyResponse(r);
    }, vault: vault);
    await session.establish(testTokens);
    calls.clear();
    await session.eraseAccount(deletionToken);
    expect(calls, ['/api/auth/me', '/api/users/me']);
    expect(session.notice, 'erasure_unconfirmed');
    expect(session.hasSession, isFalse);
    session.dispose();
    vault.value = const SessionRecord(
      'https://api.example',
      'closing',
    ).encode();
    calls.clear();
    final restored = testSession((r) async {
      calls.add(r.url.path);
      return defaultPrivacyResponse(r);
    }, vault: vault);
    addTearDown(restored.dispose);
    await restored.start();
    expect(calls, isEmpty);
    expect(restored.phase, SessionPhase.signedOut);
    expect(restored.notice, isNull);
  });
  test('secure storage barrier failure prevents destructive request; logout-all and current revoke close locally', () async {
    for (final action in ['storage', 'all', 'current']) {
      final vault = MemorySessionVault();
      final calls = <http.Request>[];
      final session = testSession((r) async {
        calls.add(r);
        if (r.url.path.endsWith('/logout-all')) {
          expect(jsonDecode(r.body), {'confirm': true});
          return jsonResponse({'revoked_sessions': 2});
        }
        if (r.method == 'DELETE') {
          expect(r.body, isEmpty);
          return http.Response('', 204);
        }
        return defaultPrivacyResponse(r);
      }, vault: vault);
      await session.establish(testTokens);
      calls.clear();
      if (action == 'storage') {
        vault.failWrites = true;
        await session.eraseAccount(deletionToken);
        expect(calls.map((r) => r.url.path), ['/api/auth/me']);
        expect(session.phase, SessionPhase.storageFailure);
      } else if (action == 'all') {
        await session.logoutEverywhere();
        expect(calls.map((r) => r.url.path), [
          '/api/auth/me',
          '/api/auth/logout-all',
        ]);
        expect(session.notice, 'logout_all_confirmed');
      } else {
        await session.revokeCurrentSession(privacyId);
        expect(calls.single.url.path, '/api/auth/sessions/$privacyId');
        expect(session.notice, isNull);
      }
      expect(session.hasSession, isFalse);
      session.dispose();
    }
  });

  for (final (action, path, refusal, refusedNotice, successNotice) in [
    (
      'erasure',
      '/api/users/me',
      'invalid_or_expired_deletion_token',
      'erasure_not_accepted',
      'erasure_accepted',
    ),
    (
      'logout-all',
      '/api/auth/logout-all',
      'invalid_or_expired_access_token',
      'logout_all_not_accepted',
      'logout_all_confirmed',
    ),
  ]) {
    for (final outcome in ['success', 'refusal', 'body-timeout', 'lost']) {
      test(
        '$action rotates before closing and handles $outcome without replay',
        () async {
          final vault = MemorySessionVault();
          final calls = <(String, String?, String)>[];
          var closing = false;
          final session = testSession((request) async {
            if (!closing) return defaultPrivacyResponse(request);
            final bearer = request.headers['Authorization'];
            final phase = SessionRecord.decode(vault.value)!.phase;
            calls.add((request.url.path, bearer, phase));
            if (request.url.path == '/api/auth/me' &&
                bearer == 'Bearer ${testTokens.accessToken}') {
              return apiError(401, 'invalid_or_expired_access_token');
            }
            if (request.url.path != path) {
              return defaultPrivacyResponse(request);
            }
            expect(vault.value, isNot(contains(rotatedTokens.refreshToken)));
            expect(vault.value, isNot(contains(deletionToken)));
            if (outcome == 'refusal') return apiError(401, refusal);
            if (outcome == 'body-timeout') {
              return apiError(408, 'request_body_timeout');
            }
            if (outcome == 'lost') throw const SocketException('lost response');
            return action == 'erasure'
                ? jsonResponse({
                    'request_id': privacyId,
                    'status': 'in_progress',
                  }, 202)
                : jsonResponse({'revoked_sessions': 2});
          }, vault: vault);
          addTearDown(session.dispose);
          await session.establish(testTokens);
          closing = true;
          if (action == 'erasure') {
            await session.eraseAccount(deletionToken);
          } else {
            await session.logoutEverywhere();
          }
          expect(calls, [
            ('/api/auth/me', 'Bearer ${testTokens.accessToken}', 'ready'),
            ('/api/auth/refresh', null, 'refreshing'),
            ('/api/auth/me', 'Bearer ${rotatedTokens.accessToken}', 'ready'),
            (path, 'Bearer ${rotatedTokens.accessToken}', 'closing'),
          ]);
          expect(session.phase, SessionPhase.signedOut);
          expect(session.notice, switch (outcome) {
            'success' => successNotice,
            'refusal' || 'body-timeout' => refusedNotice,
            _ =>
              action == 'erasure'
                  ? 'erasure_unconfirmed'
                  : 'logout_all_unconfirmed',
          });
        },
      );
    }
  }

  test(
    'logout-all rotates an access token about to expire before closing',
    () async {
      final vault = MemorySessionVault();
      final calls = <(String, String?, String)>[];
      final serverTime = DateTime.utc(2026, 12, 14, 12);
      final expires = serverTime.add(const Duration(seconds: 5));
      final claims = base64Url.encode(
        utf8.encode(
          jsonEncode({'exp': expires.millisecondsSinceEpoch ~/ 1000}),
        ),
      );
      final tokens = TokenPair(
        'header.$claims.signature',
        testTokens.refreshToken,
      );
      var closing = false;
      final session = testSession((request) async {
        final path = request.url.path;
        if (closing) {
          final phase = SessionRecord.decode(vault.value)!.phase;
          calls.add((path, request.headers['Authorization'], phase));
          if (path == '/api/auth/me') {
            return jsonResponse(identityJson(complete: true), 200, {
              'date': HttpDate.format(serverTime),
            });
          }
          if (path == '/api/auth/logout-all') {
            return jsonResponse({'revoked_sessions': 1});
          }
        }
        return defaultPrivacyResponse(request);
      }, vault: vault);
      addTearDown(session.dispose);
      await session.establish(tokens);
      closing = true;

      await session.logoutEverywhere();

      expect(calls, [
        ('/api/auth/me', 'Bearer ${tokens.accessToken}', 'ready'),
        ('/api/auth/refresh', null, 'refreshing'),
        (
          '/api/auth/logout-all',
          'Bearer ${rotatedTokens.accessToken}',
          'closing',
        ),
      ]);
      expect(session.notice, 'logout_all_confirmed');
    },
  );

  test('failed access preflight keeps the durable session and sends no terminal mutation', () async {
    final vault = MemorySessionVault();
    final calls = <String>[];
    var offline = false;
    final session = testSession((request) async {
      if (offline) {
        calls.add(request.url.path);
        throw const SocketException('offline');
      }
      return defaultPrivacyResponse(request);
    }, vault: vault);
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final writes = vault.writes.length;
    final controller = PrivacyController(session);
    addTearDown(controller.dispose);
    offline = true;

    await controller.logoutEverywhere();
    expect(controller.failure?.kind, ApiFailureKind.network);
    expect(controller.busy, isFalse);
    await expectLater(
      session.eraseAccount(deletionToken),
      throwsA(isA<ApiFailure>()),
    );
    expect(calls, ['/api/auth/me', '/api/auth/me']);
    expect(vault.writes, hasLength(writes));
    expect(session.hasSession, isTrue);
  });

  test(
    'a pending refresh cannot reopen the vault after terminal closure starts',
    () async {
      final vault = MemorySessionVault();
      final revoking = Completer<void>();
      final response = Completer<http.Response>();
      var accessExpired = false, refreshes = 0;
      final session = testSession((request) async {
        final path = request.url.path;
        if (path == '/api/auth/refresh') {
          refreshes++;
          if (refreshes == 1) {
            throw const SocketException('lost refresh response');
          }
        }
        if (path == '/api/auth/sessions/$privacyId') {
          revoking.complete();
          return response.future;
        }
        if (path == '/api/auth/me' && accessExpired) {
          return apiError(401, 'invalid_or_expired_access_token');
        }
        return defaultPrivacyResponse(request);
      }, vault: vault);
      addTearDown(session.dispose);
      await session.establish(testTokens);
      accessExpired = true;

      Future<Object?> readIdentity() => session.request(
        'GET',
        '/api/auth/me',
        expectedStatus: 200,
        replay: ReplayPolicy.read,
      );
      await expectLater(
        readIdentity(),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.kind,
            'kind',
            ApiFailureKind.network,
          ),
        ),
      );
      expect(session.hasPendingRefresh, isTrue);

      final closing = session.revokeCurrentSession(privacyId);
      await revoking.future;
      expect(SessionRecord.decode(vault.value)!.phase, 'closing');
      await expectLater(
        readIdentity(),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.kind,
            'kind',
            ApiFailureKind.unauthenticated,
          ),
        ),
      );
      final phaseWhileClosing = SessionRecord.decode(vault.value)!.phase;
      response.complete(http.Response('', 204));
      await closing;

      expect(phaseWhileClosing, 'closing');
      expect(refreshes, 1);
      expect(session.phase, SessionPhase.signedOut);
    },
  );
  test('reports validate raw UTF8 then keep exact intent after loss; 409 is existing report, logout drops late response', () async {
    final bodies = <String>[];
    var conflict = false;
    final late = Completer<http.Response>();
    var delay = false;
    final session = testSession((r) async {
      if (r.url.path == '/api/reports') {
        bodies.add(r.body);
        if (delay) return late.future;
        if (conflict) return apiError(409, 'report_already_pending');
        throw const SocketException('synthetic');
      }
      return defaultPrivacyResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final c = ReportController(PrivacyRepository(session), candidateOne);
    addTearDown(c.dispose);
    await c.submit(ReportReason.harassment, '😀' * 501);
    expect(bodies, isEmpty);
    expect(c.validation, isNotNull);
    await c.submit(ReportReason.harassment, ' ' * 1001);
    expect(bodies, isEmpty);
    await c.submit(ReportReason.harassment, '  Récit des faits.\uFEFF');
    expect(jsonDecode(bodies.single), {
      'reported_user_id': candidateOne,
      'reason': 'harassment',
      'description': 'Récit des faits.',
    });
    conflict = true;
    await c.submit(ReportReason.spam, 'texte remplacé');
    expect(bodies[1], bodies[0]);
    expect(c.submitted, isTrue);
    expect(c.alreadyPending, isTrue);
    final other = ReportController(PrivacyRepository(session), candidateTwo);
    addTearDown(other.dispose);
    delay = true;
    final send = other.submit(ReportReason.other, 'privé');
    await Future<void>.delayed(Duration.zero);
    await session.logout();
    expect(other.pending, isNull);
    late.complete(apiError(409, 'report_already_pending'));
    await send;
    expect(other.submitted, isFalse);
    expect(other.failure, isNull);
  });
  test('onboarding allows rights and opaque session pagination, uncertain mutations resolve from authoritative lists', () async {
    var created = false, revoked = false, requestCalls = 0;
    final queries = <String?>[];
    final session = testSession((r) async {
      if (r.url.path == '/api/auth/sessions') {
        queries.add(r.url.queryParameters['cursor']);
        expect(r.url.queryParameters['limit'], '20');
        expect(r.url.queryParameters.containsKey('offset'), isFalse);
        return jsonResponse({
          'sessions': r.url.queryParameters['cursor'] == null
              ? [mobileSessionJson()]
              : [
                  if (!revoked)
                    mobileSessionJson(id: otherSessionId, current: false),
                ],
          'next_cursor': r.url.queryParameters['cursor'] == null
              ? 'opaque+/=&?'
              : null,
        });
      }
      if (r.method == 'DELETE') {
        revoked = true;
        throw const SocketException('synthetic');
      }
      if (r.url.path == '/api/users/me/data-subject-requests') {
        expect(r.url.query, isEmpty);
        if (r.method == 'POST') {
          requestCalls++;
          created = true;
          return apiError(409, 'data_request_already_open');
        }
        return jsonResponse({
          'requests': [if (created) rightsJson()],
        });
      }
      return defaultPrivacyResponse(r, complete: false);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    expect(session.phase, SessionPhase.needsConsents);
    final c = PrivacyController(session, exportStore: PreviewExportStore());
    addTearDown(c.dispose);
    await c.enter(PrivacySection.sessions);
    await c.load(more: true);
    expect(queries, [null, 'opaque+/=&?']);
    await c.revoke(c.sessions.last);
    expect(c.pendingRevoke, isNull);
    expect(c.sessions.any((s) => s.id == otherSessionId), isFalse);
    expect(session.hasSession, isTrue);
    await c.enter(PrivacySection.rights);
    await c.request(DataRight.access);
    expect(c.rights.single.status, RightStatus.pending);
    expect(c.pendingRight, isNull);
    await c.request(DataRight.access);
    expect(requestCalls, 1);
  });
  test('unblocking has no photo fetch or match restoration; logout purges all privacy lists', () async {
    final calls = <String>[];
    var blocked = true;
    final session = testSession((r) async {
      calls.add(r.url.path);
      if (r.url.path == '/api/users/me/blocks') {
        return jsonResponse({
          'blocks': [
            if (blocked)
              {
                'user_id': candidateOne,
                'firstname': null,
                'photo': 'https://private.invalid/never-fetch',
                'blocked_at': '2026-10-16T00:00:00Z',
              },
          ],
        });
      }
      if (r.method == 'DELETE') {
        blocked = false;
        return http.Response('', 204);
      }
      return defaultPrivacyResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final c = PrivacyController(session, exportStore: PreviewExportStore());
    addTearDown(c.dispose);
    await c.enter(PrivacySection.blocks);
    await c.unblock(candidateOne);
    expect(c.blocks, isEmpty);
    expect(c.notice, 'unblocked');
    expect(
      calls.any((s) => s.contains('matches') || s.contains('never-fetch')),
      isFalse,
    );
    await c.enter(PrivacySection.rights);
    await session.logout();
    expect(c.rights, isEmpty);
    expect(c.pendingUnblock, isNull);
  });
  test('manual request validation blocks empty details and allows correction after a definitive rejection', () async {
    final writes = <Object?>[];
    var rejected = true;
    final session = testSession((r) async {
      if (r.url.path.endsWith('/data-subject-requests')) {
        if (r.method == 'POST') {
          final body = jsonDecode(r.body) as Map<String, dynamic>;
          writes.add(body);
          if (rejected) return apiError(400, 'invalid_data_request');
          return jsonResponse({
            ...rightsJson(type: 'rectification'),
            'details': body['details'],
          }, 201);
        }
        return jsonResponse({'requests': <Object?>[]});
      }
      return defaultPrivacyResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final c = PrivacyController(session, exportStore: PreviewExportStore());
    addTearDown(c.dispose);
    await c.enter(PrivacySection.rights);
    for (final type in [
      DataRight.rectification,
      DataRight.restriction,
      DataRight.objection,
    ]) {
      for (final details in [null, ' \n\t', 'a' * 1001, 'bad\u0000value']) {
        await c.request(type, details: details);
        expect(c.failure!.code, 'invalid_data_request');
        expect(c.pendingRequest, isNull);
      }
    }
    expect(writes, isEmpty);
    await c.request(DataRight.rectification, details: 'My original request');
    expect(c.pendingRequest, isNull);
    expect(c.draftDetails, 'My original request');
    rejected = false;
    c.editRightDraft(details: 'My corrected request');
    await c.request(c.draftRight, details: c.draftDetails);
    expect(writes, [
      {'type': 'rectification', 'details': 'My original request'},
      {'type': 'rectification', 'details': 'My corrected request'},
    ]);
    c.editRightDraft(details: 'Private draft');
    await session.logout();
    expect(c.draftDetails, isEmpty);
    expect(c.pendingRequest, isNull);
  });
  test('export streams authenticated once after definitive 401 refresh, rejects truncation and cleans only own files', () async {
    final dir = await Directory.systemTemp.createTemp('histae-export-test-');
    final store = PrivateExportStore(temporaryDirectory: () async => dir);
    final calls = <http.Request>[];
    var gets = 0;
    final session = testSession((r) async {
      calls.add(r);
      if (r.url.path.endsWith('/data-export')) {
        gets++;
        expect(r.followRedirects, isFalse);
        expect(r.url.query, isEmpty);
        expect(r.headers['Accept'], 'application/json');
        expect(r.headers['Accept-Encoding'], 'identity');
        if (gets == 1) return apiError(401, 'invalid_or_expired_access_token');
        expect(
          r.headers['Authorization'],
          'Bearer ${rotatedTokens.accessToken}',
        );
        return http.Response(
          '{"user":"synthetic"}',
          200,
          headers: {
            'content-type': 'application/json; charset=utf-8',
            'content-length': '21',
          },
        );
      }
      return defaultPrivacyResponse(r);
    });
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final stream = await session.openDataExport(RequestCancellation());
    // The response intentionally declares one extra byte: no partial export may survive.
    await expectLater(
      store.save(stream, RequestCancellation()),
      throwsA(isA<ApiFailure>()),
    );
    expect(gets, 2);
    expect(calls.where((r) => r.url.path.endsWith('/refresh')).length, 1);
    final path = await store.save(
      ApiDownload(
        Stream.fromIterable([utf8.encode('{"ok":'), utf8.encode('true}')]),
        () {},
        11,
      ),
      RequestCancellation(),
    );
    expect(await File(path).readAsString(), '{"ok":true}');
    final unrelated = File(
      '${File(path).parent.path}${Platform.pathSeparator}keep.json',
    );
    await unrelated.writeAsString('unrelated');
    final share = await Directory(
      '${dir.path}${Platform.pathSeparator}share_plus',
    ).create();
    final copy = File(
      '${share.path}${Platform.pathSeparator}${File(path).uri.pathSegments.last}',
    );
    await copy.writeAsString('{}');
    await store.clean();
    expect(await File(path).exists(), isFalse);
    expect(await copy.exists(), isFalse);
    expect(await unrelated.exists(), isTrue);
    await unrelated.delete();
    await File(path).parent.delete();
    await share.delete();
    await dir.delete();
  });
  test('stream cancellation removes partial export; share handoff survives suspension then is cleaned on return', () async {
    final dir = await Directory.systemTemp.createTemp('histae-export-cancel-');
    final store = PrivateExportStore(temporaryDirectory: () async => dir);
    final scope = RequestCancellation();
    final listening = Completer<void>();
    final chunks = StreamController<List<int>>(onListen: listening.complete);
    final saving = store.save(ApiDownload(chunks.stream, () {}, 4), scope);
    await listening.future;
    chunks.add([123]);
    scope.cancel();
    final failure = expectLater(saving, throwsA(isA<ApiFailure>()));
    chunks.add([125]);
    await chunks.close();
    await failure;
    final own = Directory(
      '${dir.path}${Platform.pathSeparator}histae_private_exports',
    );
    expect(await own.list().toList(), isEmpty);
    final session = testSession((r) async => defaultPrivacyResponse(r));
    await session.establish(testTokens);
    final fake = PreviewExportStore();
    final c = PrivacyController(session, exportStore: fake);
    c.exportPath = 'synthetic-path';
    final chooser = Completer<void>();
    final sharing = c.shareExport((p) => chooser.future);
    c.suspend();
    expect(fake.cleanCount, 0);
    chooser.complete();
    await sharing;
    expect(fake.cleanCount, 0);
    await c.resume();
    expect(fake.cleanCount, 1);
    expect(c.exportPath, isNull);
    c.dispose();
    session.dispose();
    await own.delete();
    await dir.delete();
  });
}
