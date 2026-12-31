import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/async/serial_executor.dart';
import '../../../core/l10n/api_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/retry_after.dart';
import '../../auth/domain/authenticated_session.dart';
import '../data/device_repository.dart';
import '../data/notification_models.dart';
import '../data/notification_preferences_repository.dart';
import '../data/push_gateway.dart';
import '../data/push_vault.dart';
import 'notification_opens.dart';

class PushController extends ChangeNotifier {
  PushController(
    this.repository,
    this.gateway,
    this.vault, {
    Future<String?> Function()? appVersion,
    this.autoEnable = false,
    this._language,
    Listenable? languageChanges,
  }) : _languageChanges = languageChanges,
       _appVersion =
           appVersion ??
           (() async {
             final p = await PackageInfo.fromPlatform();
             return '${p.version}+${p.buildNumber}';
           }) {
    session.addListener(_sessionChanged);
    _lastLanguage = _language?.call();
    languageChanges?.addListener(_languageChanged);
  }
  final ApiLanguage Function()? _language;
  final Listenable? _languageChanges;
  ApiLanguage? _lastLanguage;
  bool _languageDirty = false;

  void _languageChanged() {
    final next = _language?.call();
    if (_disposed || next == _lastLanguage) return;
    _lastLanguage = next;
    _languageDirty = true;
    if (!active ||
        !enabled ||
        !configured ||
        busy ||
        pending != null ||
        retrySeconds > 0) {
      return;
    }
    final epoch = _epoch;
    unawaited(
      _enqueue(() async {
        if (_alive(epoch) && enabled && pending == null && _languageDirty) {
          await _newRegistration(epoch);
        }
      }),
    );
  }

  final DeviceRepository repository;
  final PushGateway gateway;
  final PushVault vault;
  late final preferences = NotificationPreferencesRepository(session);
  final Future<String?> Function() _appVersion;
  final bool autoEnable;

  SessionApi get session => repository.session;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _opens = NotificationOpens();
  final _obsolete = <String>{};
  RequestCancellation _scope = RequestCancellation();
  final _queue = SerialExecutor();
  // A tap must not wait behind provider registration or a permission prompt.
  final _vaultWrites = SerialExecutor();
  Future<void> _writeRecord(PushRecord? value) =>
      _vaultWrites.run(() => vault.write(value));
  Future<void>? _start;
  Future<void>? _gatewayPreparation;
  PushRecord? _saved;
  String? _key, _restoredKey, _latestRegistration;
  int? _restoringEpoch;
  int _epoch = 0;
  bool _disposed = false, _started = false, _foreground = true;
  bool _defaultPermissionPending = false;
  bool _enabled = false;
  bool get enabled => _enabled;
  bool _busy = false;
  bool get busy => _busy;
  bool _coversMainFlow = false;
  bool get coversMainFlow => _coversMainFlow;
  PushPermission _permission = PushPermission.unavailable;
  PushPermission get permission => _permission;
  String? _deviceId;
  String? get deviceId => _deviceId;
  String? _notice;
  String? get notice => _notice;
  DeviceRegistration? _pending;
  DeviceRegistration? get pending => _pending;
  ApiFailure? _failure;
  ApiFailure? get failure => _failure;
  PushIntent? get pendingOpen => _opens.pending;
  late final RetryTicker _timer = RetryTicker(
    remaining: () => retrySeconds,
    onTick: () {
      if (!_disposed) notifyListeners();
    },
  );

  bool get configured => gateway.configured;

  bool get stopping =>
      _saved?.optedIn == false && (deviceId != null || failure != null);

  bool get accessible =>
      !_disposed &&
      session.phase == SessionPhase.ready &&
      session.identity != null;

  bool get active => accessible && _foreground;

  int get retrySeconds => retrySecondsUntil(failure?.retryAt);

  String get _origin => session.apiOrigin.toString();

  bool _alive(int epoch) => active && epoch == _epoch;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _error(Object error) {
    _failure = error is ApiFailure
        ? error
        : const ApiFailure(
            ApiFailureKind.unavailable,
            code: 'push_unavailable',
          );
    _timer.cancel();
    if (retrySeconds > 0) {
      _timer.restart();
    }
    if (failure?.kind == ApiFailureKind.consentRequired) {
      unawaited(session.synchronize());
    }
  }

  Future<void> _enqueue(Future<void> Function() action) => _queue
      .run(() async {
        if (!_disposed) await action();
      })
      .catchError((Object error) {
        if (!_disposed) {
          _error(error);
          _notify();
        }
      });

  Future<void> start() => _start ??= _initialize();

  Future<void> _initialize() async {
    try {
      _saved = await vault.read();
    } catch (e) {
      _error(e);
    }
    try {
      await _prepareGateway();
    } catch (e) {
      _error(e);
    }
    if (_disposed) return;
    _started = true;
    _sessionChanged();
    _notify();
  }

  Future<void> _prepareGateway() {
    if (!configured || _subscriptions.isNotEmpty) return Future<void>.value();
    if (_gatewayPreparation case final pending?) return pending;
    final task = _connectGateway();
    _gatewayPreparation = task;
    return task.whenComplete(() {
      if (identical(_gatewayPreparation, task)) _gatewayPreparation = null;
    });
  }

  Future<void> _connectGateway() async {
    await gateway.initialize().timeout(const Duration(seconds: 20));
    if (_disposed) return;
    _subscriptions.add(
      gateway.registrations.listen(
        _registrationChanged,
        onError: (Object _) {
          if (enabled) {
            _error(
              const ApiFailure(
                ApiFailureKind.unavailable,
                code: 'push_unavailable',
              ),
            );
            _notify();
          }
        },
      ),
    );
    // Foreground delivery stays silent; SSE updates the visible content.
    _subscriptions.add(gateway.opened.listen(_open, onError: (Object _) {}));
    final first = await gateway.initial();
    if (first != null) _open(first);
  }

  void _sessionChanged() {
    if (!_started || _disposed) return;
    final newKey = session.resourceKey;
    // Bootstrap and refresh have not yet established an account owner. Keep
    // the sealed preference until identity is verified or restoration fails.
    if (_key == null &&
        !accessible &&
        [
          SessionPhase.restoring,
          SessionPhase.synchronizing,
        ].contains(session.phase)) {
      return;
    }
    if (!accessible || (_key != null && _key != newKey)) {
      preferences.clear();
      final sameOwner =
          session.hasSession &&
          _saved != null &&
          _saved!.origin == _origin &&
          _saved!.owner == session.identity?.userId;
      final temporary =
          session.hasSession &&
          session.phase == SessionPhase.unavailable &&
          (_key == newKey || _key == null);
      _epoch++;
      _defaultPermissionPending = false;
      _scope.cancel();
      _scope = RequestCancellation();
      _busy = false;
      _coversMainFlow = false;
      if (temporary) _restoredKey = null;
      if (!temporary) {
        _failure = null;
        _notice = null;
        _permission = PushPermission.unavailable;
        _timer.cancel();
        _enabled = false;
        _deviceId = null;
        _pending = null;
        _opens.discard();
        _latestRegistration = null;
        _opens.clear();
        _obsolete.clear();
        _restoredKey = null;
        // A consent revision invalidates reads, not this owner's preference.
        if (!sameOwner) {
          _saved = null;
          unawaited(
            _enqueue(() async {
              try {
                await _writeRecord(null);
              } finally {
                if (configured) await gateway.disable();
              }
            }),
          );
        }
      }
      _key = null;
      _notify();
      if (!accessible) return;
    }
    _key = newKey;
    if (_restoredKey == newKey) {
      if (pendingOpen != null &&
          session.retrySeconds == 0 &&
          !session.isSynchronizing) {
        _notify();
      }
      return;
    }
    if (!active || _restoringEpoch == _epoch || retrySeconds > 0) return;
    final epoch = _epoch;
    _restoringEpoch = epoch;
    unawaited(_enqueue(() => _restoreOnce(epoch)));
  }

  Future<void> _restoreOnce(int epoch) async {
    try {
      if (!_alive(epoch) || _restoredKey == _key) return;
      await _restore(epoch);
      if (_alive(epoch)) _restoredKey = _key;
    } finally {
      if (_restoringEpoch == epoch) _restoringEpoch = null;
      if (_alive(epoch)) _notify();
    }
  }

  Future<void> _restore(int epoch) async {
    final saved = await vault.read();
    if (!_alive(epoch)) return;
    _saved = saved;
    if (saved == null) {
      _opens.discard();
      await _enableDefault(epoch);
      return;
    }
    if (saved.origin != _origin || saved.owner != session.identity!.userId) {
      await _writeRecord(null);
      if (configured) await gateway.disable();
      _saved = null;
      _opens.discard();
      await _enableDefault(epoch);
      return;
    }
    if (!configured || !saved.optedIn) {
      _deviceId = saved.deviceId;
      await _disable(epoch);
      return;
    }
    if (saved.deviceId == null) {
      if (autoEnable) {
        await _enable(epoch);
        return;
      }
      await gateway.disable();
      await _writeRecord(null);
      _saved = null;
      _opens.discard();
      return;
    }
    _opens.restore(saved.opened);
    final devices = await repository.list(_scope);
    if (!_alive(epoch)) return;
    if (!devices.any((d) => d.id == saved.deviceId)) {
      final choice = autoEnable
          ? PushRecord(_origin, session.identity!.userId, optedIn: false)
          : null;
      await _writeRecord(choice);
      await gateway.disable();
      _saved = choice;
      _opens.discard();
      _notice = 'removed_elsewhere';
      _notify();
      return;
    }
    _deviceId = saved.deviceId;
    _enabled = true;
    _permission = await gateway.permission();
    if (!_alive(epoch)) return;
    if (![
      PushPermission.authorized,
      PushPermission.provisional,
    ].contains(permission)) {
      await _disable(epoch);
      return;
    }
    await _newRegistration(epoch);
  }

  Future<void> _persist(int epoch, {String? id, List<String>? opened}) =>
      _vaultWrites.run(() async {
        if (!_alive(epoch) || (opened != null && !enabled)) return;
        final record = PushRecord(
          _origin,
          session.identity!.userId,
          deviceId: id ?? deviceId,
          opened: opened ?? _opens.opened,
        );
        await vault.write(record);
        if (_alive(epoch)) _saved = record;
      });

  Future<void> enable() async {
    if (!active || !configured || busy || retrySeconds > 0) return;
    final epoch = _epoch;
    _busy = true;
    _notify();
    await _enqueue(() => _enable(epoch));
  }

  Future<void> _enableDefault(int epoch) async {
    if (!autoEnable || !configured || !_alive(epoch)) return;
    // Record the first attempt before presenting a system dialog. A refusal
    // or interrupted prompt must not become a new prompt at every startup.
    final choice = PushRecord(
      _origin,
      session.identity!.userId,
      optedIn: false,
    );
    await _writeRecord(choice);
    if (!_alive(epoch)) return;
    _saved = choice;
    _defaultPermissionPending = true;
    await _enable(epoch);
    if (_alive(epoch)) _defaultPermissionPending = false;
  }

  Future<void> _enable(int epoch, {bool request = true}) async {
    if (!_alive(epoch)) return;
    _busy = true;
    _failure = null;
    _notice = null;
    _notify();
    try {
      await _prepareGateway();
      if (!_alive(epoch)) return;
      _permission = await gateway.permission(request: request);
      if (!_alive(epoch)) return;
      if (![
        PushPermission.authorized,
        PushPermission.provisional,
      ].contains(permission)) {
        if (enabled || pending != null) await _disable(epoch);
        _notice = 'permission_denied';
        return;
      }
      await _persist(epoch);
      if (!_alive(epoch)) return;
      _enabled = true;
      if (pending != null) {
        await _send(epoch);
      } else {
        await _newRegistration(epoch);
      }
    } catch (e) {
      if (_alive(epoch)) _error(e);
    } finally {
      if (_alive(epoch)) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<void> _newRegistration(int epoch) async {
    if (!_alive(epoch) || !enabled || pending != null) return;
    final token = await gateway.registration();
    if (!_alive(epoch)) return;
    final version = await _appVersion();
    if (!_alive(epoch)) return;
    _pending = DeviceRegistration(
      token,
      gateway.platform,
      version,
      language: _language?.call(),
    );
    _languageDirty = false;
    await _send(epoch);
  }

  Future<void> _send(int epoch) async {
    final original = pending;
    if (original == null || !_alive(epoch)) return;
    var intent = original;
    final old = deviceId;
    PushDevice registered;
    try {
      registered = await repository.register(intent, _scope);
    } on ApiFailure catch (error) {
      if (error.code != 'device_token_conflict' || !_alive(epoch)) rethrow;
      final String replacement;
      try {
        replacement = await gateway.renewRegistration();
      } catch (_) {
        // Keep the actionable server error if Firebase cannot renew the ID.
        throw error;
      }
      if (replacement == original.token) rethrow;
      if (!identical(pending, original)) return;
      intent = DeviceRegistration(
        replacement,
        original.platform,
        original.version,
        language: _language?.call(),
      );
      _pending = intent;
      _latestRegistration = null;
      _languageDirty = false;
      if (!_alive(epoch)) return;
      registered = await repository.register(intent, _scope);
    }
    if (!_alive(epoch)) return;
    if (registered.platform != intent.platform ||
        registered.language != intent.language) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    await _persist(epoch, id: registered.id);
    if (!_alive(epoch)) return;
    _deviceId = registered.id;
    _pending = null;
    _failure = null;
    _notice = 'registered';
    if (old != null && old != registered.id) _obsolete.add(old);
    await _cleanObsolete(epoch);
    if (_latestRegistration == intent.token) _latestRegistration = null;
    final latest = _latestRegistration;
    if (latest != null && _alive(epoch)) {
      _latestRegistration = null;
      _pending = DeviceRegistration(
        latest,
        gateway.platform,
        intent.version,
        language: _language?.call(),
      );
      await _send(epoch);
    }
    if (_alive(epoch) &&
        enabled &&
        pending == null &&
        (intent.language != _language?.call() || _languageDirty)) {
      await _newRegistration(epoch);
    }
    _notify();
  }

  Future<void> _cleanObsolete(int epoch) async {
    for (final id in List.of(_obsolete)) {
      if (!_alive(epoch)) return;
      try {
        await repository.remove(id, _scope);
        _obsolete.remove(id);
      } on ApiFailure catch (e) {
        if (e.code == 'device_not_found') {
          _obsolete.remove(id);
        } else {
          rethrow;
        }
      }
    }
  }

  void _registrationChanged(String token) {
    if (!active || !enabled || !configured) return;
    _latestRegistration = token;
    if (busy || pending != null) return;
    final epoch = _epoch;
    unawaited(
      _enqueue(() async {
        if (!_alive(epoch) || !enabled || pending != null) return;
        final latest = _latestRegistration;
        _latestRegistration = null;
        if (latest == null) return;
        _busy = true;
        _notify();
        try {
          final version = await _appVersion();
          if (!_alive(epoch)) return;
          _pending = DeviceRegistration(
            latest,
            gateway.platform,
            version,
            language: _language?.call(),
          );
          await _send(epoch);
        } catch (e) {
          if (_alive(epoch)) _error(e);
        } finally {
          if (_alive(epoch)) {
            _busy = false;
            _notify();
          }
        }
      }),
    );
  }

  Future<void> disable() async {
    if (!active || busy || (stopping && retrySeconds > 0)) return;
    final epoch = _epoch;
    _busy = true;
    _notify();
    await _enqueue(() async {
      if (!_alive(epoch)) return;
      _busy = true;
      _notify();
      try {
        await _disable(epoch);
      } catch (e) {
        if (_alive(epoch)) _error(e);
      } finally {
        if (_alive(epoch)) {
          _busy = false;
          _notify();
        }
      }
    });
  }

  Future<void> _disable(int epoch) async {
    _defaultPermissionPending = false;
    final id = deviceId;
    _enabled = false;
    _pending = null;
    _latestRegistration = null;
    _opens.discard();
    final tombstone = PushRecord(
      _origin,
      session.identity!.userId,
      deviceId: id,
      optedIn: false,
    );
    await _writeRecord(tombstone);
    _saved = tombstone;
    await gateway.disable();
    if (!_alive(epoch)) return;
    if (id != null) {
      if (retrySeconds > 0) throw failure!;
      try {
        await repository.remove(id, _scope);
      } on ApiFailure catch (e) {
        if (e.code != 'device_not_found') rethrow;
      }
    }
    if (_alive(epoch)) {
      final choice = autoEnable
          ? PushRecord(_origin, session.identity!.userId, optedIn: false)
          : null;
      await _writeRecord(choice);
      if (!_alive(epoch)) return;
      _saved = choice;
      _deviceId = null;
      _failure = null;
      _notice = 'disabled';
      _notify();
    }
  }

  Future<void> removed(String id) async {
    if (deviceId != id) return;
    await disable();
  }

  void suspend() {
    _foreground = false;
    _epoch++;
    _scope.cancel();
    _scope = RequestCancellation();
    _busy = false;
    _notify();
  }

  Future<void> resume() async {
    _foreground = true;
    if (!accessible || !configured) return;
    final epoch = _epoch;
    await _enqueue(() async {
      // A system permission sheet may temporarily background the app. Resume
      // that first activation using its actual result, without asking again.
      if (_alive(epoch) && _defaultPermissionPending) {
        _defaultPermissionPending = false;
        _permission = await gateway.permission();
        if (_alive(epoch) &&
            [
              PushPermission.authorized,
              PushPermission.provisional,
            ].contains(permission)) {
          await _enable(epoch, request: false);
        }
        if (_alive(epoch)) _restoredKey = _key;
        return;
      }
      if (_alive(epoch) && _restoredKey != _key && retrySeconds == 0) {
        await _restoreOnce(epoch);
        return;
      }
      if (!_alive(epoch) || !enabled || pending != null) return;
      try {
        _permission = await gateway.permission();
        if (!_alive(epoch)) return;
        if (![
          PushPermission.authorized,
          PushPermission.provisional,
        ].contains(permission)) {
          await _disable(epoch);
          return;
        }
        await _cleanObsolete(epoch);
        if ((deviceId == null || _languageDirty) && pending == null) {
          await _newRegistration(epoch);
        }
      } catch (e) {
        if (_alive(epoch)) _error(e);
      } finally {
        _notify();
      }
    });
  }

  void _open(PushIntent intent) {
    if (configured &&
        _opens.receive(
          intent,
          session,
          _saved,
          accessible: accessible,
          enabled: enabled,
          restoring: _key == null,
        )) {
      _notify();
    }
  }

  Future<PushIntent?> authorizeOpen() async {
    if (!active ||
        !enabled ||
        busy ||
        session.retrySeconds > 0 ||
        pendingOpen == null) {
      return null;
    }
    final epoch = _epoch;
    try {
      return await _opens.consume(
        session,
        current: () => _alive(epoch) && enabled,
        persist: (opened) => _persist(epoch, opened: opened),
      );
    } catch (error) {
      if (_alive(epoch)) _error(error);
      return null;
    } finally {
      if (_alive(epoch)) _notify();
    }
  }

  void coverMainFlow(bool value) {
    _coversMainFlow = value;
    _notify();
  }

  @override
  void dispose() {
    preferences.clear();
    _disposed = true;
    _epoch++;
    _scope.cancel();
    _timer.cancel();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    session.removeListener(_sessionChanged);
    _languageChanges?.removeListener(_languageChanged);
    _pending = null;
    _opens.discard();
    super.dispose();
  }
}
