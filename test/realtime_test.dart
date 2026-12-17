import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/api_client.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/realtime/realtime_client.dart';
import 'package:histae_app/core/realtime/realtime_hub.dart';
import 'package:histae_app/features/auth/application/session_controller.dart';
import 'package:histae_app/features/auth/data/auth_repository.dart';
import 'package:histae_app/features/auth/domain/authenticated_session.dart'
    show ReplayPolicy;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/auth_fixture.dart';
import 'support/matches_fixture.dart';

class StreamingTestClient extends http.BaseClient {
  StreamingTestClient(this.json, this.events);
  final MockClient json;
  final Future<http.StreamedResponse> Function(http.BaseRequest) events;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) =>
      r.url.path.endsWith('/events') ? events(r) : json.send(r);
  @override
  void close() => json.close();
}

class _Source extends QuietRealtime {
  _Source(super.session);
  int starts = 0, stops = 0;
  @override
  void start() {
    starts++;
  }

  @override
  void stop() {
    stops++;
  }
}

void main() {
  for (final failure in {
    429: 'event_stream_limit_reached',
    503: 'event_relay_unavailable',
  }.entries) {
    test(
      'stream returns HTTP ${failure.key} with a deadline without expiring the session',
      () async {
        final time = DateTime.utc(2030);
        final session = testSession((r) async {
          if (r.url.path.endsWith('/events')) {
            return apiError(failure.key, failure.value, retryAfter: '10');
          }
          return defaultAuthResponse(r, complete: true);
        }, now: () => time);
        addTearDown(session.dispose);
        await session.establish(testTokens);
        await expectLater(
          session.openEvents(RequestCancellation()),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.code, 'code', failure.value)
                .having(
                  (e) => e.retryAt,
                  'retry',
                  time.add(const Duration(seconds: 10)),
                ),
          ),
        );
        expect(session.hasSession, isTrue);
      },
    );
    testWidgets('SSE ${failure.key} keeps Retry-After across stop/start', (
      tester,
    ) async {
      var attempts = 0;
      DateTime now() => tester.binding.clock.now();
      final session = testSession(
        (r) async => defaultAuthResponse(r, complete: true),
        now: now,
      );
      await session.establish(testTokens);
      final client = RealtimeClient(
        session,
        now: now,
        open: (_) async {
          attempts++;
          throw ApiFailure(
            ApiFailure.classify(failure.key, failure.value),
            statusCode: failure.key,
            code: failure.value,
            retryAt: now().add(const Duration(seconds: 10)),
          );
        },
      );
      try {
        client.start();
        await tester.pump();
        expect(attempts, 1);
        expect(session.hasSession, isTrue);
        await tester.pump(const Duration(seconds: 3));
        client.stop();
        client.start();
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));
        expect(attempts, 1);
        await tester.pump(const Duration(seconds: 1));
        expect(attempts, 2);
        await session.logout();
        await session.establish(rotatedTokens);
        await tester.pump(const Duration(seconds: 12));
        expect(attempts, 2);
      } finally {
        client.dispose();
        session.dispose();
      }
    });
  }
  test('a repeated event ID cannot suppress a revocation or a global invalidation', () async {
    final session = testSession(
      (r) async => defaultAuthResponse(r, complete: true),
    );
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final bytes = StreamController<List<int>>();
    final client = RealtimeClient(
      session,
      open: (_) async => ApiEventStream(bytes.stream, () {}),
    );
    addTearDown(client.dispose);
    final signals = <MobileSignal>[];
    client.onSignal = signals.add;
    client.start();
    for (final data in [
      '"photos_revealed":true',
      '"photos_revealed":false',
      '"status":"ended"',
    ]) {
      bytes.add(
        utf8.encode(
          'id: $outgoingId\nevent: match.updated\ndata: {"match_id":"$testMatch",$data}\n\n',
        ),
      );
    }
    for (var i = 0; i < 2; i++) {
      bytes.add(
        utf8.encode(
          'id: $outgoingId\nevent: matches.invalidated\ndata: {}\n\n',
        ),
      );
    }
    await bytes.close();
    expect(signals, hasLength(5));
    expect(signals[2].ended, isTrue);
    expect(signals.last.type, 'matches.invalidated');
  });

  test(
    'subscriber exceptions are isolated and only the last departure stops SSE',
    () async {
      final session = testSession(
        (r) async => defaultAuthResponse(r, complete: true),
      );
      addTearDown(session.dispose);
      await session.establish(testTokens);
      final source = _Source(session);
      final hub = RealtimeHub(session, source: source);
      addTearDown(hub.dispose);
      final a = hub.channel(), b = hub.channel();
      var delivered = 0;
      a.onSignal = (_) => throw StateError('synthetic');
      b.onSignal = (_) {
        delivered++;
      };
      a.start();
      b.start();
      source.emit(const MobileSignal('connected'));
      expect(delivered, 1);
      expect(source.starts, 1);
      a.dispose();
      expect(source.stops, 0);
      b.stop();
      b.dispose();
      expect(source.stops, 1);
    },
  );

  test('SSE Bearer 401 shares one refresh with JSON, stream cancellation aborts HTTP and revoked session fails closed', () async {
    var rotations = 0, oldCalls = 0, aborted = false;
    final oldRequestsArrived = Completer<void>();
    final stream = StreamController<List<int>>();
    http.Response expired() {
      if (++oldCalls == 2) oldRequestsArrived.complete();
      return apiError(401, 'invalid_or_expired_access_token');
    }

    final client = StreamingTestClient(
      MockClient((r) async {
        if (r.url.path.endsWith('/refresh')) {
          rotations++;
          await oldRequestsArrived.future;
          return jsonResponse(tokenJson(rotatedTokens));
        }
        if (r.url.path == '/api/protected') {
          if (r.headers['Authorization'] ==
              'Bearer ${testTokens.accessToken}') {
            return expired();
          }
          return jsonResponse({'ok': true});
        }
        return defaultAuthResponse(r, complete: true);
      }),
      (r) async {
        expect(r.headers['Accept'], 'text/event-stream');
        expect(r.followRedirects, isFalse);
        expect(r.url.query, isEmpty);
        if (r.headers['Authorization'] == 'Bearer ${testTokens.accessToken}') {
          final response = expired();
          return http.StreamedResponse(
            Stream.value(response.bodyBytes),
            response.statusCode,
            headers: response.headers,
          );
        }
        expect(
          r.headers['Authorization'],
          'Bearer ${rotatedTokens.accessToken}',
        );
        unawaited(
          (r as http.Abortable).abortTrigger!.then((_) {
            aborted = true;
            if (!stream.isClosed) unawaited(stream.close());
          }),
        );
        return http.StreamedResponse(
          stream.stream,
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      },
    );
    final session = SessionController(
      AuthRepository(
        ApiClient(origin: Uri.parse('https://api.example'), client: client),
      ),
      MemorySessionVault(),
    );
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final life = RequestCancellation();
    final values = await Future.wait([
      session.openEvents(life),
      session.request(
        'GET',
        '/api/protected',
        expectedStatus: 200,
        replay: ReplayPolicy.read,
      ),
    ]);
    expect(rotations, 1);
    expect(oldCalls, 2);
    final connection = values.first as ApiEventStream;
    final received = connection.bytes.toList();
    stream.add(utf8.encode(': alive\n'));
    life.cancel();
    await received;
    expect(aborted, isTrue);
    // A second transport returns the definitive revoked-session code.
    final revoked = testSession(
      (r) async => r.url.path.endsWith('/events')
          ? apiError(401, 'authentication_required')
          : defaultAuthResponse(r, complete: true),
    );
    addTearDown(revoked.dispose);
    await revoked.establish(testTokens);
    await expectLater(
      revoked.openEvents(RequestCancellation()),
      throwsA(isA<ApiFailure>()),
    );
    expect(revoked.hasSession, isFalse);
  });

  test('stopping in a callback discards the rest of the SSE chunk', () async {
    final session = testSession(
      (r) async => defaultAuthResponse(r, complete: true),
    );
    addTearDown(session.dispose);
    await session.establish(testTokens);
    final bytes = utf8.encode(
      'event: connected\ndata: {"server_time":"2026-10-16T12:00:00Z"}\n\nid: $outgoingId\nevent: match.created\ndata: {"match_id":"$testMatch"}\n\n',
    );
    final client = RealtimeClient(
      session,
      open: (_) async => ApiEventStream(Stream.value(bytes), () {}),
    );
    addTearDown(client.dispose);
    final received = <String>[];
    client.onSignal = (signal) {
      received.add(signal.type);
      client.stop();
    };
    client.start();
    await pumpEventQueue();
    expect(received, ['connected']);
  });

  test('rapid realtime start/stop keeps one useful connection, decodes fragmented UTF8, deduplicates IDs and stops reconnect timers', () async {
    final session = testSession(
      (r) async => defaultAuthResponse(r, complete: true),
    );
    addTearDown(session.dispose);
    await session.establish(testTokens);
    var active = 0, peak = 0, opened = 0;
    final streams = <StreamController<List<int>>>[];
    final signals = <MobileSignal>[];
    final client = RealtimeClient(
      session,
      open: (life) async {
        opened++;
        active++;
        if (active > peak) peak = active;
        final stream = StreamController<List<int>>();
        streams.add(stream);
        var closed = false;
        return ApiEventStream(stream.stream, () {
          if (closed) return;
          closed = true;
          active--;
          unawaited(stream.close());
        });
      },
    )..onSignal = signals.add;
    addTearDown(client.dispose);
    client.start();
    client.start();
    await Future<void>.delayed(Duration.zero);
    final payload = utf8.encode(
      ': café 🌿\nevent: connected\ndata: {"server_time":"2026-10-16T12:00:00Z"}\n\nid: $outgoingId\nevent: match.created\ndata: {"match_id":"$testMatch"}\n\n',
    );
    for (final byte in payload) {
      streams.first.add([byte]);
    }
    streams.first.add(
      utf8.encode(
        'id: $outgoingId\nevent: match.created\ndata: {"match_id":"$testMatch"}\n\n',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(signals.map((s) => s.type), ['connected', 'match.created']);
    client.stop();
    client.start();
    client.start();
    await Future<void>.delayed(Duration.zero);
    expect(peak, 1);
    expect(opened, 2);
    await streams.last.close();
    await Future<void>.delayed(Duration.zero);
    client.stop();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(active, 0);
    expect(opened, 2);
  });
}
