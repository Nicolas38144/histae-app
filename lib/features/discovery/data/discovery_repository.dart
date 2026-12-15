import '../../../core/network/api_client.dart';
import '../../../core/network/json_fields.dart';
import '../../../core/network/read_snapshots.dart';
import '../../auth/domain/authenticated_session.dart';
import '../../profile/data/profile_repository.dart';
import 'discovery_models.dart';

abstract interface class DiscoveryRepository {
  factory DiscoveryRepository(SessionApi session, {ReadSnapshots? cache}) =
      ApiDiscoveryRepository;

  SessionApi get session;

  Future<DiscoveryStatus> status(
    RequestCancellation scope, {
    ReadPolicy profileDetailsPolicy = ReadPolicy.refresh,
  });

  Future<FeedPage> feed(String? cursor, RequestCancellation scope);

  Future<void> presence(
    double latitude,
    double longitude,
    RequestCancellation scope,
  );

  Future<ReceivedMatch?> swipe(PendingChoice intent, RequestCancellation scope);

  Future<void> block(PendingChoice intent, RequestCancellation scope);
}

final class ApiDiscoveryRepository implements DiscoveryRepository {
  ApiDiscoveryRepository(this.session, {ReadSnapshots? cache})
    : _reads = cache ?? ReadSnapshots();
  final ReadSnapshots _reads;
  late final _profile = ProfileRepository(session, cache: _reads);
  @override
  final SessionApi session;

  Future<Object?> _request(
    String method,
    String path,
    RequestCancellation scope, {
    Object? body,
    Map<String, String>? query,
    int status = 200,
    void Function(DateTime)? onServerDate,
  }) => _reads.mutate(
    path.startsWith('/api/users/me/blocks')
        ? {DataResource.blocks, DataResource.matches, DataResource.messages}
        : path == '/api/swipes'
        ? {DataResource.matches}
        : {},
    () => session.request(
      method,
      path,
      body: body,
      query: query,
      expectedStatus: status,
      replay: method == 'GET' ? ReplayPolicy.read : ReplayPolicy.beforeHandler,
      cancellation: scope,
      onServerDate: onServerDate,
    ),
  );

  @override
  Future<DiscoveryStatus> status(
    RequestCancellation scope, {
    ReadPolicy profileDetailsPolicy = ReadPolicy.refresh,
  }) async {
    DateTime? serverDate;
    final result = await _request(
      'GET',
      '/api/users/me/discovery-status',
      scope,
      onServerDate: (date) => serverDate = date,
    );
    final status = DiscoveryStatus.fromJson(result, serverDate: serverDate);
    if (status.requiredActions.contains(DiscoveryAction.profile)) return status;

    final missing = await Future.wait([
      _profile
          .profile(scope, policy: profileDetailsPolicy)
          .then(
            (profile) => profile?.bio?.trim().isNotEmpty == true
                ? null
                : DiscoveryAction.biography,
          ),
      _profile
          .selectedTraits(scope, policy: profileDetailsPolicy)
          .then((traits) => traits.isEmpty ? DiscoveryAction.traits : null),
      _profile
          .answers(scope, policy: profileDetailsPolicy)
          .then(
            (answers) =>
                answers.any((answer) => answer.answer.trim().isNotEmpty)
                ? null
                : DiscoveryAction.conversationStarters,
          ),
    ]);
    return status.withAdditionalActions(missing.nonNulls);
  }

  @override
  Future<FeedPage> feed(String? cursor, RequestCancellation scope) async =>
      FeedPage.fromJson(
        await _request(
          'GET',
          '/api/feed',
          scope,
          query: {'limit': '20', 'cursor': ?cursor},
        ),
      );

  @override
  Future<void> presence(
    double latitude,
    double longitude,
    RequestCancellation scope,
  ) async {
    await _request(
      'PATCH',
      '/api/users/me/presence',
      scope,
      body: {'latitude': latitude, 'longitude': longitude},
    );
  }

  @override
  Future<ReceivedMatch?> swipe(
    PendingChoice intent,
    RequestCancellation scope,
  ) async {
    final owner = session.identity?.userId;
    if (owner == null) invalidResponse();
    return ReceivedMatch.fromSwipeResponse(
      await _request(
        'POST',
        '/api/swipes',
        scope,
        body: {
          'target_user_id': intent.profile.id,
          'decision': intent.action.name,
        },
        status: 201,
      ),
      owner,
      intent,
    );
  }

  @override
  Future<void> block(PendingChoice intent, RequestCancellation scope) async {
    serverId({'id': intent.profile.id}, 'id');
    await _request(
      'POST',
      '/api/users/me/blocks/${intent.profile.id}',
      scope,
      status: 204,
    );
  }
}
