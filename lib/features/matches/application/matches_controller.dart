import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/diagnostics.dart';
import '../../../core/media/private_photo_cache.dart';
import '../../../core/models/client_message.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/read_snapshots.dart';
import '../../../core/network/retry_after.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../auth/domain/authenticated_session.dart';
import '../../continuation/application/continuation_controller.dart';
import '../../continuation/application/match_access.dart';
import '../../drafts/application/draft_controller.dart';
import '../../drafts/application/message_outbox.dart';
import '../../messaging/application/conversation_history.dart';
import '../../messaging/application/message_delivery.dart';
import '../../notifications/data/notification_preferences_repository.dart';
import '../data/match_models.dart';
import '../data/matches_repository.dart';
import 'match_deadline_scheduler.dart';
import 'match_delivery.dart';
import 'match_photos.dart';

class MatchesController extends ChangeNotifier implements MatchAccess {
  MatchesController(
    this.repository, {
    required this.realtime,
    DateTime Function()? now,
    this.onRemoved,
    required this.delivery,
    this.photoBudget,
  }) : _now = now ?? DateTime.now {
    _deliveryUpdates = delivery.updates.listen(_onDelivery);
    _key = session.resourceKey;
    _localeRevision = session.localizationRevision;
    session.addListener(_sessionChanged);
    realtime.onSignal = _signal;
    realtime.onState = (connected, failure) {
      if (!active || !_realtimeEnabled) return;
      if (!connected && (_realtimeConnected || failure != null)) {
        _streamInterrupted = true;
      }
      _realtimeConnected = connected;
      _notify();
    };
  }
  final MatchesRepository repository;
  late final notificationPreferences = NotificationPreferencesRepository(
    session,
  );
  final MessageDelivery delivery;
  late final StreamSubscription<DeliveryUpdate> _deliveryUpdates;
  DraftController get drafts => delivery.drafts;
  final PrivatePhotoBudget? photoBudget;
  late final _photos = MatchPhotos(
    session.photoUrls,
    photoBudget ?? PrivatePhotoBudget(),
  );
  PrivatePhotoCache get thumbnails => _photos.thumbnails;
  PrivatePhotoCache get profilePhotos => _photos.profiles;

  String get ownerId => repository.owner;
  ContinuationController? _continuation;

  ContinuationController get continuation =>
      _continuation ??= ContinuationController(this);
  int _readRevision = 0;
  @override
  int get readRevision => _readRevision;
  int _privacyEpoch = 0;
  @override
  int get privacyEpoch => _privacyEpoch;
  DateTime? _readAt;
  @override
  DateTime? get readAt => _readAt;
  @visibleForTesting
  set readAt(DateTime? value) => _readAt = value;

  @override
  bool isRemoved(String id) =>
      _removed.contains(id) ||
      _items.any((m) => m.id == id && !m.lifecycle.allowsHistoryAt(serverNow));

  @override
  bool photosBlocked(String id) => _awaitingAccess || _photos.blocked(id);

  @override
  void blockPhotos(String id) {
    _photos.withdraw(id);
    repository.invalidate(matchId: id);
    _discardPhotoUrls(id);
    _notify();
  }

  void _discardPhotoUrls([String? id]) {
    for (var i = 0; i < _items.length; i++) {
      if (id == null || _items[i].id == id) {
        _items[i] = _items[i].withoutSharedPhoto();
      }
    }
    _armDeadline();
  }

  void profilePhotoChanged() {
    if (!accessible) return;
    _photos.clear();
    repository.invalidate();
    _verified = false;
    _listVerified = false;
    _notify();
    if (active) unawaited(refresh());
  }

  @override
  void removeUnavailable(String id) {
    _purge(id, remove: true);
    _notify();
    _schedule();
  }

  final RealtimeSubscription realtime;
  bool _realtimeEnabled = true;
  bool _deferredStart = false;

  void _startRealtime() {
    if (!active || !_realtimeEnabled) return;
    _deferredStart = retrySeconds > 0;
    if (!_deferredStart) realtime.start();
  }

  void setRealtimeEnabled(bool enabled) {
    if (_realtimeEnabled == enabled) return;
    _realtimeEnabled = enabled;
    if (!enabled) {
      _deferredStart = false;
      if (active) _hideUntilRefresh();
      realtime.stop();
      _debounce?.cancel();
      _dirty = false;
      _realtimeConnected = false;
    } else if (active) {
      _startRealtime();
      unawaited(refresh());
    }
  }

  final DateTime Function() _now;
  final void Function(String)? onRemoved;

  @override
  SessionApi get session => repository.session;
  late String _key;
  late int _localeRevision;
  bool _disposed = false, _active = false, _verified = false, _dirty = false;
  bool _listVerified = false;
  int _epoch = 0, _chatEpoch = 0, _listRevision = 0;
  int _privateRevision = 0;
  @override
  int get privateRevision => _privateRevision;
  RequestCancellation _scope = RequestCancellation(),
      _chatScope = RequestCancellation();
  late RequestCancellation _listScope;
  Future<void>? _sync;
  Timer? _debounce;
  late final _deadlines = MatchDeadlineScheduler(
    now: () => serverNow,
    onElapsed: _deadlineReached,
  );
  late final RetryTicker _cooldown = RetryTicker(
    remaining: () => retrySeconds,
    onTick: () {
      if (_deferredStart && retrySeconds == 0) {
        _startRealtime();
        unawaited(refresh());
      }
      if (!_disposed) notifyListeners();
    },
  );
  Duration _clockOffset = Duration.zero;
  final _removed = <String>{}, _readAttempted = <String>{};
  MessageOutbox get _outbox => drafts.outbox;
  final _closures = <String, bool>{};
  final _items = <UserMatch>[];
  final _history = ConversationHistory();
  bool _fullHistory = false;

  // Keep the pagination boundary internally, but expose no stale rows while
  // a gap in the stream is being reconciled.
  bool _awaitingAccess = false, _foreground = true;
  bool get awaitingAccess => _awaitingAccess;
  List<UserMatch> get items =>
      _awaitingAccess ? const [] : List.unmodifiable(_items);

  List<ChatMessage> get messages => _verified ? _history.messages : const [];
  String? _listCursor;
  String? get listCursor => _awaitingAccess ? null : _listCursor;
  String? get messageCursor => _history.cursor;
  String? _selectedId;
  @override
  String? get selectedId => _selectedId;

  String? get pendingEnd => _closures[selectedId] == false ? selectedId : null;

  String? get pendingBlock => _closures[selectedId] == true ? selectedId : null;
  bool _listLoading = false;
  bool get listLoading => _listLoading;
  bool _historyLoading = false;
  bool get historyLoading => _historyLoading;
  bool get sending => _outbox.sending(selectedId);
  bool _reading = false;
  bool get reading => _reading;
  bool _backgroundRead = false;

  /// Server events update existing content without interrupting the editor.
  bool get showLoading => historyLoading || (listLoading && !_backgroundRead);
  bool _ending = false;
  @override
  bool get ending => _ending;
  bool _realtimeConnected = false, _streamInterrupted = false;
  bool get streamInterrupted => _streamInterrupted;
  ApiFailure? _failure;
  ApiFailure? get failure => _failure;
  ApiFailure? _chatFailure;
  ApiFailure? get chatFailure => _chatFailure;
  ApiFailure? _readFailure;
  ApiFailure? get readFailure => _readFailure;
  String? _notice;
  String? get notice => _notice;
  ClientMessage? _validation;
  ClientMessage? get validation => _validation;
  DateTime? _retryAt;

  bool get accessible =>
      !_disposed && session.hasSession && session.phase == SessionPhase.ready;

  @override
  bool get active => _active && accessible;

  @override
  bool get verified => _verified;

  bool get listVerified => _listVerified;

  @override
  DateTime get serverNow => _now().toUtc().add(_clockOffset);

  @override
  UserMatch? get selected {
    if (_awaitingAccess) return null;
    for (final item in _items) {
      if (item.id == selectedId) return item;
    }
    return null;
  }

  String draftFor(String id) => _outbox.draftFor(id);

  MessageIntent? get pendingMessage => _outbox.pendingFor(selectedId);

  List<MessageIntent> get pendingMessages =>
      _outbox.pendingMessages(selectedId);

  ApiFailure? get sendFailure => _outbox.failureFor(selectedId);

  bool get canSend =>
      active &&
      _verified &&
      selected?.lifecycle.allowsSendAt(serverNow) == true &&
      !ending &&
      pendingEnd != selectedId &&
      pendingBlock != selectedId &&
      retrySeconds == 0;

  bool get canRead =>
      active &&
      _verified &&
      selected?.lifecycle.allowsHistoryAt(serverNow) == true &&
      !ending;

  int get retrySeconds => retrySecondsUntil(_retryAt, now: _now());

  bool _alive(int epoch) => active && epoch == _epoch;

  bool _chatAlive(int epoch, int chatEpoch, String id) =>
      _alive(epoch) && chatEpoch == _chatEpoch && selectedId == id;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setDraft(String id, String text) {
    if (accessible && !delivery.revoked(id) && !_removed.contains(id)) {
      drafts.setMessage(id, text);
      _validation = null;
    }
  }

  void _sessionChanged() {
    if (_key == session.resourceKey && accessible) {
      if (_localeRevision != session.localizationRevision) {
        _localeRevision = session.localizationRevision;
        _dirty = true;
        _verified = false;
        _listVerified = false;
        _notify();
        _schedule();
      }
      return;
    }
    _key = session.resourceKey;
    _localeRevision = session.localizationRevision;
    _privacyEpoch++;
    notificationPreferences.clear();
    suspend();
    _items.clear();
    _photos.reset(newOwner: true);
    _history.clear();
    _removed.clear();
    _readAttempted.clear();
    _selectedId = null;
    _closures.clear();
    _deadlines.reset();
    _clockOffset = Duration.zero;
    _dirty = false;
    _listCursor = null;

    _failure = null;
    _chatFailure = null;
    _readFailure = null;
    _notice = null;
    _privateRevision++;
    _retryAt = null;
    _cooldown.cancel();
    _notify();
  }

  Future<void> activate({bool refresh = false}) async {
    if (!accessible || _active) return;
    _active = true;
    _scope = RequestCancellation();
    _listScope = RequestCancellation.linked(_scope);
    _chatScope = RequestCancellation();
    final epoch = _epoch;
    await drafts.ready;
    if (!_alive(epoch)) return;
    await _sync;
    if (!_alive(epoch)) return;
    await _read(refresh ? ReadPolicy.refresh : ReadPolicy.cached);
    if (_alive(epoch)) _startRealtime();
  }

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!active) return;
    if (foreground) {
      if (_realtimeEnabled) {
        _continuation?.invalidateQuota();
        unawaited(refresh());
      }
    } else {
      _hideUntilRefresh();
      _notify();
    }
  }

  void suspend({bool notify = true}) {
    _foreground = true;
    _active = false;
    _deferredStart = false;
    _epoch++;
    _chatEpoch++;
    _scope.cancel();
    _sync = null;
    _chatScope.cancel();
    realtime.stop();
    _deadlines.cancel();
    _debounce?.cancel();
    _verified = false;
    _listVerified = false;
    _realtimeConnected = false;
    _streamInterrupted = false;
    _listLoading = false;
    _historyLoading = false;
    _reading = false;
    _ending = false;
    if (notify) _notify();
  }

  void _error(ApiFailure error, {bool chat = false, bool send = false}) {
    diagnose(DiagnosticArea.synchronization, error.kind);
    if (!send) {
      if (chat) {
        _chatFailure = error;
      } else {
        _failure = error;
      }
    }
    if (error.retryAt != null &&
        (_retryAt == null || error.retryAt!.isAfter(_retryAt!))) {
      _retryAt = error.retryAt;
    }
    if (retrySeconds > 0) {
      _cooldown.cancel();
      _cooldown.restart();
    }
    if (error.kind == ApiFailureKind.consentRequired) {
      unawaited(session.synchronize());
    }
  }

  void _purge(String id, {bool remove = false, bool preserveIntent = false}) {
    _photos.invalidate(id);
    repository.invalidate(matchId: id);
    _continuation?.forgetMatch(id);
    if (preserveIntent) {
      delivery.quarantine(id);
    } else {
      delivery.revoke(id, permanent: remove);
    }
    _readAttempted.removeWhere((key) => key.startsWith('$id:'));
    if (!preserveIntent) _closures.remove(id);
    if (selectedId == id) {
      _chatEpoch++;
      _chatScope.cancel();
      _chatScope = RequestCancellation();
      _history.clear();

      _verified = false;
      _reading = false;
      _historyLoading = false;
    }
    if (remove) {
      _removed.add(id);
      _items.removeWhere((m) => m.id == id);
    }
    _privateRevision++;
    onRemoved?.call(id);
  }

  void _hideUntilRefresh({bool invalidateAll = false}) {
    repository.invalidate();
    _discardPhotoUrls();
    _debounce?.cancel();
    if (invalidateAll) {
      _epoch++;
      _scope.cancel();
      _scope = RequestCancellation();
      _photos.reset();
      _privacyEpoch++;
      _ending = false;
    } else {
      _listScope.cancel();
      _photos.clear();
    }
    _listScope = RequestCancellation.linked(_scope);
    _awaitingAccess = true;
    _verified = false;
    _listVerified = false;
    _fullHistory = true;
    _listRevision++;
    _chatEpoch++;
    _chatScope.cancel();
    _chatScope = RequestCancellation();
    _sync = null;
    _dirty = false;
    _listLoading = false;
    _historyLoading = false;
    _reading = false;
  }

  void _signal(MobileSignal signal) {
    if (!active || !_realtimeEnabled) return;
    if (signal.serverTime case final time?) {
      delivery.updateServerTime(time);
      _clockOffset = time.difference(_now().toUtc());
      _armDeadline();
    }
    if (signal.type == 'heartbeat') return;
    if (signal.type == 'subscription.updated') {
      _continuation?.invalidateQuota();
      return;
    }
    if (signal.type != 'message.created' && signal.type != 'message.read') {
      _fullHistory = true;
    }
    final id = signal.matchId;
    if (signal.type == 'connected') {
      _hideUntilRefresh();
      if (_streamInterrupted) _continuation?.invalidateQuota();
      _streamInterrupted = false;
      _notify();
      _schedule();
      return;
    }
    if (signal.type != 'matches.invalidated') {
      repository.invalidate(matchId: id);
    }
    if (signal.ended && id != null) {
      _purge(id, remove: true);
      _notice = 'ended';
      _notify();
    } else if (signal.type == 'matches.invalidated') {
      _hideUntilRefresh(invalidateAll: true);
      delivery.signal(signal);
      for (final id in {
        ..._outbox.matchIds,
        ..._closures.keys,
        ..._items.map((m) => m.id),
      }) {
        _purge(id, preserveIntent: true);
      }
      _items.clear();
      _history.clear();
      _notify();
    } else if (signal.type == 'match.updated' && id != null) {
      if (signal.matchUpdate != MatchUpdateKind.continuation) {
        _photos.changed(id);
        _discardPhotoUrls(id);
        if (selectedId == id) _verified = false;
        _notify();
      }
    } else if (signal.type != 'match.created' &&
        signal.type != 'message.read' &&
        signal.type != 'message.created') {
      _verified = false;
      _listVerified = false;
      _notify();
    }
    _schedule();
  }

  void _schedule() {
    if (!active || !_realtimeEnabled) return;
    if (_sync != null || listLoading || historyLoading) {
      _dirty = true;
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 180),
      () => unawaited(
        _read(
          ReadPolicy.refresh,
          background: true,
          historyPolicy: ReadPolicy.cached,
        ),
      ),
    );
  }

  void _armDeadline() => _deadlines.update(_items);

  void _deadlineReached(List<UserMatch> expired) {
    if (!active) return;
    for (final match in expired) {
      if (!match.lifecycle.allowsHistoryAt(serverNow)) {
        // A local deadline hides private data without treating it as a
        // permanent server removal: fresh server state may confirm or renew it.
        _purge(match.id, preserveIntent: true);
        _items.removeWhere((item) => item.id == match.id);
        _notice = 'ended';
      }
    }
    if (expired.isNotEmpty) _verified = false;
    _notify();
    _armDeadline();
    if (expired.isNotEmpty) unawaited(refresh());
  }

  @override
  Future<void> refresh() => _read(ReadPolicy.refresh);

  @override
  Future<void> refreshPhotos() => _read(
    ReadPolicy.refresh,
    background: true,
    historyPolicy: ReadPolicy.cached,
  );

  Future<void> _read(
    ReadPolicy policy, {
    bool background = false,
    ReadPolicy? historyPolicy,
  }) {
    if (_sync case final pending?) return pending;
    if (!active || !_foreground || retrySeconds > 0) return Future.value();
    if (listLoading || historyLoading) {
      _dirty = true;
      return Future.value();
    }
    final task = _refresh(
      policy,
      background: background,
      historyPolicy: historyPolicy ?? policy,
    );
    _sync = task;
    return task.whenComplete(() {
      if (!identical(_sync, task)) return;
      _sync = null;
      if (_dirty && active) {
        _dirty = false;
        _schedule();
      }
    });
  }

  Future<MatchPage> _readPage(
    RequestCancellation scope, {
    String? cursor,
    ReadPolicy policy = ReadPolicy.refresh,
  }) async {
    if (delivery.lookupRetryAt case final until?) {
      throw ApiFailure(
        ApiFailureKind.rateLimited,
        statusCode: 429,
        retryAt: until,
      );
    }
    try {
      return await repository.matches(scope, cursor: cursor, policy: policy);
    } on ApiFailure catch (error) {
      if (!scope.isCancelled && error.kind == ApiFailureKind.rateLimited) {
        delivery.deferLookup(error.retryAt);
      }
      rethrow;
    }
  }

  Future<void> _refresh(
    ReadPolicy policy, {
    required bool background,
    required ReadPolicy historyPolicy,
  }) async {
    final epoch = _epoch, chatEpoch = _chatEpoch;
    final languageRevision = session.localizationRevision;
    final photoChangeRevision = _photos.revision;
    final deliveryRevision = delivery.revision;
    final recentOnly = background && _verified && !_fullHistory;
    _fullHistory = false;
    final previousBoundary = _items.lastOrNull;
    final target = selectedId;
    final scope = _listScope;
    _listLoading = true;
    _backgroundRead = background;
    _failure = null;
    if (!background) {
      _verified = false;
      _listVerified = false;
    }
    final revision = ++_listRevision;
    bool current() => _alive(epoch) && revision == _listRevision;
    _notify();
    try {
      if (_awaitingAccess ||
          _outbox.requiresVerification ||
          _outbox.matchIds.any((id) => _outbox.pendingFor(id) != null)) {
        policy = ReadPolicy.refresh;
      }
      final pendingIds = _outbox.pendingIds.toSet();
      final items = <UserMatch>[];
      final seen = <String>{}, cursors = <String>{}, unavailable = <String>{};
      var coversLoadedMatches = false;
      String? cursor;
      do {
        final page = await _readPage(scope, cursor: cursor, policy: policy);
        if (!current()) return;
        if (languageRevision != session.localizationRevision) {
          _dirty = true;
          return;
        }
        for (final item in page.items) {
          if (_removed.contains(item.id) ||
              delivery.revoked(item.id) ||
              !seen.add(item.id)) {
            continue;
          }
          pendingIds.remove(item.id);
          final visible = item.lifecycle.allowsHistoryAt(serverNow);
          if (!visible) {
            unavailable.add(item.id);
          }
          if (!visible && item.historyAllowed && policy == ReadPolicy.cached) {
            _dirty = true;
          }
          if (visible) {
            items.add(item);
          }
        }
        coversLoadedMatches =
            coversLoadedMatches ||
            previousBoundary == null ||
            page.reaches(previousBoundary);
        cursor = page.cursor;
        if (cursor != null && !cursors.add(cursor)) {
          throw const ApiFailure(ApiFailureKind.invalidResponse);
        }
      } while (cursor != null &&
          (pendingIds.isNotEmpty ||
              !coversLoadedMatches ||
              (target != null && !seen.contains(target))));
      if (!current()) return;
      _items
        ..clear()
        ..addAll(items);
      _awaitingAccess = false;
      _listVerified = true;
      _listCursor = cursor;
      _readRevision++;
      _readAt = repository.matchesReadAt;
      for (final id in unavailable) {
        _purge(id, preserveIntent: policy == ReadPolicy.cached);
        if (target == id) _notice = 'ended';
      }
      for (final item in items) {
        delivery.authorize(
          permissionFor(repository, item),
          readRevision: deliveryRevision,
        );
      }
      _photos.accept(items, serverNow, startedAt: photoChangeRevision);
      if (cursor == null) {
        for (final id in {..._outbox.matchIds, ..._closures.keys}) {
          if (!seen.contains(id)) _purge(id);
        }
      }
      _armDeadline();
      if (target != null && _chatAlive(epoch, chatEpoch, target)) {
        final match = selected;
        if (match == null || !match.lifecycle.allowsHistoryAt(serverNow)) {
          _purge(target, preserveIntent: policy == ReadPolicy.cached);
          _notice = match == null ? 'unavailable' : 'ended';
        } else {
          await _refreshHistory(
            match,
            epoch,
            chatEpoch,
            recentOnly ? historyPolicy : policy,
            recentOnly,
          );
        }
      }
    } on ApiFailure catch (e) {
      if (current()) _error(e);
    } finally {
      if (current()) {
        _listLoading = false;
        _backgroundRead = false;
        _notify();
        if (failure == null &&
            _listVerified &&
            policy == ReadPolicy.refresh &&
            _realtimeEnabled) {
          delivery.resume();
        }
      }
    }
  }

  Future<void> _refreshHistory(
    UserMatch match,
    int epoch,
    int chatEpoch,
    ReadPolicy policy,
    bool recentOnly,
  ) async {
    final scope = _chatScope;
    try {
      await _history.refresh(
        (cursor) =>
            repository.messages(match, scope, cursor: cursor, policy: policy),
        scope,
        recentOnly: recentOnly,
      );
      if (!_chatAlive(epoch, chatEpoch, match.id)) return;
      _verified = true;
      _chatFailure = null;
    } on ApiFailure catch (e) {
      if (!_chatAlive(epoch, chatEpoch, match.id)) return;
      _error(e, chat: true);
      if (messagingDenied(e)) {
        _purge(match.id, remove: true);
        _notice = 'ended';
      }
      if (e.code == 'invalid_cursor') {
        repository.invalidate(matchId: match.id);
        _history.restartPagination();
        _dirty = true;
      }
    }
  }

  Future<void> loadMore() async {
    if (!active ||
        listLoading ||
        historyLoading ||
        listCursor == null ||
        retrySeconds > 0) {
      return;
    }
    final epoch = _epoch, revision = _listRevision;
    final languageRevision = session.localizationRevision;
    final cursor = listCursor;
    final deliveryRevision = delivery.revision;
    _listLoading = true;
    _failure = null;
    _notify();
    try {
      final page = await _readPage(_listScope, cursor: cursor);
      if (!_alive(epoch) || revision != _listRevision) return;
      if (page.cursor != null && page.cursor == cursor) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      if (languageRevision != session.localizationRevision) {
        _dirty = true;
        return;
      }
      final ids = _items.map((m) => m.id).toSet();
      for (final item in page.items) {
        if (!item.lifecycle.allowsHistoryAt(serverNow)) {
          _purge(item.id);
          _items.removeWhere((match) => match.id == item.id);
          continue;
        }
        if (!_removed.contains(item.id) &&
            !delivery.revoked(item.id) &&
            ids.add(item.id)) {
          delivery.authorize(
            permissionFor(repository, item),
            readRevision: deliveryRevision,
          );
          _items.add(item);
        }
      }
      _listCursor = page.cursor;
      _photos.accept(_items, serverNow);
      _armDeadline();
    } on ApiFailure catch (e) {
      if (_alive(epoch) && revision == _listRevision) {
        _error(e);
        if (e.code == 'invalid_cursor') _dirty = true;
      }
    } finally {
      if (_alive(epoch) && revision == _listRevision) {
        _listLoading = false;
        _notify();
        if (_dirty) {
          _dirty = false;
          _schedule();
        }
      }
    }
  }

  Future<void> openChat(String id) async {
    final owner = session.resourceKey;
    await drafts.ready;
    if (!accessible || session.resourceKey != owner) return;
    _chatEpoch++;
    _chatScope.cancel();
    _chatScope = RequestCancellation();
    _selectedId = id;
    _history.clear();
    _history.restartPagination();

    _verified = false;
    _reading = false;
    _historyLoading = false;
    _chatFailure = null;
    _readFailure = null;
    _notice = null;
    _validation = null;
    _notify();
    await _sync;
    if (active && selectedId == id) await _read(ReadPolicy.cached);
    // A connected event may have invalidated the initial navigation read.
    if (active &&
        selectedId == id &&
        _awaitingAccess &&
        _debounce?.isActive == true) {
      _debounce?.cancel();
      await refresh();
    }
  }

  void closeChat(String id, {bool notify = true}) {
    if (selectedId != id) return;
    _chatEpoch++;
    _chatScope.cancel();
    _chatScope = RequestCancellation();
    _selectedId = null;
    _history.clear();

    _verified = false;
    _chatFailure = null;
    _readFailure = null;
    _reading = false;
    _historyLoading = false;
    if (notify) _notify();
  }

  Future<void> older() async {
    final match = selected;
    if (!canRead ||
        match == null ||
        historyLoading ||
        listLoading ||
        messageCursor == null ||
        retrySeconds > 0) {
      return;
    }
    final epoch = _epoch, chatEpoch = _chatEpoch;
    _historyLoading = true;
    _notify();
    final scope = _chatScope;
    try {
      await _history.older(
        (cursor) => repository.messages(match, scope, cursor: cursor),
        scope,
      );
    } on ApiFailure catch (e) {
      if (_chatAlive(epoch, chatEpoch, match.id)) {
        _error(e, chat: true);
        if (messagingDenied(e)) {
          _purge(match.id, remove: true);
          _notice = 'ended';
        } else if (e.code == 'invalid_cursor') {
          repository.invalidate(matchId: match.id);
          _history.restartPagination();
          _dirty = true;
        }
      }
    } finally {
      if (_chatAlive(epoch, chatEpoch, match.id)) {
        _historyLoading = false;
        _notify();
        if (_dirty) {
          _dirty = false;
          _schedule();
        }
      }
    }
  }

  Future<void> send(String raw) async {
    final match = selected;
    if (match == null || !canSend) return;
    // Both views can still receive a submit callback for the consumed draft.
    // Typing the same text again creates a distinct, intentional message.
    if (sending &&
        draftFor(match.id).isEmpty &&
        pendingMessages.lastOrNull?.content == trimMessage(raw)) {
      return;
    }
    if (!drafts.loaded) {
      _error(const ApiFailure(ApiFailureKind.secureStorage), chat: true);
      _notify();
      return;
    }
    _validation = validateMessage(raw);
    if (validation != null) {
      _notify();
      return;
    }
    await delivery.submit(permissionFor(repository, match), raw);
  }

  Future<void> resumeSend() async {
    final id = selectedId;
    if (id != null && canSend && !sending) await delivery.retry(id);
  }

  void _onDelivery(DeliveryUpdate update) {
    if (!active) return;
    final id = update.id;
    if (update.removed) {
      _purge(id, remove: true);
      if (selectedId == id) _notice = 'ended';
    } else if (update.error case final error?) {
      _error(
        error,
        send: _outbox.failureFor(id) != null,
        chat: selectedId == id,
      );
    } else if (update.confirmed case final message?) {
      if (selectedId == id && verified) _history.confirmed(message);
      _schedule();
    }
    _notify();
  }

  Future<void> markRead(String messageId, {bool explicitRetry = false}) async {
    final id = selectedId;
    if (id == null || !canRead || reading || retrySeconds > 0) return;
    if (!_history.unreadIncoming(messageId, repository.owner)) return;
    final key = '$id:$messageId';
    if (explicitRetry) _readAttempted.remove(key);
    if (!_readAttempted.add(key)) return;
    final epoch = _epoch, chatEpoch = _chatEpoch;
    _reading = true;
    _readFailure = null;
    try {
      await repository.readThrough(id, messageId, _chatScope);
      if (_chatAlive(epoch, chatEpoch, id)) _schedule();
    } on ApiFailure catch (e) {
      if (_chatAlive(epoch, chatEpoch, id)) {
        _readFailure = e;
        _error(e, chat: true);
        if (messagingDenied(e)) {
          _purge(id, remove: true);
          _notice = 'ended';
          _schedule();
        }
      }
    } finally {
      if (_chatAlive(epoch, chatEpoch, id)) {
        _reading = false;
        _notify();
      }
    }
  }

  Future<void> endCurrent({bool block = false}) async {
    final match = selected;
    if (!active || match == null || ending || sending || retrySeconds > 0) {
      return;
    }
    final epoch = _epoch;
    if (block || !_closures.containsKey(match.id)) _closures[match.id] = block;
    delivery.freeze(match.id);
    _ending = true;
    _verified = false;
    _chatFailure = null;
    _notify();
    try {
      if (_closures[match.id] == true) {
        await repository.block(match.partner.id, _scope);
      } else {
        await repository.end(match.id, _scope);
      }
      if (!_alive(epoch)) return;
      _purge(match.id, remove: true);
      _notice = 'ended';
      _schedule();
    } on ApiFailure catch (e) {
      if (_alive(epoch)) {
        _error(e, chat: true);
        if (e.code == 'match_not_found') {
          _purge(match.id, remove: true);
          _notice = 'ended';
        } else {
          _schedule();
        }
      }
    } finally {
      if (_alive(epoch)) {
        _ending = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    notificationPreferences.clear();
    _photos.dispose();
    _continuation?.dispose();
    unawaited(_deliveryUpdates.cancel());
    _disposed = true;
    suspend();
    realtime.dispose();
    _cooldown.cancel();
    session.removeListener(_sessionChanged);
    _items.clear();
    _history.clear();
    _closures.clear();
    _readAttempted.clear();
    super.dispose();
  }
}
