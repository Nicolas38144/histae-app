import '../../../core/models/client_message.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/json_fields.dart';
import '../../../core/text/whitespace.dart';

String trimMessage(String value) => trimOuterWhitespace(value);

const messageCharacterLimit = 500;
const _queuedMessageApiCharacterLimit = 2000;

ClientMessage? validateMessage(String value) {
  final content = trimMessage(value);
  if (content.isEmpty) return ClientMessage.messageEmpty;
  if (content.runes.length > messageCharacterLimit) {
    return ClientMessage.messageTooLong;
  }
  return null;
}

final class MessageIntent {
  factory MessageIntent(String matchId, String content) {
    if (validateMessage(content) != null) invalidResponse();
    return MessageIntent._(matchId, trimMessage(content), newUuidV4());
  }
  MessageIntent._(this.matchId, this.content, this.key);
  factory MessageIntent.fromJson(Object? value) {
    final j = jsonObject(value);
    final content = jsonString(j, 'content');
    // Replay pre-update messages with their original content and operation key.
    if (content.runes.length > _queuedMessageApiCharacterLimit ||
        content != trimMessage(content)) {
      invalidResponse();
    }
    return MessageIntent._(
      serverId(j, 'match_id'),
      content,
      serverId(j, 'key'),
    );
  }
  Map<String, String> toJson() => {
    'match_id': matchId,
    'content': content,
    'key': key,
  };
  final String matchId, content, key;

  @override
  String toString() => 'MessageIntent(redacted)';
}
