import '../../auth/domain/authenticated_session.dart';
import '../data/notification_models.dart';
import '../data/push_vault.dart';

/// The tap may arrive before session restore. Only the matching account can
/// consume it, once, after a fresh session check and a durable deduplication.
final class NotificationOpens {
  final _opened = <String>[];
  List<String> get opened => List.unmodifiable(_opened);
  PushIntent? _pending;
  PushIntent? get pending => _pending;
  String? _owner;
  bool _checking = false;
  void discard() {
    _owner = null;
    _pending = null;
  }

  void clear() {
    discard();
    _opened.clear();
  }

  void restore(Iterable<String> values) {
    _opened
      ..clear()
      ..addAll(values.take(64));
    if (_opened.contains(_pending?.id)) discard();
  }

  bool receive(
    PushIntent intent,
    SessionReader session,
    PushRecord? saved, {
    required bool accessible,
    required bool enabled,
    required bool restoring,
  }) {
    if (_opened.contains(intent.id)) return false;
    if (_checking && _pending?.id == intent.id) return false;
    final savedOwner =
        saved?.origin == session.apiOrigin.toString() && saved?.optedIn == true
        ? saved?.owner
        : null;
    final owner =
        accessible && (enabled || savedOwner == session.identity!.userId)
        ? session.identity!.userId
        : restoring &&
              [
                SessionPhase.restoring,
                SessionPhase.synchronizing,
                SessionPhase.unavailable,
              ].contains(session.phase)
        ? savedOwner
        : null;

    if (owner == null) return false;
    _pending = intent;
    _owner = owner;
    return true;
  }

  Future<PushIntent?> consume(
    SessionApi session, {
    required bool Function() current,
    required Future<void> Function(List<String>) persist,
  }) async {
    final intent = _pending;
    bool valid() =>
        current() &&
        _owner == session.identity?.userId &&
        identical(intent, _pending);
    if (_checking ||
        intent == null ||
        !valid() ||
        _opened.contains(intent.id)) {
      return null;
    }
    _checking = true;
    try {
      if (!await session.synchronize() ||
          !valid() ||
          _opened.contains(intent.id)) {
        return null;
      }
      final next = [intent.id, ..._opened.take(63)];
      await persist(next);
      if (!current()) return null;
      final deliver = valid();
      restore(next);
      return deliver ? intent : null;
    } finally {
      if (identical(_pending, intent) && _opened.contains(intent.id)) discard();
      _checking = false;
    }
  }
}
