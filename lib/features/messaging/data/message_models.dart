import '../../../core/network/json_fields.dart';

class ChatMessage {
  const ChatMessage(
    this.id,
    this.matchId,
    this.senderId,
    this.content,
    this.createdAt,
    this.readAt,
  );

  factory ChatMessage.fromJson(
    Object? value,
    String matchId,
    Set<String> members, {
    bool summary = false,
  }) {
    final j = jsonObject(value);
    final sender = serverId(j, 'sender_id');
    if (!members.contains(sender) ||
        (!summary && serverId(j, 'match_id') != matchId)) {
      invalidResponse();
    }
    return ChatMessage(
      serverId(j, 'id'),
      matchId,
      sender,
      jsonString(j, 'content'),
      wireTime(j['created_at']),
      j['read_at'] == null ? null : wireTime(j['read_at']),
    );
  }
  final String id, matchId, senderId, content;
  final DateTime createdAt;
  final DateTime? readAt;
}

class MessagePage {
  MessagePage(List<ChatMessage> items, this.cursor)
    : items = List.unmodifiable(items);
  final List<ChatMessage> items;
  final String? cursor;
}
