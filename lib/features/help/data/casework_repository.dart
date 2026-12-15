import '../../../core/network/json_fields.dart';
import '../../../core/network/request_cancellation.dart';
import '../../auth/domain/authenticated_session.dart';
import 'casework_entry.dart';

enum CaseworkView { reports, support, receipt, thread }

class CaseworkRepository {
  const CaseworkRepository(
    this.session,
    this._scope,
    this.view,
    this.requestId,
  );
  final SessionApi session;
  final RequestCancellation _scope;
  final CaseworkView view;
  final String? requestId;

  String get _threadPath =>
      '/api/users/me/data-subject-requests/${Uri.encodeComponent(requestId!)}/messages';

  Future<Object?> _authenticated(
    String method,
    String path, {
    Object? body,
    int expected = 200,
    Map<String, String>? query,
    ReplayPolicy replay = ReplayPolicy.never,
  }) => session.request(
    method,
    path,
    body: body,
    query: query,
    expectedStatus: expected,
    replay: method == 'GET' ? ReplayPolicy.read : replay,
    cancellation: _scope,
  );

  Future<(List<CaseworkEntry>, String?, String?, String?)> load(
    String? cursor,
  ) async {
    if (view == CaseworkView.support && requestId != null) {
      final id = requestId!;
      serverId({'id': id}, 'id');
      final row = CaseworkEntry.fromJson(
        await _authenticated('GET', '/api/users/me/support-cases/$id'),
        isThread: false,
      );
      if (row.id != id) invalidResponse();
      return ([row], null, null, null);
    }
    final (path, key) = switch (view) {
      CaseworkView.reports => ('/api/users/me/reports', 'reports'),
      CaseworkView.support => ('/api/users/me/support-cases', 'cases'),
      CaseworkView.thread => (_threadPath, 'messages'),
      _ => throw StateError('This screen has no list'),
    };
    final page = jsonObject(
      await _authenticated(
        'GET',
        path,
        query: cursor != null ? {'before': cursor} : null,
      ),
    );
    final isThread = view == CaseworkView.thread;
    final rows = jsonField<List<Object?>>(
      page,
      key,
    ).map((row) => CaseworkEntry.fromJson(row, isThread: isThread)).toList();
    final before = page['next_cursor'] == null
        ? null
        : serverId(page, 'next_cursor');
    final initial = isThread ? optionalText(page, 'details') : null;
    final status = isThread ? jsonString(page, 'status') : null;
    return (rows, before, initial, status);
  }

  Future<({String id, DateTime expiresAt})?> assistedExport() async {
    final grant = await _authenticated(
      'GET',
      '/api/users/me/data-subject-requests/${Uri.encodeComponent(requestId!)}/assisted-export',
    );
    if (grant == null) return null;
    final document = jsonObject(grant);
    return (
      id: serverId(document, 'id'),
      expiresAt: wireTime(document['expires_at']),
    );
  }

  Future<void> send(String message, String category) async {
    // These POSTs may be replayed only on the access-token 401 emitted
    // by the API before it runs the write handler.
    if (view == CaseworkView.thread) {
      await _authenticated(
        'POST',
        _threadPath,
        body: {'message': message},
        expected: 204,
        replay: ReplayPolicy.beforeHandler,
      );
    } else {
      final created = jsonObject(
        await _authenticated(
          'POST',
          '/api/users/me/support-cases',
          body: {'category': category, 'message': message},
          expected: 201,
          replay: ReplayPolicy.beforeHandler,
        ),
      );
      serverId(created, 'id');
    }
  }

  Future<(String, DateTime)> issueReceipt() async {
    final answer = jsonObject(
      await _authenticated(
        'POST',
        '/api/users/me/erasure-receipt',
        replay: ReplayPolicy.beforeHandler,
      ),
    );
    final code = jsonString(answer, 'code');
    // A receipt encodes 32 bytes as unpadded base64url, with two zero
    // padding bits in the last character.
    if (!RegExp(r'^[A-Za-z0-9_-]{42}[AEIMQUYcgkosw048]$').hasMatch(code)) {
      invalidResponse();
    }
    final expiry = wireTime(answer['expires_at']);
    return (code, expiry);
  }
}
