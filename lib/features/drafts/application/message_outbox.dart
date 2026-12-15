import '../../../core/network/api_failure.dart';
import '../../../core/network/request_cancellation.dart';
import '../data/draft_snapshot.dart';
import '../data/message_intent.dart';
import '../data/saved_answer_draft.dart';

/// Drafts and immutable send intentions are restored from the account's vault.
/// A pending message freezes its content and key until a definitive response.
class MessageOutbox {
  MessageOutbox({this.onChanged});
  final void Function()? onChanged;
  final _hidden = <String>{};
  final _deliveries = <String, RequestCancellation>{};

  /// One worker per conversation across the main and notification views.
  RequestCancellation? claim(String id, RequestCancellation owner) {
    if (_hidden.contains(id) ||
        _deliveries.containsKey(id) ||
        owner.isCancelled) {
      return null;
    }
    final scope = RequestCancellation.linked(owner);
    _deliveries[id] = scope;
    return scope;
  }

  bool sending(String? id) => _deliveries.containsKey(id);

  void release(String id, RequestCancellation scope) {
    if (identical(_deliveries[id], scope)) _deliveries.remove(id);
    scope.detach();
  }

  void quarantineMatch(String id) {
    if (_pending.containsKey(id) || _drafts.containsKey(id)) _hidden.add(id);
    _deliveries.remove(id)?.cancel();
  }

  void quarantine() {
    _hidden.addAll(matchIds);
    for (final scope in _deliveries.values) {
      scope.cancel();
    }
    _deliveries.clear();
  }

  void authorize(String id) => _hidden.remove(id);
  bool get requiresVerification => _hidden.isNotEmpty;

  DateTime? _lookupNotBefore;
  DateTime? get lookupNotBefore => _lookupNotBefore;
  void deferLookup(DateTime deadline) {
    if (_lookupNotBefore?.isBefore(deadline) == false) return;
    _lookupNotBefore = deadline;
    onChanged?.call();
  }

  DraftSnapshot snapshot(String owner, List<SavedAnswerDraft>? answers) =>
      DraftSnapshot(
        owner: owner,
        lookupNotBefore: _pending.isEmpty ? null : _lookupNotBefore,
        messages: _drafts,
        answers: answers,
        pending: _pending.values.expand((items) => items).toList(),
      );

  Map<String, String> get visibleDrafts => Map.unmodifiable({
    for (final e in _drafts.entries)
      if (!_hidden.contains(e.key)) e.key: e.value,
  });

  final _drafts = <String, String>{};
  final _pending = <String, List<MessageIntent>>{};
  final _failures = <String, ApiFailure>{};

  Iterable<String> get pendingIds => _pending.keys;
  Iterable<String> get matchIds => {..._drafts.keys, ..._pending.keys};

  MessageIntent? pendingFor(String? id) =>
      _hidden.contains(id) ? null : _pending[id]?.firstOrNull;

  List<MessageIntent> pendingMessages(String? id) => _hidden.contains(id)
      ? const []
      : List.unmodifiable(_pending[id] ?? const <MessageIntent>[]);

  ApiFailure? failureFor(String? id) =>
      _hidden.contains(id) ? null : _failures[id];

  String draftFor(String id) => _hidden.contains(id) ? '' : _drafts[id] ?? '';

  void setDraft(String id, String? text) {
    if (_hidden.contains(id)) return;
    if (text == null || text.isEmpty) {
      if (_drafts.remove(id) == null) return;
    } else {
      if (_drafts[id] == text) return;
      _drafts[id] = text;
    }
    onChanged?.call();
  }

  void restore(DraftSnapshot snapshot) {
    clear();
    _drafts.addAll(snapshot.messages);
    _lookupNotBefore = snapshot.lookupNotBefore;
    _restorePending(snapshot.pending);
  }

  static const maxPending = 128;
  bool prepare(String id, String text) {
    if (_hidden.contains(id) ||
        _pending.values.fold<int>(0, (n, items) => n + items.length) >=
            maxPending) {
      return false;
    }
    final intent = MessageIntent(id, text);
    (_pending[id] ??= []).add(intent);
    _drafts.remove(id);
    // Once submitted, a message must never return as a new sendable draft.
    onChanged?.call();
    return true;
  }

  void _restorePending(List<MessageIntent> values) {
    for (final intent in values) {
      final items = _pending[intent.matchId] ??= [];
      if (!items.any((item) => item.key == intent.key)) items.add(intent);
    }
  }

  void acknowledge(String id, MessageIntent intent) {
    if (!identical(pendingFor(id), intent)) return;
    _pending[id]!.removeAt(0);
    if (_pending[id]!.isEmpty) _pending.remove(id);
    _failures.remove(id);
    onChanged?.call();
  }

  void fail(String id, MessageIntent intent, ApiFailure error) {
    if (identical(pendingFor(id), intent)) _failures[id] = error;
  }

  void clearFailure(String id) => _failures.remove(id);

  void interrupt(String? id) {
    if (id == null || pendingFor(id) == null) return;
    _failures.putIfAbsent(id, () => const ApiFailure(ApiFailureKind.cancelled));
  }

  void forget(String id) {
    _hidden.remove(id);
    _deliveries.remove(id)?.cancel();
    final pending = _pending.remove(id);
    _failures.remove(id);
    if (_drafts.remove(id) != null || pending != null) onChanged?.call();
  }

  void clear() {
    quarantine();
    _lookupNotBefore = null;
    _hidden.clear();
    _drafts.clear();
    _pending.clear();
    _failures.clear();
  }
}
