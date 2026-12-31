import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/read_snapshots.dart';
import '../../../core/network/retry_after.dart';
import '../../auth/domain/authenticated_session.dart';
import '../data/privacy_models.dart';
import '../data/privacy_repository.dart';
import '../data/private_export_store.dart';

enum PrivacySection { sessions, blocks, rights, export, deletion }

class PrivacyController extends ChangeNotifier {
  PrivacyController(
    this.session, {
    PrivacyRepository? repository,
    PrivateExportStore? exportStore,
  }) : repository = repository ?? PrivacyRepository(session),
       exportStore = exportStore ?? PrivateExportStore() {
    if (!identical(this.repository.session, session)) {
      throw ArgumentError('Mismatched privacy session');
    }
    _key = session.resourceKey;
    session.addListener(_sessionChanged);
  }
  final PrivacyRepository repository;
  final PrivateExportStore exportStore;

  final AuthenticatedSession session;
  late String _key;
  bool _disposed = false, _active = true;
  int _epoch = 0;
  RequestCancellation _scope = RequestCancellation();
  late final RetryTicker _cooldown = RetryTicker(
    remaining: () => retrySeconds,
    onTick: () {
      if (!_disposed) notifyListeners();
    },
  );
  DateTime? _retryAt;
  PrivacySection? section;
  final _sessions = <MobileSession>[],
      _blocks = <BlockedPerson>[],
      _rights = <RightsRequest>[];
  final _sessionCursors = <String>{};
  final _blockCursors = <String>{};
  String? _blocksCursor;
  bool _pageFailed = false;
  bool get blockPageFailed => _pageFailed && hasMoreBlocks && failure != null;
  bool get hasMoreBlocks => _blocksCursor != null;
  bool get loadingMoreBlocks =>
      section == PrivacySection.blocks && loading && hasMoreBlocks;

  void _resetBlocks() {
    _pageFailed = false;
    _blocks.clear();
    _blocksCursor = null;
    _blockCursors.clear();
  }

  void _cancelBlockPage() {
    if (!loadingMoreBlocks) return;
    _epoch++;
    _scope.cancel();
    _scope = RequestCancellation();
    loading = false;
  }

  String? cursor, pendingRevoke, pendingUnblock, exportPath;
  RightsRequestIntent? _pendingRequest;
  RightsRequestIntent? get pendingRequest => _pendingRequest;
  DataRight? get pendingRight => _pendingRequest?.type;
  DataRight _draftRight = DataRight.rectification;
  String _draftDetails = '';
  int _requestDraftRevision = 0;
  DataRight get draftRight => _draftRight;
  String get draftDetails => _draftDetails;
  int get requestDraftRevision => _requestDraftRevision;

  void editRightDraft({required String details}) {
    if (!active || busy || _pendingRequest != null) return;
    _draftDetails = details;
    _notify();
  }

  void _clearRightDraft() {
    _draftRight = DataRight.rectification;
    _draftDetails = '';
    _requestDraftRevision++;
  }

  bool loading = false,
      busy = false,
      deleting = false,
      sharing = false,
      _sharePendingCleanup = false;
  ApiFailure? failure;
  String? notice;

  List<MobileSession> get sessions => List.unmodifiable(_sessions);

  List<BlockedPerson> get blocks => List.unmodifiable(_blocks);

  List<RightsRequest> get rights => List.unmodifiable(_rights);

  bool get accessible =>
      !_disposed &&
      session.hasSession &&
      [SessionPhase.ready, SessionPhase.needsConsents].contains(session.phase);

  bool get onboarded => accessible && session.phase == SessionPhase.ready;

  bool get active => accessible && _active;

  int get retrySeconds => retrySecondsUntil(_retryAt);

  bool _alive(int epoch) => active && epoch == _epoch;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    if (accessible && _key == session.resourceKey) return;
    _key = session.resourceKey;
    suspend(notify: false, forceClean: true);
    _sessions.clear();
    _sessionCursors.clear();
    _resetBlocks();
    _rights.clear();
    cursor = null;
    pendingRevoke = null;
    pendingUnblock = null;
    _pendingRequest = null;
    _clearRightDraft();
    failure = null;
    notice = null;
    _retryAt = null;
    _cooldown.cancel();
    _notify();
  }

  void _error(ApiFailure e) {
    failure = e;
    if (e.retryAt != null &&
        (_retryAt == null || e.retryAt!.isAfter(_retryAt!))) {
      _retryAt = e.retryAt;
    }
    if (retrySeconds > 0) {
      _cooldown.cancel();
      _cooldown.restart();
    }
    if (e.kind == ApiFailureKind.consentRequired) {
      unawaited(session.synchronize());
    }
  }

  Future<void> _cleanExport() async {
    final path = exportPath;
    exportPath = null;
    if (notice == 'export_ready') notice = null;
    if (path == null) return;
    try {
      await exportStore.clean(path: path);
    } catch (_) {
      if (!_disposed) {
        failure = const ApiFailure(
          ApiFailureKind.unavailable,
          code: 'export_cleanup',
        );
        _notify();
      }
    }
  }

  Future<void> start() async {
    await _cleanExport();
  }

  void suspend({bool notify = true, bool forceClean = false}) {
    _active = false;
    _epoch++;
    _scope.cancel();
    loading = false;
    busy = false;
    if (!sharing || forceClean) unawaited(_cleanExport());
    if (notify) _notify();
  }

  Future<void> resume() async {
    if (!accessible) return;
    final wasInactive = !_active;
    _active = true;
    _scope = RequestCancellation();
    if (_sharePendingCleanup && !sharing) {
      _sharePendingCleanup = false;
      await _cleanExport();
    }
    _notify();
    if (wasInactive &&
        section != null &&
        section != PrivacySection.export &&
        section != PrivacySection.deletion) {
      await load();
    }
  }

  Future<void> enter(
    PrivacySection value, {
    ReadPolicy policy = ReadPolicy.cached,
  }) async {
    if (section != value && !busy && !sharing) {
      _epoch++;
      _scope.cancel();
      _scope = RequestCancellation();
      loading = false;
      if (section == PrivacySection.export) await _cleanExport();
    }
    section = value;
    if (!active && accessible) {
      _active = true;
      _scope = RequestCancellation();
    }
    failure = null;
    notice = null;
    await load(policy: policy);
  }

  Future<void> clearExport() async {
    if (!busy && !sharing) {
      await _cleanExport();
      _notify();
    }
  }

  void leave(PrivacySection value) {
    if (section != value) return;
    section = null;
    _epoch++;
    _scope.cancel();
    _scope = RequestCancellation();
    loading = false;
    busy = false;
    if (value == PrivacySection.export) unawaited(_cleanExport());
  }

  Future<void> load({
    bool more = false,
    ReadPolicy policy = ReadPolicy.refresh,
  }) async {
    if (more && section == PrivacySection.sessions && cursor == null) return;
    if (section == PrivacySection.blocks) {
      if (!onboarded || (more && !hasMoreBlocks)) return;
      if (!more) _cancelBlockPage();
    }
    if (!active || loading || busy || retrySeconds > 0 || section == null) {
      return;
    }
    _pageFailed = false;
    if (section == PrivacySection.blocks && !more) _resetBlocks();
    if (![
      PrivacySection.sessions,
      PrivacySection.blocks,
      PrivacySection.rights,
    ].contains(section)) {
      _notify();
      return;
    }
    final epoch = _epoch, current = section;
    loading = true;
    failure = null;
    _notify();
    try {
      if (current == PrivacySection.sessions) {
        final result = <MobileSession>[],
            seen = <String>{},
            cursors = <String>{if (more) ..._sessionCursors};
        var next = more ? cursor : null;
        do {
          final page = await repository.sessions(
            _scope,
            cursor: next,
            policy: policy,
          );
          if (!_alive(epoch) || section != current) return;
          for (final item in page.items) {
            if (seen.add(item.id)) result.add(item);
          }
          next = page.cursor;
          if (next != null && !cursors.add(next)) {
            cursor = null;
            throw const ApiFailure(
              ApiFailureKind.invalidResponse,
              code: 'invalid_pagination',
            );
          }
        } while (!more &&
            pendingRevoke != null &&
            !seen.contains(pendingRevoke) &&
            next != null);
        if (!more) _sessions.clear();
        final ids = _sessions.map((s) => s.id).toSet();
        _sessions.addAll(result.where((s) => ids.add(s.id)));
        _sessionCursors
          ..clear()
          ..addAll(cursors);
        cursor = next;
        if (pendingRevoke != null &&
            (seen.contains(pendingRevoke) == false && next == null)) {
          pendingRevoke = null;
        }
      } else if (current == PrivacySection.blocks) {
        final page = await repository.blocks(
          _scope,
          cursor: _blocksCursor,
          policy: policy,
        );
        if (!_alive(epoch) || section != current) return;
        final next = page.cursor;
        if (next != null && !_blockCursors.add(next)) {
          throw const ApiFailure(
            ApiFailureKind.invalidResponse,
            code: 'invalid_pagination',
          );
        }
        final ids = _blocks.map((b) => b.id.toLowerCase()).toSet();
        _blocks.addAll(page.items.where((b) => ids.add(b.id.toLowerCase())));
        _blocksCursor = next;
        if (pendingUnblock != null &&
            next == null &&
            !_blocks.any((b) => b.id == pendingUnblock)) {
          pendingUnblock = null;
        }
      } else {
        final list = await repository.rights(_scope, policy: policy);
        if (!_alive(epoch) || section != current) return;
        _rights
          ..clear()
          ..addAll(list);
        if (pendingRight != null &&
            _rights.any((r) => r.type == pendingRight && r.open)) {
          _pendingRequest = null;
          _clearRightDraft();
        }
      }
    } on ApiFailure catch (e) {
      if (_alive(epoch)) {
        _error(e);
        _pageFailed = current == PrivacySection.blocks && more;
        if (current == PrivacySection.blocks &&
            (e.code == 'invalid_pagination' ||
                e.code == 'block_pagination_required')) {
          _blocksCursor = null;
        }
        if (e.code == 'invalid_cursor') {
          cursor = null;
          _sessions.clear();
        }
      }
    } finally {
      if (_alive(epoch)) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> revoke(MobileSession target) async {
    if (!active ||
        busy ||
        loading ||
        retrySeconds > 0 ||
        (pendingRevoke != null && pendingRevoke != target.id)) {
      return;
    }
    if (target.current) {
      await session.revokeCurrentSession(target.id);
      return;
    }
    pendingRevoke = target.id;
    await _change(() => repository.revoke(target.id, _scope), () {
      pendingRevoke = null;
    });
  }

  Future<void> unblock(String id) async {
    if (!onboarded ||
        !active ||
        busy ||
        (loading && !loadingMoreBlocks) ||
        retrySeconds > 0 ||
        (pendingUnblock != null && pendingUnblock != id)) {
      return;
    }
    _cancelBlockPage();
    _pageFailed = false;
    pendingUnblock = id;
    await _change(() => repository.block(id, false, _scope), () {
      pendingUnblock = null;
      _blocks.removeWhere((person) => person.id == id);
      notice = 'unblocked';
    });
  }

  Future<void> request(DataRight type, {String? details}) async {
    if (!active ||
        busy ||
        loading ||
        retrySeconds > 0 ||
        (pendingRight != null && pendingRight != type)) {
      return;
    }
    // An uncertain write always resumes its exact original payload.
    final intent = _pendingRequest ?? RightsRequestIntent(type, details);
    if (!intent.valid) {
      _error(
        const ApiFailure(
          ApiFailureKind.validation,
          code: 'invalid_data_request',
        ),
      );
      _notify();
      return;
    }
    if (_rights.any((r) => r.type == type && r.open)) {
      notice = 'request_open';
      _notify();
      return;
    }
    _pendingRequest = intent;
    await _change(
      () async {
        final result = await repository.requestRight(intent, _scope);
        if (result.type != type || result.details != intent.details) {
          throw const ApiFailure(ApiFailureKind.invalidResponse);
        }
      },
      () {
        _pendingRequest = null;
        _clearRightDraft();
        notice = 'request_received';
      },
    );
  }

  Future<void> _change(
    Future<void> Function() action,
    void Function() success,
  ) async {
    final epoch = _epoch;
    busy = true;
    failure = null;
    notice = null;
    _notify();
    ApiFailure? error;
    try {
      await action();
      if (_alive(epoch)) success();
    } on ApiFailure catch (e) {
      if (_alive(epoch)) {
        error = e;
        _error(e);
        if (e.code == 'invalid_data_request' && _pendingRequest != null) {
          _draftRight = _pendingRequest!.type;
          _draftDetails = _pendingRequest!.details ?? '';
          _pendingRequest = null;
          _requestDraftRevision++;
        }
        if (e.code == 'data_request_already_open') {
          _pendingRequest = null;
          _clearRightDraft();
          notice = 'request_open';
        }
        if (e.code == 'session_not_found') pendingRevoke = null;
      }
    } finally {
      if (_alive(epoch)) {
        busy = false;
        await load();
        if (_alive(epoch) && error != null) failure = error;
        _notify();
      }
    }
  }

  Future<void> downloadExport({String? assistedExportId}) async {
    if (!active || busy || loading || sharing || retrySeconds > 0) return;
    final epoch = _epoch, scope = _scope;
    busy = true;
    failure = null;
    notice = null;
    _notify();
    try {
      await _cleanExport();
      if (!_alive(epoch)) return;
      final stream = await session.openDataExport(
        scope,
        assistedExportId: assistedExportId,
      );
      final path = await exportStore.save(
        stream,
        scope,
        assisted: assistedExportId != null,
      );
      if (!_alive(epoch)) {
        await exportStore.clean(path: path);
        return;
      }
      exportPath = path;
      notice = 'export_ready';
    } on ApiFailure catch (e) {
      if (_alive(epoch)) _error(e);
    } finally {
      if (_alive(epoch)) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> shareExport(Future<void> Function(String path) share) async {
    final path = exportPath;
    if (!active || path == null || busy || sharing) return;
    sharing = true;
    _sharePendingCleanup = true;
    _notify();
    try {
      await share(path);
      if (accessible) notice = 'share_closed';
    } catch (_) {
      if (accessible) {
        _error(
          const ApiFailure(ApiFailureKind.unavailable, code: 'export_share'),
        );
      }
    } finally {
      sharing = false;
      if (_active || _disposed || !accessible) {
        _sharePendingCleanup = false;
        await _cleanExport();
      }
      _notify();
    }
  }

  Future<void> logoutEverywhere() async {
    if (!active || busy || loading || retrySeconds > 0) return;
    final epoch = _epoch;
    busy = true;
    failure = null;
    _notify();
    try {
      await session.logoutEverywhere();
    } on ApiFailure catch (e) {
      if (_alive(epoch)) _error(e);
    } finally {
      if (_alive(epoch)) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> erase() async {
    if (!active || deleting || busy || retrySeconds > 0) return;
    final epoch = _epoch;
    deleting = true;
    busy = true;
    failure = null;
    _notify();
    try {
      final ticket = await repository.deletionTicket(_scope);
      if (!_alive(epoch)) return;
      if (!ticket.expiresAt.isAfter(DateTime.now().toUtc())) {
        throw const ApiFailure(
          ApiFailureKind.expired,
          code: 'invalid_or_expired_deletion_token',
        );
      }
      await session.eraseAccount(ticket.value);
    } on ApiFailure catch (e) {
      if (_alive(epoch)) _error(e);
    } finally {
      if (!_disposed) {
        deleting = false;
        busy = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    suspend(notify: false, forceClean: true);
    _cooldown.cancel();
    session.removeListener(_sessionChanged);
    _sessions.clear();
    _sessionCursors.clear();
    _resetBlocks();
    _rights.clear();
    super.dispose();
  }
}
