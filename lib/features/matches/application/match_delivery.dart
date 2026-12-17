import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../messaging/application/message_delivery.dart';
import '../data/match_models.dart';
import '../data/matches_repository.dart';

DeliveryGrant permissionFor(MatchesRepository repository, UserMatch match) {
  // Pending sends can outlive the displayed photo grant.
  final item = match.withoutSharedPhoto();
  return DeliveryGrant(
    item.id,
    item.lifecycle.allowsHistoryAt,
    item.lifecycle.allowsSendAt,
    (intent, scope) => repository.send(item, intent, scope),
  );
}

/// Missing is definitive only after the last page. Never return partial grants.
Future<List<DeliveryGrant>> lookupPending(
  MatchesRepository repository,
  Set<String> ids,
  RequestCancellation scope,
) async {
  final remaining = ids.toSet(), seen = <String>{};
  final result = <DeliveryGrant>[];
  String? cursor;
  do {
    final page = await repository.matches(scope, cursor: cursor);
    if (scope.isCancelled) throw const ApiFailure(ApiFailureKind.cancelled);
    for (final item in page.items) {
      if (remaining.remove(item.id)) {
        result.add(permissionFor(repository, item));
      }
    }
    cursor = page.cursor;
    if (cursor != null && !seen.add(cursor)) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
  } while (cursor != null && remaining.isNotEmpty);
  return result;
}
