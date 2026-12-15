import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:histae_app/core/network/request_cancellation.dart';
import 'package:histae_app/features/messaging/application/conversation_history.dart';
import 'package:histae_app/features/messaging/data/message_models.dart';

void main() {
  ChatMessage message(String id) =>
      ChatMessage(id, 'match', 'sender', 'test', DateTime.utc(2026), null);
  MessagePage page(List<String> ids, [String? next]) =>
      MessagePage(ids.map(message).toList(), next);
  late ConversationHistory history;
  late RequestCancellation scope;
  setUp(() async {
    history = ConversationHistory();
    scope = RequestCancellation();
    await history.refresh(
      (_) async => page(['d', 'c'], 'first'),
      scope,
      recentOnly: false,
    );
    await history.older((_) async => page(['b', 'a'], 'second'), scope);
  });

  test('the covered prefix replaces removed messages and keeps a concurrent receipt', () async {
    final gate = Completer<MessagePage>();
    final loading = history.refresh(
      (_) => gate.future,
      scope,
      recentOnly: true,
    );
    history.confirmed(message('f'));
    gate.complete(page(['e', 'c', 'c'], 'new'));
    await loading;
    expect(history.messages.map((m) => m.id), ['f', 'e', 'c', 'b', 'a']);
    expect(history.cursor, 'second');
  });

  test('no overlap forces traversal and discards the old tail', () async {
    final reads = <String?>[];
    await history.refresh(
      (cursor) async {
        reads.add(cursor);
        return cursor == null ? page(['h', 'g'], 'next') : page(['f', 'e']);
      },
      scope,
      recentOnly: true,
    );
    expect(reads, [null, 'next']);
    expect(history.messages.map((m) => m.id), ['h', 'g', 'f', 'e']);
    expect(history.cursor, isNull);
  });

  test(
    'revocation while reading a second page cannot resurrect history',
    () async {
      final gate = Completer<MessagePage>(), started = Completer<void>();
      final loading = history.refresh(
        (cursor) async {
          if (cursor == null) return page(['d', 'c'], 'next');
          started.complete();
          return gate.future;
        },
        scope,
        recentOnly: false,
      );
      await started.future;
      scope.cancel();
      history.clear();
      gate.complete(page(['b', 'a']));
      await loading;
      expect(history.messages, isEmpty);
      expect(history.cursor, isNull);
    },
  );
}
