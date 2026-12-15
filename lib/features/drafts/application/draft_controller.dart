import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/async/serial_executor.dart';
import '../../../core/diagnostics.dart';
import '../../auth/domain/authenticated_session.dart';
import '../data/draft_snapshot.dart';
import '../data/draft_vault.dart';
import '../data/saved_answer_draft.dart';
import 'message_outbox.dart';

/// Stores drafts and unconfirmed sends, scoped to a verified account and API origin.
class DraftController extends ChangeNotifier {
  DraftController(this.session, this.vault) {
    session.addListener(_sessionChanged);
    _sessionChanged();
  }

  final SessionReader session;
  final DraftVault vault;
  final _queue = SerialExecutor();
  late final outbox = MessageOutbox(onChanged: _schedule);
  int _revision = 0, _savedRevision = -1;
  List<SavedAnswerDraft>? _answers;
  String? _owner;
  int _epoch = 0;
  bool _disposed = false;
  bool _loaded = false;
  bool get loaded => _loaded;
  bool _storageFailed = false;
  bool get storageFailed => _storageFailed;
  Timer? _debounce;
  Future<void> _ready = Future.value();

  Future<void> get ready => _ready;
  Map<String, String> get messages => outbox.visibleDrafts;
  List<SavedAnswerDraft>? get answers =>
      _answers == null ? null : List.unmodifiable(_answers!);

  bool _alive(int epoch) => !_disposed && _epoch == epoch;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    if (_disposed) return;
    if ((_owner != null &&
            !session.hasSession &&
            session.phase == SessionPhase.synchronizing) ||
        session.phase == SessionPhase.signedOut ||
        !session.hasSession && session.phase == SessionPhase.storageFailure) {
      _owner = null;
      final epoch = ++_epoch;
      _debounce?.cancel();
      outbox.clear();
      _savedRevision = -1;
      _answers = null;
      _loaded = false;
      _ready = _queue.run(() async {
        try {
          await vault.write(null);
          if (_alive(epoch)) _storageFailed = false;
        } catch (_) {
          diagnose(DiagnosticArea.storage);
          if (_alive(epoch)) _storageFailed = true;
        }
        if (_alive(epoch)) _notify();
      });
      _notify();
      return;
    }
    if (session.phase != SessionPhase.ready || session.identity == null) return;
    final owner = '${session.apiOrigin}|${session.identity!.userId}';
    if (_owner == owner && (loaded || !storageFailed)) return;
    _storageFailed = false;
    _owner = owner;
    final epoch = ++_epoch;
    _loaded = false;
    outbox.clear();
    _savedRevision = -1;
    _answers = null;
    _ready = _queue.run(() async {
      try {
        final raw = await vault.read();
        if (!_alive(epoch)) return;
        if (raw != null) {
          final value = DraftSnapshot.decode(raw);
          if (value.owner != owner) {
            await vault.write(null);
          } else {
            if (!_alive(epoch)) return;
            outbox.restore(value);
            for (final id in outbox.pendingIds) {
              outbox.quarantineMatch(id);
            }
            _savedRevision = _revision;
            _answers = value.answers;
          }
        }
        if (_alive(epoch)) _storageFailed = false;
      } catch (_) {
        diagnose(DiagnosticArea.storage);
        if (_alive(epoch)) _storageFailed = true;
      } finally {
        if (_alive(epoch)) {
          // Never replace an unreadable document with an empty snapshot.
          _loaded = !storageFailed;
          _notify();
        }
      }
    });
  }

  void setMessage(String id, String? text) {
    if (_disposed || _owner == null) return;
    if (loaded) {
      outbox.setDraft(id, text);
      return;
    }
    // A user edit arriving during restore must win over the checkpoint.
    final epoch = _epoch;
    final key = session.resourceKey;
    unawaited(
      ready.then((_) {
        if (_alive(epoch) &&
            loaded &&
            key == session.resourceKey &&
            session.phase == SessionPhase.ready) {
          outbox.setDraft(id, text);
        }
      }),
    );
  }

  void setAnswers(List<SavedAnswerDraft>? values) {
    if (!loaded || _owner == null) return;
    _answers = values == null ? null : List.of(values);
    _schedule();
  }

  void _schedule() {
    if (_disposed || !loaded || _owner == null) return;
    _revision++;
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(flush()),
    );
    _notify();
  }

  // Never truncate an old intent. Reject an oversized checkpoint before I/O.
  static const maxSnapshotBytes = 512 * 1024;
  static const maxDraftRunes = 2000;
  Future<bool> flush() {
    _debounce?.cancel();
    if (!loaded || _owner == null || _disposed) return Future.value(false);
    final epoch = _epoch;
    final revision = _revision;
    if (revision == _savedRevision && !storageFailed) return Future.value(true);
    final owner = _owner;
    if (owner == null) return Future.value(false);
    final snapshot = outbox.snapshot(owner, _answers);
    return _queue.run(() async {
      if (_epoch != epoch || _owner == null) return false;
      if (_savedRevision == revision && !storageFailed) return true;
      final value =
          snapshot.messages.isEmpty &&
              snapshot.pending.isEmpty &&
              snapshot.answers == null
          ? null
          : snapshot.encode();
      try {
        if (value != null &&
            (utf8.encode(value).length > maxSnapshotBytes ||
                snapshot.messages.values.any(
                  (text) => text.runes.length > maxDraftRunes,
                ))) {
          throw const FormatException();
        }
        await vault.write(value);
        if (_epoch != epoch || _owner == null) return false;
        _savedRevision = revision;
        _storageFailed = false;
        _notify();
        return true;
      } catch (_) {
        diagnose(DiagnosticArea.storage);
        if (_alive(epoch)) {
          _storageFailed = true;
          _notify();
        }
        return false;
      }
    });
  }

  @override
  void dispose() {
    // Ordinary app disposal preserves drafts; sign-out queues their removal.
    unawaited(flush());
    _disposed = true;
    outbox.clear();
    _debounce?.cancel();
    session.removeListener(_sessionChanged);
    super.dispose();
  }
}
