import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../diagnostics.dart';
import '../network/api_client.dart';
import '../network/api_failure.dart';
import '../network/json_fields.dart';

enum MatchUpdateKind { photoSharing, continuation }

class MobileSignal {
  const MobileSignal(
    this.type, {
    this.id,
    this.matchId,
    this.matchUpdate,
    this.ended = false,
    this.serverTime,
  });
  final String type;
  final String? id, matchId;
  final MatchUpdateKind? matchUpdate;
  final bool ended;
  final DateTime? serverTime;
}
// Bounded UTF-8 frame decoder: CR/LF/CRLF, chunk boundaries, comments and
// multiline data. Incomplete frames are discarded on disconnect, never replayed.

class MobileEventDecoder {
  final _line = StringBuffer();
  String _event = '', _id = '';
  final _data = <String>[];
  int _size = 0;
  bool _cr = false, _first = true;

  List<MobileSignal> add(String text) {
    final signals = <MobileSignal>[];
    for (final c in text.codeUnits) {
      if (_first) {
        _first = false;
        if (c == 0xfeff) continue;
      }
      if (c == 10 && _cr) {
        _cr = false;
        continue;
      }
      _cr = c == 13;
      if (c == 10 || c == 13) {
        final signal = _consumeLine();
        if (signal != null) signals.add(signal);
      } else {
        _line.writeCharCode(c);
        if (_line.length > 16384) {
          throw const ApiFailure(ApiFailureKind.invalidResponse);
        }
      }
    }
    return signals;
  }

  MatchUpdateKind? _matchUpdate(Map<String, dynamic> data) {
    if (data.containsKey('photos_revealed')) {
      return data['photos_revealed'] is bool
          ? MatchUpdateKind.photoSharing
          : null;
    }
    if (data['match_confirmed'] is bool) return MatchUpdateKind.continuation;
    return null;
  }

  MobileSignal? _consumeLine() {
    final line = _line.toString();
    _line.clear();
    if (line.isEmpty) {
      final event = _event, id = _id, data = _data.join('\n');
      _event = '';
      _id = '';
      _data.clear();
      _size = 0;
      if (data.isEmpty) return null;
      const accepted = {
        'connected',
        'heartbeat',
        'match.created',
        'match.updated',
        'matches.invalidated',
        'message.created',
        'message.read',
        'subscription.updated',
      };
      if (!accepted.contains(event)) return null;
      try {
        final j = jsonDecode(data);
        if (j is! Map<String, dynamic>) invalidResponse();
        if (event == 'connected' || event == 'heartbeat') {
          return MobileSignal(event, serverTime: wireTime(j['server_time']));
        }
        final matchId = j['match_id'] == null ? null : serverId(j, 'match_id');
        return MobileSignal(
          event,
          id: id.isEmpty ? null : id,
          matchId: matchId,
          matchUpdate: event == 'match.updated' ? _matchUpdate(j) : null,
          ended:
              event == 'match.updated' &&
              {'ended', 'expired'}.contains(j['status']),
        );
      } on FormatException {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
    }
    if (line.startsWith(':')) return null;
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'event':
        if (value.length > 100) invalidResponse();
        _event = value;
      case 'id':
        if (value.length > 128 || value.contains('\u0000')) invalidResponse();
        _id = value;
      case 'data':
        _size += value.length + 1;
        if (_size > 65536) invalidResponse();
        _data.add(value);
    }
    return null;
  }
}

abstract interface class EventSource {
  String get resourceKey;
  bool get eventsEnabled;
  Future<ApiEventStream> openEvents(RequestCancellation cancellation);
  Future<void> synchronize();
}

abstract interface class RealtimeSubscription {
  void Function(MobileSignal)? onSignal;
  void Function(bool, ApiFailure?)? onState;
  void start();
  void stop();
  void dispose();
}

class RealtimeClient implements RealtimeSubscription {
  RealtimeClient(
    this.session, {
    Future<ApiEventStream> Function(RequestCancellation)? open,
    DateTime Function()? now,
  }) : _open = open ?? session.openEvents,
       _now = now ?? DateTime.now;
  final DateTime Function() _now;
  DateTime? _retryAt;
  String? _owner;
  final EventSource session;
  final Future<ApiEventStream> Function(RequestCancellation) _open;
  final _recent = <String>{};
  RequestCancellation _life = RequestCancellation();
  ApiEventStream? _connection;
  StreamIterator<String>? _chunks;
  Future<void>? _running;
  bool _wanted = false, _disposed = false;
  @override
  void Function(MobileSignal)? onSignal;
  @override
  void Function(bool, ApiFailure?)? onState;

  @override
  void start() {
    if (_disposed || !session.eventsEnabled) {
      return;
    }
    _wanted = true;
    if (_running != null) return;
    if (_owner != session.resourceKey) {
      _owner = session.resourceKey;
      _retryAt = null;
      _recent.clear();
    }
    _life = RequestCancellation();
    final task = _run(_life);
    _running = task;
    unawaited(
      task.whenComplete(() {
        _running = null;
        if (_wanted && !_disposed) start();
      }),
    );
  }

  Future<void> _run(RequestCancellation life) async {
    var failures = 0;
    final owner = session.resourceKey;
    bool current() =>
        _wanted &&
        !life.isCancelled &&
        !_disposed &&
        session.eventsEnabled &&
        owner == session.resourceKey;
    // A view can unsubscribe and return during a server-imposed cooldown.
    final remaining = _retryAt?.difference(_now());
    if (remaining != null && remaining > Duration.zero) {
      await _wait(life, remaining);
    }
    while (current()) {
      ApiFailure? failure;
      final elapsed = Stopwatch()..start();
      try {
        final stream = await _open(life);
        _connection = stream;
        if (!current()) break;
        final decoder = MobileEventDecoder();
        final chunks = StreamIterator(stream.bytes.transform(utf8.decoder));
        _chunks = chunks;
        while (await chunks.moveNext()) {
          final chunk = chunks.current;
          if (!current()) break;
          for (final signal in decoder.add(chunk)) {
            if (!current()) break;
            // Revocations must still invalidate a read started after a duplicate.
            if (signal.id case final id?
                when const {
                  'match.created',
                  'message.created',
                  'message.read',
                }.contains(signal.type)) {
              if (!_recent.add(id)) continue;
              if (_recent.length > 128) _recent.remove(_recent.first);
            }
            if (signal.type == 'connected') onState?.call(true, null);
            if (!current()) break;
            onSignal?.call(signal);
          }
        }
      } on FormatException {
        failure = const ApiFailure(ApiFailureKind.invalidResponse);
      } on ApiFailure catch (e) {
        failure = e;
      } catch (_) {
        failure = const ApiFailure(ApiFailureKind.network);
      } finally {
        final chunks = _chunks;
        _chunks = null;
        if (chunks != null) unawaited(chunks.cancel());
        _connection?.close();
        _connection = null;
      }
      if (!current()) break;
      diagnose(DiagnosticArea.stream, failure?.kind);
      _retryAt = failure?.retryAt;
      onState?.call(false, failure);
      if (!current()) break;
      if (failure?.kind == ApiFailureKind.consentRequired) {
        _wanted = false;
        unawaited(session.synchronize());
        break;
      }
      failures = elapsed.elapsed.inSeconds >= 25
          ? 0
          : (failures + 1).clamp(0, 5);
      final backoff = Duration(
        milliseconds: 1000 * (1 << failures) + Random().nextInt(500),
      );
      final retry = _retryAt?.difference(_now()) ?? Duration.zero;
      await _wait(life, retry > backoff ? retry : backoff);
    }
    if (!life.isCancelled && owner != session.resourceKey) _wanted = false;
  }

  Future<void> _wait(RequestCancellation life, Duration duration) async {
    final delay = RequestCancellation.linked(life);
    final timer = Timer(duration, delay.cancel);
    try {
      await delay.whenCancelled;
    } finally {
      timer.cancel();
    }
  }

  @override
  void stop() {
    _wanted = false;
    _life.cancel();
    unawaited(_chunks?.cancel());
    _connection?.close();
    _recent.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    onSignal = null;
    onState = null;
  }
}
