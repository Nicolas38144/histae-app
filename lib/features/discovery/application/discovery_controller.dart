import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/read_snapshots.dart';
import '../../../core/network/retry_after.dart';
import '../../auth/domain/authenticated_session.dart';
import '../../consents/domain/consent_state.dart';
import '../../profile/application/profile_controller.dart';
import '../data/device_location.dart';
import '../data/discovery_models.dart';
import '../data/discovery_repository.dart';

class EncounterReceipt {
  const EncounterReceipt(this.match, this.profile);
  final ReceivedMatch match;
  final FeedProfile profile;
}

/// A new instance is published only after a choice is acknowledged by the API.
class DiscoveryChoiceFeedback {
  DiscoveryChoiceFeedback(this.decision);
  final SwipeDecision decision;
}

class DiscoveryController extends ChangeNotifier {
  DiscoveryController(
    this.repository,
    this.location, {
    DateTime Function()? now,
    Duration Function()? elapsed,
  }) : _now = now ?? DateTime.now {
    final clock = Stopwatch()..start();
    _elapsed = elapsed ?? (() => clock.elapsed);
    _resourceKey = session.resourceKey;
    _localeRevision = session.localizationRevision;
    session.addListener(_sessionChanged);
  }
  final DiscoveryRepository repository;
  final LocationSource location;
  final DateTime Function() _now;
  late final Duration Function() _elapsed;

  SessionApi get session => repository.session;
  late String _resourceKey;
  late int _localeRevision;
  bool _languageDirty = false;
  RequestCancellation _scope = RequestCancellation();
  RequestCancellation? _locationScope;
  int _epoch = 0;
  int _checkedProfileRevision = 0;
  bool _active = false, _disposed = false;
  bool _foreground = true, _statusCheckPending = false;
  bool _loading = false;
  bool get loading => _loading;
  bool _locating = false;
  bool get locating => _locating;
  bool _sending = false;
  bool get sending => _sending;
  DiscoveryStatus? _status;
  DiscoveryStatus? get status => _status;
  ApiFailure? _failure;
  ApiFailure? get failure => _failure;
  ApiFailure? _locationFailure;
  ApiFailure? get locationFailure => _locationFailure;
  LocationIssue? _locationIssue;
  LocationIssue? get locationIssue => _locationIssue;
  String? _notice;
  String? get notice => _notice;
  bool _approximate = false;
  bool get approximate => _approximate;
  bool _uncertain = false;
  bool get uncertain => _uncertain;
  final _queue = <FeedProfile>[];
  final _seen = <String>{}, _removed = <String>{};
  String? _cursor;
  bool _exhausted = false;
  bool get exhausted => _exhausted;
  int _completedProfiles = 0;
  NativeFeedAdPlacement? _nativeAd;
  int get completedProfiles => _completedProfiles;
  NativeFeedAdPlacement? get nativeAd => _nativeAd;

  /// Makes the slot available for preloading two profiles before it is due.
  int? get nativeAdAfterProfile {
    final interval = _nativeAd?.everyProfiles;
    if (interval == null) return null;
    final afterProfile = (_completedProfiles + 2) ~/ interval * interval;
    return afterProfile > 0 && _completedProfiles <= afterProfile
        ? afterProfile
        : null;
  }

  PendingChoice? _pending;
  PendingChoice? get pending => _pending;
  EncounterReceipt? _encounter;
  EncounterReceipt? get encounter => _encounter;
  DiscoveryChoiceFeedback? _choiceFeedback;
  DiscoveryChoiceFeedback? get choiceFeedback => _choiceFeedback;

  void forgetEncounter(String matchId) {
    if (encounter?.match.id != matchId) return;
    _encounter = null;
    if (!_disposed) notifyListeners();
  }

  Timer? _expiryTimer;
  late final RetryTicker _retryTimer = RetryTicker(
    remaining: () => retrySeconds > locationRetrySeconds
        ? retrySeconds
        : locationRetrySeconds,
    onTick: () {
      if (locationRetrySeconds == 0 && locationFailure?.retryAt != null) {
        _locationFailure = null;
      }
      _notify();
    },
  );
  DateTime? _retryAt, _checkedExpiry;
  DateTime? _timedDeadline, _wallExpiry;
  Duration? _expiresAt, _locationRetryAt;
  bool _serverTimed = false;

  bool get accessible =>
      !_disposed && session.hasSession && session.phase == SessionPhase.ready;

  bool get active => _active && accessible;

  Duration? get _timeUntilExpiry {
    final end = _expiresAt;
    final wall = _wallExpiry;
    if (end == null || wall == null) return null;
    final elapsedRemaining = end - _elapsed();
    // The wall clock can account for device sleep on platforms whose
    // monotonic clock stops in suspend. A rollback never increases the budget.
    final wallRemaining = wall.difference(_now().toUtc());
    return elapsedRemaining < wallRemaining ? elapsedRemaining : wallRemaining;
  }

  bool get _deadlineReached =>
      status?.ready == true &&
      (_checkedExpiry == status?.discoveryUntil ||
          (_timeUntilExpiry ?? Duration.zero) <= Duration.zero);

  bool get locationExpired =>
      _deadlineReached ||
      status?.location?.status == DiscoveryLocationStatus.expired ||
      (status?.location == null &&
          status?.requiredActions.contains(DiscoveryAction.freshPresence) ==
              true &&
          status?.discoveryUntil?.isAfter(_now().toUtc()) == false);

  bool get ready => status?.ready == true && !_deadlineReached;

  bool get canShowProfiles =>
      ready && (failure == null || _canKeepStatus(failure!));

  List<DiscoveryAction> get requiredActions => _deadlineReached
      ? const [DiscoveryAction.freshPresence]
      : status?.requiredActions ?? const [];

  bool get busy => loading || locating || sending;

  bool needsProfileRefresh(ProfileController profile) =>
      profile.discoveryDetailsRevision != _checkedProfileRevision;

  bool canRefreshProfile(ProfileController profile) =>
      active &&
      profile.accessible &&
      !busy &&
      retrySeconds == 0 &&
      !profile.loading &&
      !profile.saving &&
      profile.retrySeconds == 0;

  /// Recheck only after a relevant edit, when the feed can present its result.
  Future<void> refreshAfterProfileEdit(
    ProfileController profile, {
    required bool Function() isVisible,
  }) async {
    if (!needsProfileRefresh(profile) ||
        !canRefreshProfile(profile) ||
        !isVisible()) {
      return;
    }
    final epoch = _epoch;
    final revision = profile.discoveryDetailsRevision;
    if (!profile.discoveryDetailsConfirmed) {
      await profile.refreshDiscoveryDetails();
    }
    if (!_alive(epoch) ||
        profile.discoveryDetailsRevision != revision ||
        !canRefreshProfile(profile) ||
        !isVisible()) {
      return;
    }
    _checkedProfileRevision = revision;
    deactivate();
    await activate(profileDetailsPolicy: ReadPolicy.cached);
  }

  bool get canChoose =>
      active &&
      _foreground &&
      canShowProfiles &&
      !busy &&
      pending == null &&
      retrySeconds == 0 &&
      current != null;

  bool get canResume =>
      active &&
      _foreground &&
      !busy &&
      pending != null &&
      (ready || pending!.action == PendingAction.block) &&
      retrySeconds == 0;

  bool get locationConsent =>
      status?.location?.status != DiscoveryLocationStatus.consentRequired &&
      (session.consents?.consents.any(
            (c) => c.type == ConsentType.location && c.current,
          ) ??
          false);

  FeedProfile? get current =>
      pending?.profile ?? (_queue.isEmpty ? null : _queue.first);

  int get retrySeconds => retrySecondsUntil(_retryAt, now: _now());
  int get locationRetrySeconds {
    final remaining = _locationRetryAt;
    if (remaining == null) return 0;
    final milliseconds = (remaining - _elapsed()).inMilliseconds;
    return milliseconds > 0 ? (milliseconds / 1000).ceil() : 0;
  }

  bool get canUpdateLocation =>
      active &&
      _foreground &&
      !busy &&
      retrySeconds == 0 &&
      locationRetrySeconds == 0;

  bool _alive(int epoch) => active && epoch == _epoch && !_scope.isCancelled;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    if (_resourceKey == session.resourceKey && accessible) {
      if (_localeRevision != session.localizationRevision) {
        _localeRevision = session.localizationRevision;
        _languageDirty = true;
        // Do not cancel a swipe/GPS mutation or alter an uncertain intention.
        unawaited(_refreshPending());
      }
      return;
    }
    _resourceKey = session.resourceKey;
    _localeRevision = session.localizationRevision;
    _checkedProfileRevision = 0;
    deactivate();
    _status = null;
    _pending = null;
    _encounter = null;
    _failure = null;
    _locationFailure = null;
    _locationIssue = null;
    _approximate = false;
    _uncertain = false;
    _notice = null;
    _queue.clear();
    _seen.clear();
    _removed.clear();
    _completedProfiles = 0;
    _cursor = null;
    _retryAt = null;
    _checkedExpiry = null;
    _timedDeadline = null;
    _wallExpiry = null;
    _serverTimed = false;
    _expiresAt = null;
    _locationRetryAt = null;
    _retryTimer.cancel();
    _notify();
  }

  Future<void> activate({
    ReadPolicy profileDetailsPolicy = ReadPolicy.refresh,
  }) async {
    if (!accessible || _active) return;
    _active = true;
    _scope = RequestCancellation();
    await refresh(profileDetailsPolicy: profileDetailsPolicy);
  }

  void deactivate({bool notify = true}) {
    _choiceFeedback = null;
    _active = false;
    _epoch++;
    _scope.cancel();
    _locationScope?.cancel();
    _locationScope = null;
    _expiryTimer?.cancel();
    _statusCheckPending = false;
    if (sending && pending != null) _uncertain = true;
    _loading = false;
    _locating = false;
    _sending = false;
    _clearFeed();
    _status = null;
    // Keep only a pending immutable choice and receipt within this session.
    if (notify) _notify();
  }

  void _clearFeed() {
    _queue.clear();
    _seen.clear();
    _cursor = null;
    _nativeAd = null;
    _exhausted = false;
  }

  void _error(ApiFailure error) {
    _failure = error;
    if (error.retryAt != null &&
        (_retryAt == null || error.retryAt!.isAfter(_retryAt!))) {
      _retryAt = error.retryAt;
    }
    if (retrySeconds > 0) {
      _retryTimer.cancel();
      _retryTimer.restart();
    }
    if (error.kind == ApiFailureKind.consentRequired) {
      unawaited(session.synchronize());
    }
  }

  bool _canKeepStatus(ApiFailure error) => switch (error.kind) {
    ApiFailureKind.network ||
    ApiFailureKind.timeout ||
    ApiFailureKind.rateLimited ||
    ApiFailureKind.server ||
    ApiFailureKind.unavailable => true,
    _ => false,
  };

  void _forgetStatus() {
    _status = null;
    _expiryTimer?.cancel();
    _clearFeed();
  }

  void _acceptStatus(DiscoveryStatus next, Duration readStarted) {
    _status = next;
    if (next.discoveryUntil case final deadline?) {
      // The HTTP Date comes from the response. Counting time from the start
      // of the read also accounts for the follow-up profile reads.
      final elapsed = _elapsed();
      final now = _now().toUtc();
      final sameDeadline = _timedDeadline == deadline;
      final estimate = next.serverDate == null
          ? elapsed + deadline.difference(now)
          : readStarted + deadline.difference(next.serverDate!);
      if (!sameDeadline ||
          (next.serverDate != null && !_serverTimed) ||
          _expiresAt == null ||
          estimate < _expiresAt!) {
        _expiresAt = estimate;
      }
      if (!sameDeadline || next.serverDate != null) {
        _wallExpiry = now.add(_expiresAt! - elapsed);
      }
      if (next.serverDate != null && _expiresAt! > elapsed) {
        // A trusted read can correct an early wall-clock expiry.
        _checkedExpiry = null;
      }
      _timedDeadline = deadline;
      _serverTimed = next.serverDate != null || (sameDeadline && _serverTimed);
    }
    if (!ready) _clearFeed();
    _armExpiry();
  }

  void _armExpiry() {
    _expiryTimer?.cancel();
    final deadline = status?.discoveryUntil;
    final wait = _timeUntilExpiry;
    if (!_foreground ||
        status?.ready != true ||
        deadline == null ||
        deadline == _checkedExpiry ||
        wait == null) {
      return;
    }
    _expiryTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (!active || !_foreground) return;
      if (!_deadlineReached) {
        _armExpiry();
        return;
      }
      _expireZone();
      _statusCheckPending = true;
      unawaited(_refreshPending());
    });
  }

  void _expireZone() {
    _checkedExpiry = status?.discoveryUntil;
    // Let an in-flight write finish. Only its response can confirm the choice.
    _clearFeed();
    _notify();
  }

  void setForeground(bool foreground) {
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _expiryTimer?.cancel();
      _locationScope?.cancel();
      return;
    }
    if (!active) {
      if (accessible) unawaited(activate());
      return;
    }
    if (_deadlineReached) {
      _expireZone();
    } else {
      _armExpiry();
    }
    _statusCheckPending = true;
    unawaited(_refreshPending());
  }

  Future<void> _refreshPending() async {
    if (_languageDirty) {
      await refresh();
    } else if (_statusCheckPending) {
      await refresh(
        profileDetailsPolicy: ReadPolicy.cached,
        reloadProfiles: false,
      );
    }
  }

  Future<void> refresh({
    ReadPolicy profileDetailsPolicy = ReadPolicy.refresh,
    bool reloadProfiles = true,
  }) async {
    if (!active || !_foreground || busy || retrySeconds > 0) return;
    final epoch = _epoch;
    final languageRevision = session.localizationRevision;
    final wasReady = ready;
    final previousDeadline = status?.discoveryUntil;
    final readStarted = _elapsed();
    _statusCheckPending = false;
    _languageDirty = false;
    _loading = true;
    _failure = null;
    _notify();
    try {
      final next = await repository.status(
        _scope,
        profileDetailsPolicy: profileDetailsPolicy,
      );
      if (!_alive(epoch) || languageRevision != session.localizationRevision) {
        return;
      }
      _acceptStatus(next, readStarted);
      final zoneUpdated =
          previousDeadline != null && previousDeadline != next.discoveryUntil;
      if (zoneUpdated) _clearFeed();
      if (_foreground &&
          ready &&
          pending == null &&
          (reloadProfiles ||
              zoneUpdated ||
              !wasReady ||
              (current == null && !exhausted))) {
        if (reloadProfiles) _clearFeed();
        await _readPages(epoch);
      }
    } on ApiFailure catch (e) {
      if (_alive(epoch)) {
        _error(e);
        if (!_canKeepStatus(e)) _forgetStatus();
        if (e.kind == ApiFailureKind.discoveryNotReady && _foreground) {
          try {
            final diagnosticStarted = _elapsed();
            final diagnostic = await repository.status(_scope);
            if (_alive(epoch)) {
              _acceptStatus(diagnostic, diagnosticStarted);
            }
          } on ApiFailure catch (again) {
            if (_alive(epoch)) _error(again);
          }
        }
      }
    } finally {
      if (_alive(epoch)) {
        _loading = false;
        _notify();
        unawaited(_refreshPending());
      }
    }
  }

  Future<void> _readPages(int epoch) async {
    final languageRevision = session.localizationRevision;
    var restarted = false;
    for (var page = 0; page < 3; page++) {
      if (!ready || !_foreground) return;
      FeedPage result;
      try {
        result = await repository.feed(_cursor, _scope);
      } on ApiFailure catch (e) {
        if (!_alive(epoch) ||
            !ready ||
            !_foreground ||
            languageRevision != session.localizationRevision) {
          return;
        }
        if (e.code == 'invalid_cursor' && !restarted) {
          restarted = true;
          _cursor = null;
          _seen.clear();
          _queue.clear();
          result = await repository.feed(null, _scope);
        } else {
          rethrow;
        }
      }
      if (!_alive(epoch) ||
          !ready ||
          !_foreground ||
          languageRevision != session.localizationRevision) {
        return;
      }
      if (result.nextCursor != null && result.nextCursor == _cursor) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      for (final profile in result.profiles) {
        if (profile.id == session.identity?.userId) {
          throw const ApiFailure(ApiFailureKind.invalidResponse);
        }
        if (!_removed.contains(profile.id) && _seen.add(profile.id)) {
          _queue.add(profile);
        }
      }
      _cursor = result.nextCursor;
      _nativeAd = result.nativeAd;
      _exhausted = _cursor == null;
      if (_queue.isNotEmpty || exhausted) return;
    }
  }

  Future<void> loadMore() async {
    if (!active ||
        !_foreground ||
        busy ||
        !ready ||
        pending != null ||
        exhausted ||
        retrySeconds > 0) {
      return;
    }
    final epoch = _epoch;
    _languageDirty = false;
    _loading = true;
    _failure = null;
    _notify();
    try {
      await _readPages(epoch);
    } on ApiFailure catch (e) {
      if (_alive(epoch)) {
        _error(e);
        if (e.kind == ApiFailureKind.discoveryNotReady) {
          _forgetStatus();
        }
      }
    } finally {
      if (_alive(epoch)) {
        _loading = false;
        _notify();
        unawaited(_refreshPending());
      }
    }
    if (_alive(epoch) && status == null) await refresh();
  }

  Future<void> publishLocation() async {
    if (!canUpdateLocation || !locationConsent) return;
    final epoch = _epoch;
    final scope = RequestCancellation();
    _locationScope = scope;
    _locating = true;
    _notice = null;
    _locationIssue = null;
    _locationFailure = null;
    _notify();
    var changed = false;
    try {
      // Check consent again before transmission, after any native permission UI.
      final fix = await location.locate(scope);
      if (!_alive(epoch) || scope.isCancelled || !locationConsent) return;
      if (!fix.freshAt(_now())) {
        throw const LocationFailure(LocationIssue.stale);
      }
      await repository.presence(fix.latitude, fix.longitude, scope);
      if (!_alive(epoch) || scope.isCancelled) return;
      changed = true;
      _clearFeed();
      _approximate = fix.approximate;
      _notice = fix.approximate ? 'location_approximate' : null;
    } on LocationFailure catch (e) {
      if (_alive(epoch) && !scope.isCancelled) _locationIssue = e.issue;
    } on ApiFailure catch (e) {
      if (_alive(epoch) && !scope.isCancelled) {
        _locationFailure = e;
        if (e.retryAt case final retryAt?) {
          _locationRetryAt = _elapsed() + retryAt.difference(_now());
          _retryTimer.restart();
        }
        if (e.kind == ApiFailureKind.consentRequired) {
          _forgetStatus();
          unawaited(session.synchronize());
          _statusCheckPending = true;
        } else if (_canKeepStatus(e) && e.kind != ApiFailureKind.rateLimited) {
          // A lost response may have applied the write. Re-read once.
          _statusCheckPending = true;
        }
      }
    } finally {
      if (_alive(epoch)) {
        _locationScope = null;
        _locating = false;
        _notify();
        if (changed) {
          await refresh();
        } else {
          await _refreshPending();
        }
      }
    }
  }

  Future<EncounterReceipt?> decide(SwipeDecision decision) async {
    if (!canChoose) return null;
    _pending = PendingChoice(
      current!,
      decision == SwipeDecision.like ? PendingAction.like : PendingAction.pass,
    );
    return resumeChoice();
  }

  Future<EncounterReceipt?> blockProfile(FeedProfile profile) async {
    if (!active || !_foreground || busy || retrySeconds > 0) return null;
    // An explicit block supersedes an uncertain like/pass, never changes it to
    // its opposite. The server invalidates any match already created.
    _pending = PendingChoice(profile, PendingAction.block);
    return resumeChoice();
  }

  Future<EncounterReceipt?> resumeChoice() async {
    if (!canResume) return null;
    final intent = pending!;
    final epoch = _epoch;
    _sending = true;
    _notice = null;
    _choiceFeedback = null;
    _failure = null;
    _notify();
    EncounterReceipt? received;
    var reread = false;
    try {
      if (intent.action == PendingAction.block) {
        await repository.block(intent, _scope);
      } else {
        final match = await repository.swipe(intent, _scope);
        if (match != null) {
          received = EncounterReceipt(match, intent.profile);
        }
      }
      if (!_alive(epoch)) return null;
      if (_removed.add(intent.profile.id)) _completedProfiles++;
      _queue.removeWhere((p) => p.id == intent.profile.id);
      _pending = null;
      _uncertain = false;
      if (intent.action == PendingAction.block) {
        if (encounter?.profile.id == intent.profile.id) _encounter = null;
        _notice = 'blocked';
      } else {
        _choiceFeedback = DiscoveryChoiceFeedback(
          intent.action == PendingAction.like
              ? SwipeDecision.like
              : SwipeDecision.pass,
        );
        if (received != null) _encounter = received;
      }
    } on ApiFailure catch (e) {
      if (!_alive(epoch)) return null;
      if ([
        'discovery_candidate_not_found',
        'swipe_already_recorded',
        'match_blocked',
        'user_not_found',
      ].contains(e.code)) {
        _removed.add(intent.profile.id);
        _queue.removeWhere((p) => p.id == intent.profile.id);
        _pending = null;
        _uncertain = false;
        _notice = 'candidate_unavailable';
      } else {
        _error(e);
        _uncertain = [
          ApiFailureKind.network,
          ApiFailureKind.timeout,
          ApiFailureKind.server,
          ApiFailureKind.invalidResponse,
          ApiFailureKind.unavailable,
          ApiFailureKind.cancelled,
        ].contains(e.kind);
        if (e.kind == ApiFailureKind.discoveryNotReady) {
          _forgetStatus();
          reread = true;
        }
      }
    } finally {
      if (_alive(epoch)) {
        _sending = false;
        _notify();
        unawaited(_refreshPending());
      }
    }
    if (_alive(epoch)) {
      if (reread && retrySeconds == 0) {
        await refresh();
      } else if (pending == null && _queue.isEmpty && !exhausted) {
        unawaited(loadMore());
      }
    }
    return received;
  }

  @override
  void dispose() {
    _disposed = true;
    _active = false;
    _epoch++;
    _scope.cancel();
    _locationScope?.cancel();
    _expiryTimer?.cancel();
    _retryTimer.cancel();
    session.removeListener(_sessionChanged);
    _queue.clear();
    _seen.clear();
    _removed.clear();
    _pending = null;
    _encounter = null;
    _status = null;
    _choiceFeedback = null;
    super.dispose();
  }
}
