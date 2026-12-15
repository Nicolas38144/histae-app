import '../../../core/network/api_failure.dart';
import '../../../core/network/request_cancellation.dart';
import '../data/message_models.dart';

typedef HistoryPage = Future<MessagePage> Function(String? cursor);

/// Newest first. Only the server can replace history. A receipt that arrives
/// during the read is kept until the next authoritative snapshot.
final class ConversationHistory {
  final _items = <ChatMessage>[];
  String? _cursor;
  int _pages = 1;
  List<ChatMessage> get messages => List.unmodifiable(_items);
  String? get cursor => _cursor;

  void clear() {
    _items.clear();
    _cursor = null;
    _pages = 1;
  }

  void restartPagination() => _pages = 1;
  void confirmed(ChatMessage message) {
    if (!_items.any((item) => item.id == message.id)) _items.insert(0, message);
  }

  bool unreadIncoming(String id, String owner) =>
      _items.any((m) => m.id == id && m.senderId != owner && m.readAt == null);

  Future<void> refresh(
    HistoryPage fetch,
    RequestCancellation scope, {
    required bool recentOnly,
  }) async {
    final before = List.of(_items);
    final originalIds = before.map((m) => m.id).toSet();
    final result = <ChatMessage>[];
    final seen = <String>{}, cursors = <String>{};
    String? next;
    var pages = 0;
    while (pages < _pages) {
      final page = await fetch(next);
      if (scope.isCancelled) return;
      pages++;
      for (final message in page.items) {
        if (seen.add(message.id)) result.add(message);
      }
      next = page.cursor;
      if (next == null) break;
      if (!cursors.add(next)) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      // Replace the whole covered prefix, including any removed IDs. A gap
      // or changed ordering falls back to the full loaded window.
      if (recentOnly && pages == 1 && _pages > 1 && result.isNotEmpty) {
        final boundary = before.indexWhere((m) => m.id == result.last.id);
        if (boundary >= 0 &&
            before.skip(boundary + 1).every((m) => !seen.contains(m.id))) {
          result.addAll(before.skip(boundary + 1));
          next = _cursor;
          pages = _pages;
          break;
        }
      }
    }
    final confirmed = _items
        .where((m) => !originalIds.contains(m.id) && !seen.contains(m.id))
        .toList();
    _items
      ..clear()
      ..addAll(confirmed)
      ..addAll(result);
    _pages = pages;
    _cursor = next;
  }

  Future<void> older(HistoryPage fetch, RequestCancellation scope) async {
    final current = _cursor;
    if (current == null) return;
    final page = await fetch(current);
    if (scope.isCancelled || current != _cursor) return;
    if (page.cursor == current) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    final ids = _items.map((m) => m.id).toSet();
    _items.addAll(page.items.where((m) => ids.add(m.id)));
    _cursor = page.cursor;
    _pages++;
  }
}
