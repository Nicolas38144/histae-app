import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/api_failure.dart';
import 'package:histae_app/core/realtime/realtime_client.dart';
import 'package:histae_app/features/drafts/application/draft_controller.dart';
import 'package:histae_app/features/drafts/data/draft_vault.dart';
import 'package:histae_app/features/matches/application/match_delivery.dart';
import 'package:histae_app/features/matches/application/matches_controller.dart';
import 'package:histae_app/features/matches/data/matches_repository.dart';
import 'package:histae_app/features/messaging/application/message_delivery.dart';
import 'package:http/http.dart' as http;

import 'auth_fixture.dart';
import 'discovery_fixture.dart';

const testMatch = '55555555-5555-4555-8555-555555555555';
const secondMatch = '66666666-6666-4666-8666-666666666666';
const incomingId = '77777777-7777-4777-8777-777777777777';
const outgoingId = '88888888-8888-4888-8888-888888888888';

Map<String, dynamic> messageJson({
  String id = incomingId,
  String match = testMatch,
  String sender = candidateOne,
  String content = 'Et si on parlait de nos lectures ?',
  String? readAt,
}) => {
  'id': id,
  'match_id': match,
  'sender_id': sender,
  'content': content,
  'created_at': '2026-10-16T12:00:00.123456Z',
  'read_at': readAt,
};
Map<String, dynamic> publicMatchJson({
  String id = testMatch,
  String status = 'active',
  DateTime? expiresAt,
}) => {
  'id': id,
  'status': status,
  'created_at': '2026-10-16T10:00:00Z',
  'expires_at':
      (expiresAt ?? DateTime.now().toUtc().add(const Duration(hours: 12)))
          .toUtc()
          .toIso8601String(),
  'other_user': {...candidateJson(candidateOne), 'photo': null},
  'my_revealed': false,
  'photos_revealed': false,
  'my_continued': false,
  'unread_count': 1,
  'last_message': messageJson(match: id),
};
http.Response defaultMatchesResponse(http.Request r) => switch (r.url.path) {
  '/api/matches/me' => jsonResponse({
    'matches': [publicMatchJson()],
    'next_cursor': null,
  }),
  '/api/matches/$testMatch/messages' => jsonResponse({
    'messages': [messageJson()],
    'next_cursor': null,
  }),
  '/api/matches/$testMatch/messages/read' => jsonResponse({
    'updated_count': 1,
    'read_through_message_id': incomingId,
  }),
  '/api/users/me/events' => http.Response(
    'event: connected\ndata: {"server_time":"${DateTime.now().toUtc().toIso8601String()}"}\n\n',
    200,
    headers: {'content-type': 'text/event-stream'},
  ),
  _ => defaultDiscoveryResponse(r),
};

// Controller tests drive signals explicitly. Network/stream tests use the real
// RealtimeClient separately, with no production credentials or SMS.
class QuietRealtime extends RealtimeClient {
  QuietRealtime(super.session);
  @override
  void start() {
    startCount++;
  }

  int startCount = 0;
  @override
  void stop() {}
  void emit(MobileSignal signal) => onSignal?.call(signal);
}

MatchesController testMatches(
  MatchesRepository repository, {
  required RealtimeSubscription realtime,
  DateTime Function()? now,
  DraftController? drafts,
  void Function(String)? onRemoved,
}) {
  final store =
      drafts ?? DraftController(repository.session, MemoryDraftVault());
  if (drafts == null) addTearDown(store.dispose);
  final delivery = MessageDelivery(
    store,
    events: _SilentEvents(),
    lookup: (ids, scope) => lookupPending(repository, ids, scope),
    now: now,
  );
  addTearDown(delivery.dispose);
  return MatchesController(
    repository,
    delivery: delivery,
    realtime: realtime,
    now: now,
    onRemoved: onRemoved,
  );
}

class _SilentEvents implements RealtimeSubscription {
  @override
  void start() {}
  @override
  void stop() {}
  @override
  void dispose() {}
  @override
  void Function(MobileSignal)? onSignal;
  @override
  void Function(bool, ApiFailure?)? onState;
}
