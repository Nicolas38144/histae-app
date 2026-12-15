import 'dart:async';

import '../features/auth/domain/authenticated_session.dart';
import '../features/discovery/application/discovery_controller.dart';
import '../features/discovery/application/discovery_visibility_controller.dart';
import '../features/matches/application/matches_controller.dart';
import '../features/profile/application/profile_controller.dart';
import 'session_repositories.dart';

/// Owns the tab controllers, never the session supplied by the app.
final class MainFlow {
  MainFlow(AuthenticatedSession session, SessionRepositories? provided)
    : repositories = provided ?? SessionRepositories(session),
      _ownsRepositories = provided == null {
    visibility = DiscoveryVisibilityController(session);
    profile = ProfileController(
      repositories.profile,
      drafts: repositories.drafts,
    );
    discovery = DiscoveryController(
      repositories.discovery,
      repositories.location,
    );
    matches = MatchesController(
      repositories.matches,
      realtime: repositories.realtime.channel(),
      drafts: repositories.drafts,
      onRemoved: discovery.forgetEncounter,
    );
    profile.addListener(_photoChanged);
    visibility.addListener(_visibilityChanged);
  }

  final SessionRepositories repositories;
  final bool _ownsRepositories;
  late final DiscoveryVisibilityController visibility;
  late final ProfileController profile;
  late final DiscoveryController discovery;
  late final MatchesController matches;
  int _revision = 0, _reload = 0;
  bool? _paused;
  bool _covered = false, _disposed = false;

  void _photoChanged() {
    if (profile.photoRevision == _revision) return;
    _revision = profile.photoRevision;
    matches.profilePhotoChanged();
  }

  void _visibilityChanged() {
    final previous = _paused;
    _paused = visibility.paused;
    if (previous == null || _paused == null || previous == _paused) return;
    discovery.deactivate();
    final revision = ++_reload;
    scheduleMicrotask(() {
      if (!_disposed && !_covered && revision == _reload) {
        unawaited(discovery.activate());
      }
    });
  }

  void setCovered(bool covered) {
    if (_covered == covered) return;
    _covered = covered;
    matches.setRealtimeEnabled(!covered);
    if (!covered) unawaited(discovery.activate());
  }

  void dispose() {
    _disposed = true;
    visibility.removeListener(_visibilityChanged);
    profile.removeListener(_photoChanged);
    matches.dispose();
    discovery.dispose();
    visibility.dispose();
    profile.dispose();
    if (_ownsRepositories) repositories.dispose();
  }
}
