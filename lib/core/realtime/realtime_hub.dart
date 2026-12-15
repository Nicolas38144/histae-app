import '../diagnostics.dart';
import '../network/api_failure.dart';
import 'realtime_client.dart';

/// The last subscription owns shutdown, including a pending reconnect.
final class RealtimeHub {
  RealtimeHub(this.session, {RealtimeSubscription? source})
    : _source = source ?? RealtimeClient(session) {
    _source.onSignal = (signal) => _dispatch((c) => c.onSignal?.call(signal));
    _source.onState = (connected, failure) {
      _connected = connected;
      _failure = failure;
      _dispatch((c) => c.onState?.call(connected, failure));
    };
  }
  final EventSource session;
  final RealtimeSubscription _source;
  final _clients = <_RealtimeChannel>{};
  bool _disposed = false, _connected = false;
  ApiFailure? _failure;

  RealtimeSubscription channel() => _RealtimeChannel(this);

  void _dispatch(void Function(_RealtimeChannel) deliver) {
    for (final client in _clients.toList()) {
      if (_clients.contains(client)) _isolate(() => deliver(client));
    }
  }

  void _isolate(void Function() callback) {
    try {
      callback();
    } catch (_) {
      diagnose(DiagnosticArea.subscriber);
    }
  }

  void _start(_RealtimeChannel client) {
    if (_disposed || !session.eventsEnabled || !_clients.add(client)) return;
    final first = _clients.length == 1;
    _isolate(() => client.onState?.call(_connected, _failure));
    if (first && _clients.isNotEmpty) _source.start();
  }

  void _stop(_RealtimeChannel client) {
    if (_clients.remove(client) && _clients.isEmpty) reset();
  }

  void reset() {
    _clients.clear();
    _connected = false;
    _failure = null;
    _source.stop();
  }

  void dispose() {
    _disposed = true;
    _clients.clear();
    _source.dispose();
  }
}

final class _RealtimeChannel implements RealtimeSubscription {
  _RealtimeChannel(this.hub);
  final RealtimeHub hub;
  bool _disposed = false;
  @override
  void Function(MobileSignal)? onSignal;
  @override
  void Function(bool, ApiFailure?)? onState;

  @override
  void start() {
    if (!_disposed) hub._start(this);
  }

  @override
  void stop() => hub._stop(this);

  @override
  void dispose() {
    _disposed = true;
    stop();
    onSignal = null;
    onState = null;
  }
}
