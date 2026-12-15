import '../core/media/private_photo_cache.dart';
import '../core/network/read_snapshots.dart';
import '../core/realtime/realtime_hub.dart';
import '../features/auth/domain/authenticated_session.dart';
import '../features/discovery/data/device_location.dart';
import '../features/discovery/data/discovery_repository.dart';
import '../features/drafts/application/draft_controller.dart';
import '../features/drafts/data/draft_vault.dart';
import '../features/matches/application/match_delivery.dart';
import '../features/matches/data/matches_repository.dart';
import '../features/messaging/application/message_delivery.dart';
import '../features/notifications/data/device_repository.dart';
import '../features/privacy/data/privacy_repository.dart';
import '../features/profile/data/profile_repository.dart';

/// Composition root for private data. Repositories share resource invalidation,
/// while authentication remains responsible only for session authorization.
final class SessionRepositories {
  SessionRepositories(
    this.session, {
    DeviceRepository? devices,
    required DraftVault draftVault,
    LocationSource? location,
  }) {
    this.location = location ?? DeviceLocation();
    drafts = DraftController(session, draftVault);
    profile = ProfileRepository(session, cache: _reads);
    matches = MatchesRepository(session, cache: _reads);
    privacy = PrivacyRepository(session, cache: _reads);
    discovery = DiscoveryRepository(session, cache: _reads);
    this.devices = devices ?? DeviceRepository(session, cache: _reads);
    realtime = RealtimeHub(session);
    _key = _currentKey;
    _resources = session.resourceKey;
    session.addListener(_changed);
    delivery = MessageDelivery(
      drafts,
      events: realtime.channel(),
      lookup: (ids, scope) => lookupPending(matches, ids, scope),
    );
  }

  final AuthenticatedSession session;
  late final LocationSource location;
  final photos = PrivatePhotoBudget();
  late final _reads = ReadSnapshots(onRead: photos.remember);
  late final ProfileRepository profile;
  late final MatchesRepository matches;
  late final PrivacyRepository privacy;
  late final DiscoveryRepository discovery;
  late final DeviceRepository devices;
  late final RealtimeHub realtime;
  late final DraftController drafts;
  late final MessageDelivery delivery;
  late String _key, _resources;

  String get _currentKey =>
      '${session.resourceKey}:${session.localizationRevision}:${session.phase.name}';

  void _changed() {
    if (_key == _currentKey) return;
    _key = _currentKey;
    _reads.clear();
    devices.clearCache();
    if (_resources != session.resourceKey ||
        session.phase != SessionPhase.ready) {
      _resources = session.resourceKey;
      realtime.reset();
    }
  }

  void dispose() {
    delivery.dispose();
    drafts.dispose();
    session.removeListener(_changed);
    _reads.clear();
    devices.clearCache();
    realtime.dispose();
  }
}
