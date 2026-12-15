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
import '../../notifications/data/notification_preferences_repository.dart';
import '../data/match_models.dart';
import '../data/matches_repository.dart';
import 'match_deadline_scheduler.dart';
import 'message_retry_scheduler.dart';

class MatchesController extends ChangeNotifier implements MatchAccess {
  MatchesController(
    this.repository, {
    RealtimeSubscription? realtime,
    DateTime Function()? now,
    this.onRemoved,
    this.drafts,
  }) : realtime = realtime ?? RealtimeClient(repository.session),
       _now = now ?? DateTime.now {
    _key = session.resourceKey;
    _localeRevision = session.localizationRevision;
    session.addListener(_sessionChanged);
    this.realtime.onSignal = _signal;
    this.realtime.onState = (connected, _) {
      if (!active || !_realtimeEnabled) return;
      _realtimeConnected = connected;
      if (connected &&
          MessageRetryScheduler.isRecoverable(sendFailure) &&
          canSend) {
        _sendRetry.retryOnReconnect();
      }
      _notify();
    };
  }
  final MatchesRepository repository;
  late final notificationPreferences = NotificationPreferencesRepository(
    session,
  );
  final DraftController? drafts;
  late final thumbnails = PrivatePhotoCache(photoUrls: session.photoUrls);
  late final profilePhotos = PrivatePhotoCache(
    maxEntries: 2,
    photoUrls: session.photoUrls,
  );

  void _invalidatePhoto(String id) {
    thumbnails.invalidate(id);
    profilePhotos.invalidate(id);
  }

  void _clearPhotoCaches() {
    thumbnails.clear();
    profilePhotos.clear();
  }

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

  final _photoBarriers = <String>{};
  final _pendingPhotoChanges = <String, int>{};
  int _photoChangeRevision = 0;

  @override
  bool photosBlocked(String id) =>
      _photoBarriers.contains(id) || _pendingPhotoChanges.containsKey(id);

  @override
  void blockPhotos(String id) {
    _invalidatePhoto(id);
    _photoBarriers.add(id);
    repository.invalidate(matchId: id);
    _notify();
  }

  void profilePhotoChanged() {
    if (!accessible) return;
    _clearPhotoCaches();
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

  void setRealtimeEnabled(bool enabled) {
    if (_realtimeEnabled == enabled) return;
    _realtimeEnabled = enabled;
    if (!enabled) {
      realtime.stop();
      _debounce?.cancel();
      _dirty = false;
      _realtimeConnected = false;
    } else if (active && retrySeconds == 0) {
      realtime.start();
      unawaited(_read(ReadPolicy.cached));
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
  Future<void>? _sync;
  Timer? _debounce;
  late final _sendRetry = MessageRetryScheduler(
    onRetry: () {
      if (canSend) unawaited(resumeSend(automatic: true));
    },
  );

  void _retrySendLater() {
    if (!active || !MessageRetryScheduler.isRecoverable(sendFailure)) {
      _sendRetry.cancel();
      return;
    }
    _sendRetry.schedule();
  }

  late final _deadlines = MatchDeadlineScheduler(
    now: () => serverNow,
    onElapsed: _deadlineReached,
  );
  late final RetryTicker _cooldown = RetryTicker(
    remaining: () => retrySeconds,
    onTick: () {
      if (!_disposed) notifyListeners();
      if (retrySeconds == 0 &&
          canSend &&
          sendFailure?.kind == ApiFailureKind.rateLimited) {
        unawaited(resumeSend());
      }
    },
  );
  Duration _clockOffset = Duration.zero;
  final _removed = <String>{}, _readAttempted = <String>{};
  late final _outbox = drafts?.outbox ?? MessageOutbox();
  final _closures = <String, bool>{};
  final _items = <UserMatch>[];
  final _messages = <ChatMessage>[];

  List<UserMatch> get items => List.unmodifiable(_items);

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  String? _listCursor;
  String? get listCursor => _listCursor;
  String? _messageCursor;
  String? get messageCursor => _messageCursor;
  String? _selectedId;
  @override
  String? get selectedId => _selectedId;

  String? get pendingEnd => _closures[selectedId] == false ? selectedId : null;

  String? get pendingBlock => _closures[selectedId] == true ? selectedId : null;
  int _historyPages = 1;
  bool _listLoading = false;
  bool get listLoading => _listLoading;
  bool _historyLoading = false;
  bool get historyLoading => _historyLoading;
  bool _sending = false;
  bool get sending => _sending;
  bool _reading = false;
  bool get reading => _reading;
  bool _backgroundRead = false;

  /// Server events update existing content without interrupting the editor.
  bool get showLoading => historyLoading || (listLoading && !_backgroundRead);
  bool _ending = false;
  @override
  bool get ending => _ending;
  bool _realtimeConnected = false;
  bool get realtimeConnected => _realtimeConnected;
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
    if (accessible && !_removed.contains(id)) {
      _outbox.setDraft(id, text);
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
    _photoBarriers.clear();
    _pendingPhotoChanges.clear();
    _clearPhotoCaches();
    _messages.clear();
    if (drafts == null) {
      _outbox.clear();
    } else {
      _outbox.quarantine();
    }
    _removed.clear();
    _readAttempted.clear();
    _selectedId = null;
    _closures.clear();
    _deadlines.reset();
    _clockOffset = Duration.zero;
    _dirty = false;
    _listCursor = null;
    _messageCursor = null;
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
    if (!_active) {
      _active = true;
      _scope = RequestCancellation();
      _chatScope = RequestCancellation();
    }
    final epoch = _epoch;
    if (drafts case final drafts?) {
      await drafts.ready;
      if (!_alive(epoch)) return;
    }
    await _sync;
    if (!_alive(epoch)) return;
    await _read(refresh ? ReadPolicy.refresh : ReadPolicy.cached);
    if (active && _realtimeEnabled && retrySeconds == 0) realtime.start();
  }

  void suspend({bool notify = true}) {
    if (sending) _outbox.interrupt(selectedId);
    _active = false;
    _epoch++;
    _chatEpoch++;
    _scope.cancel();
    _chatScope.cancel();
    realtime.stop();
    _deadlines.cancel();
    _debounce?.cancel();
    _sendRetry.cancel();
    _verified = false;
    _listVerified = false;
    _realtimeConnected = false;
    _listLoading = false;
    _historyLoading = false;
    _sending = false;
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
    _invalidatePhoto(id);
    repository.invalidate(matchId: id);
    _continuation?.forgetMatch(id);
    if (preserveIntent) {
      _outbox.quarantineMatch(id);
    } else {
      _outbox.forget(id);
      unawaited(drafts?.flush());
    }
    _readAttempted.removeWhere((key) => key.startsWith('$id:'));
    if (!preserveIntent) _closures.remove(id);
    if (selectedId == id) {
      _chatEpoch++;
      _chatScope.cancel();
      _chatScope = RequestCancellation();
      _messages.clear();
      _messageCursor = null;
      _verified = false;
      _sending = false;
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

  void _signal(MobileSignal signal) {
    if (!active || !_realtimeEnabled) return;
    if (signal.serverTime case final time?) {
      _clockOffset = time.difference(_now().toUtc());
      _armDeadline();
    }
    if (signal.type == 'heartbeat') return;
    if (signal.type == 'subscription.updated') {
      _continuation?.invalidateQuota();
      return;
    }
    final id = signal.matchId;
    repository.invalidate(matchId: id);
    if (signal.ended && id != null) {
      _pendingPhotoChanges.remove(id);
      _purge(id, remove: true);
      _notice = 'ended';
      _notify();
    } else if (signal.type == 'matches.invalidated') {
      _clearPhotoCaches();
      _pendingPhotoChanges.clear();
      _privacyEpoch++;
      _epoch++;
      _chatEpoch++;
      _scope.cancel();
      _chatScope.cancel();
      _scope = RequestCancellation();
      _chatScope = RequestCancellation();
      _listLoading = false;
      _historyLoading = false;
      _sending = false;
      _reading = false;
      _ending = false;
      _outbox.quarantine();
      _sendRetry.cancel();
      for (final id in {
        ..._outbox.matchIds,
        ..._closures.keys,
        ..._items.map((m) => m.id),
      }) {
        _purge(id, preserveIntent: true);
      }
      _items.clear();
      _messages.clear();
      _verified = false;
      _listVerified = false;
      _notify();
    } else if (signal.type == 'match.updated' && id != null) {
      if (signal.matchUpdate != MatchUpdateKind.continuation) {
        _pendingPhotoChanges[id] = ++_photoChangeRevision;
        _invalidatePhoto(id);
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

  void _syncPhotoGrants() {
    final photos = {
      for (final match in _items)
        if (match.photosRevealed &&
            !photosBlocked(match.id) &&
            match.lifecycle.allowsHistoryAt(serverNow) &&
            match.partner.photo != null)
          match.id: match.partner.photo!,
    };
    thumbnails.retainAuthorized(photos);
    profilePhotos.retainAuthorized(photos);
  }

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
    if (!active || retrySeconds > 0) return Future.value();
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
      if (identical(_sync, task)) _sync = null;
      if (_dirty && active) {
        _dirty = false;
        _schedule();
      }
    });
  }

  Future<void> _refresh(
    ReadPolicy policy, {
    required bool background,
    required ReadPolicy historyPolicy,
  }) async {
    final epoch = _epoch, chatEpoch = _chatEpoch;
    final languageRevision = session.localizationRevision;
    final photoChangeRevision = _photoChangeRevision;
    final previousBoundary = _items.lastOrNull;
    final target = selectedId;
    final scope = _scope;
    _listLoading = true;
    _backgroundRead = background;
    _failure = null;
    if (!background) {
      _verified = false;
      _listVerified = false;
    }
    _listRevision++;
    _notify();
    try {
      if (_outbox.requiresVerification ||
          _outbox.matchIds.any((id) => _outbox.pendingFor(id) != null)) {
        policy = ReadPolicy.refresh;
      }
      final pendingIds = _outbox.pendingIds.toSet();
      final items = <UserMatch>[];
      final seen = <String>{}, cursors = <String>{}, unavailable = <String>{};
      var coversLoadedMatches = false;
      String? cursor;
      do {
        final page = await repository.matches(
          scope,
          cursor: cursor,
          policy: policy,
        );
        if (!_alive(epoch)) return;
        if (languageRevision != session.localizationRevision) {
          _dirty = true;
          return;
        }
        for (final item in page.items) {
          if (_removed.contains(item.id) || !seen.add(item.id)) continue;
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
      if (!_alive(epoch)) return;
      _items
        ..clear()
        ..addAll(items);
      _listVerified = true;
      _listCursor = cursor;
      _readRevision++;
      _readAt = repository.matchesReadAt;
      for (final id in unavailable) {
        _purge(id);
        if (target == id) _notice = 'ended';
      }
      for (final item in items) {
        _outbox.authorize(item.id);
        if (!item.myRevealed) _photoBarriers.remove(item.id);
      }
      // A list request already in flight can still contain the old grant.
      _pendingPhotoChanges.removeWhere(
        (_, changeRevision) => changeRevision <= photoChangeRevision,
      );
      _syncPhotoGrants();
      if (cursor == null) {
        for (final id in {..._outbox.matchIds, ..._closures.keys}) {
          if (!seen.contains(id)) _purge(id);
        }
      }
      _armDeadline();
      if (target != null && _chatAlive(epoch, chatEpoch, target)) {
        final match = selected;
        if (match == null || !match.lifecycle.allowsHistoryAt(serverNow)) {
          _purge(target);
          _notice = 'ended';
        } else {
          await _refreshHistory(match, epoch, chatEpoch, historyPolicy);
        }
      }
    } on ApiFailure catch (e) {
      if (_alive(epoch)) _error(e);
    } finally {
      if (_alive(epoch)) {
        _listLoading = false;
        _backgroundRead = false;
        _notify();
        if (failure == null &&
            _listVerified &&
            policy == ReadPolicy.refresh &&
            _realtimeEnabled) {
          unawaited(_resumeOtherChats(epoch));
        }
        if (canSend &&
            (sendFailure == null ||
                sendFailure?.kind == ApiFailureKind.cancelled) &&
            pendingMessage != null) {
          unawaited(resumeSend());
        } else if (canSend &&
            MessageRetryScheduler.isRecoverable(sendFailure) &&
            !_sendRetry.isActive) {
          _retrySendLater();
        }
      }
    }
  }

  Future<void> _refreshHistory(
    UserMatch match,
    int epoch,
    int chatEpoch,
    ReadPolicy policy,
  ) async {
    final result = <ChatMessage>[];
    final originalIds = _messages.map((message) => message.id).toSet();
    final seen = <String>{}, cursors = <String>{};
    String? cursor;
    final scope = _chatScope;
    try {
      for (var pageNumber = 0; pageNumber < _historyPages; pageNumber++) {
        final page = await repository.messages(
          match,
          scope,
          cursor: cursor,
          policy: policy,
        );
        if (!_chatAlive(epoch, chatEpoch, match.id)) return;
        for (final message in page.items) {
          if (seen.add(message.id)) result.add(message);
        }
        cursor = page.cursor;
        if (cursor == null) break;
        if (!cursors.add(cursor)) {
          throw const ApiFailure(ApiFailureKind.invalidResponse);
        }
      }
      if (!_chatAlive(epoch, chatEpoch, match.id)) return;
      // The editor remains usable during a background read. A successful send
      // may finish after the server took its history snapshot.
      final sentDuringRead = _messages
          .where(
            (message) =>
                message.senderId == ownerId &&
                !originalIds.contains(message.id) &&
                !seen.contains(message.id),
          )
          .toList();
      _messages
        ..clear()
        ..addAll([...sentDuringRead, ...result]);
      _messageCursor = cursor;
      _verified = true;
      _chatFailure = null;
    } on ApiFailure catch (e) {
      if (!_chatAlive(epoch, chatEpoch, match.id)) return;
      _error(e, chat: true);
      if (_denied(e)) {
        _purge(match.id, remove: true);
        _notice = 'ended';
      }
      if (e.code == 'invalid_cursor') {
        repository.invalidate(matchId: match.id);
        _historyPages = 1;
        _dirty = true;
      }
    }
  }

  bool _denied(ApiFailure e) => [
    'match_not_found',
    'match_expired',
    'messaging_not_available',
    'invalid_match_state',
    'match_blocked',
  ].contains(e.code);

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
    _listLoading = true;
    _failure = null;
    _notify();
    try {
      final page = await repository.matches(_scope, cursor: cursor);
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
        if (!_removed.contains(item.id) && ids.add(item.id)) {
          _outbox.authorize(item.id);
          _items.add(item);
        }
      }
      _listCursor = page.cursor;
      _syncPhotoGrants();
      _armDeadline();
    } on ApiFailure catch (e) {
      if (_alive(epoch)) {
        _error(e);
        if (e.code == 'invalid_cursor') _dirty = true;
      }
    } finally {
      if (_alive(epoch)) {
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
    if (drafts case final drafts?) {
      final owner = session.resourceKey;
      await drafts.ready;
      if (!accessible || session.resourceKey != owner) return;
    }
    _sendRetry.reset();
    _chatEpoch++;
    _chatScope.cancel();
    _chatScope = RequestCancellation();
    _selectedId = id;
    _messages.clear();
    _historyPages = 1;
    _messageCursor = null;
    _verified = false;
    _sending = false;
    _reading = false;
    _historyLoading = false;
    _chatFailure = null;
    _readFailure = null;
    _notice = null;
    _validation = null;
    _notify();
    await _sync;
    if (active && selectedId == id) await _read(ReadPolicy.cached);
  }

  void closeChat(String id, {bool notify = true}) {
    if (selectedId != id) return;
    _sendRetry.cancel();
    _chatEpoch++;
    _chatScope.cancel();
    _chatScope = RequestCancellation();
    _selectedId = null;
    _messages.clear();
    _messageCursor = null;
    _verified = false;
    _chatFailure = null;
    _readFailure = null;
    _sending = false;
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
    final cursor = messageCursor;
    _historyLoading = true;
    _notify();
    try {
      final page = await repository.messages(match, _chatScope, cursor: cursor);
      if (!_chatAlive(epoch, chatEpoch, match.id)) return;
      if (page.cursor != null && page.cursor == cursor) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      final ids = _messages.map((m) => m.id).toSet();
      for (final m in page.items) {
        if (ids.add(m.id)) _messages.add(m);
      }
      _messageCursor = page.cursor;
      _historyPages++;
    } on ApiFailure catch (e) {
      if (_chatAlive(epoch, chatEpoch, match.id)) {
        _error(e, chat: true);
        if (_denied(e)) {
          _purge(match.id, remove: true);
          _notice = 'ended';
        } else if (e.code == 'invalid_cursor') {
          repository.invalidate(matchId: match.id);
          _historyPages = 1;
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
    _validation = validateMessage(raw);
    if (validation != null) {
      _notify();
      return;
    }
    _outbox.prepare(match.id, raw);
    _notify();
    if (sending || sendFailure != null) {
      final persisted = await drafts?.flush();
      if (persisted == false && accessible && selectedId == match.id) {
        _error(const ApiFailure(ApiFailureKind.secureStorage), chat: true);
        _notify();
      }
      return;
    }
    await resumeSend();
  }

  Future<void> resumeSend({bool automatic = false}) async {
    final match = selected, intent = pendingMessage;
    if (!canSend || sending || match == null || intent == null) return;
    _sendRetry.cancel();
    if (!automatic) _sendRetry.reset();
    _outbox.clearFailure(match.id);
    await _deliver(match);
  }

  Future<void> _resumeOtherChats(int epoch) async {
    for (final match in List.of(_items)) {
      if (!_alive(epoch) || !_listVerified || !_realtimeEnabled) return;
      if (match.id == selectedId || _outbox.pendingFor(match.id) == null) {
        continue;
      }
      final error = _outbox.failureFor(match.id);
      if (error != null && error.kind != ApiFailureKind.cancelled) continue;
      await _deliver(match);
    }
  }

  Future<void> _deliver(UserMatch match) async {
    final epoch = _epoch;
    final id = match.id;
    final delivery = _outbox.claim(id, _scope);
    if (delivery == null) {
      // Another view may own the delivery, but this submission still needs
      // its own durability barrier.
      await drafts?.flush();
      return;
    }
    bool alive() => _alive(epoch) && !delivery.isCancelled;
    bool allowed() =>
        alive() &&
        !_closures.containsKey(id) &&
        retrySeconds == 0 &&
        _items.any(
          (item) => item.id == id && item.lifecycle.allowsSendAt(serverNow),
        );
    if (!allowed()) {
      _outbox.release(id, delivery);
      return;
    }
    if (selectedId == id) _sending = true;
    _validation = null;
    _notify();
    try {
      while (allowed()) {
        final next = _outbox.pendingFor(id);
        if (next == null) break;
        try {
          if (await drafts?.flush() == false) {
            throw const ApiFailure(ApiFailureKind.secureStorage);
          }
          if (!allowed() || !identical(next, _outbox.pendingFor(id))) return;
          final message = await repository.send(match, next, delivery);
          if (!alive()) return;
          if (selectedId == id && !_messages.any((m) => m.id == message.id)) {
            _messages.insert(0, message);
          }
          _outbox.acknowledge(id, next);
          if (selectedId == id) _sendRetry.reset();
          _notify();
          if (await drafts?.flush() == false && alive()) {
            _error(
              const ApiFailure(ApiFailureKind.secureStorage),
              chat: selectedId == id,
            );
            break;
          }
        } on ApiFailure catch (e) {
          if (!alive()) return;
          _outbox.fail(id, next, e);
          _error(e, send: true);
          if (selectedId == id) _retrySendLater();
          if (_denied(e)) {
            _purge(id, remove: true);
            if (selectedId == id) _notice = 'ended';
          }
          break;
        }
      }
      if (alive()) _schedule();
    } finally {
      _outbox.release(id, delivery);
      if (alive()) {
        if (selectedId == id) _sending = false;
        _notify();
      }
    }
  }

  Future<void> markRead(String messageId, {bool explicitRetry = false}) async {
    final id = selectedId;
    if (id == null || !canRead || reading || retrySeconds > 0) return;
    final incoming = _messages.where(
      (m) =>
          m.id == messageId &&
          m.senderId != repository.owner &&
          m.readAt == null,
    );
    if (incoming.isEmpty) return;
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
        if (_denied(e)) {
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
    thumbnails.dispose();
    profilePhotos.dispose();
    _continuation?.dispose();
    _disposed = true;
    suspend();
    realtime.dispose();
    _cooldown.cancel();
    session.removeListener(_sessionChanged);
    _items.clear();
    _messages.clear();
    if (drafts == null) _outbox.clear();
    _closures.clear();
    _readAttempted.clear();
    super.dispose();
  }
}
