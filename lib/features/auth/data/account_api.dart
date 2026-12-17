import '../../../core/l10n/api_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/json_fields.dart';
import '../../consents/domain/consent_state.dart';
import '../domain/auth_models.dart';
import '../domain/authenticated_session.dart';

/// Account reads use the renewable session. Terminal commands always use
/// the credential captured before the local closing marker was written.
final class AccountApi {
  AccountApi(this._session, this._api);
  final SessionApi _session;
  final ApiClient _api;

  Future<MobileIdentity> me({
    ApiLanguage? language,
    void Function(DateTime)? onServerDate,
  }) async => MobileIdentity.fromJson(
    await _session.request(
      'GET',
      '/api/auth/me',
      language: language,
      onServerDate: onServerDate,
      expectedStatus: 200,
      replay: ReplayPolicy.read,
    ),
  );

  Future<ConsentState> consents(
    ApiLanguage language, {
    List<ConsentDecision>? changes,
  }) async => ConsentState.fromJson(
    await _session.request(
      changes == null ? 'GET' : 'PUT',
      '/api/users/me/consents',
      language: language,
      expectedStatus: 200,
      replay: changes == null ? ReplayPolicy.read : ReplayPolicy.beforeHandler,
      body: changes == null
          ? null
          : {
              'consents': [
                for (final decision in changes)
                  {
                    'consent_type': decision.type.wireName,
                    'granted': decision.document != null,
                    if (decision.document case final shown?) ...{
                      'document_version': shown.requiredVersion,
                      'document_language': shown.documentLanguage.code,
                    },
                  },
              ],
            },
    ),
  );

  Future<ApiEventStream> events(
    String bearer,
    RequestCancellation owner,
    RequestCancellation session,
  ) => _api.openEvents(
    '/api/users/me/events',
    bearer: bearer,
    cancellation: owner,
    sessionScope: session,
  );

  Future<ApiDownload> export(
    String bearer,
    RequestCancellation owner,
    RequestCancellation session,
    String? id,
  ) => _api.openDownload(
    id == null
        ? '/api/users/me/data-export'
        : '/api/users/me/assisted-exports/${Uri.encodeComponent(id)}',
    bearer: bearer,
    cancellation: owner,
    sessionScope: session,
  );

  Future<String?> close(
    String action,
    String accessToken, {
    String? sessionId,
    String? confirmationToken,
  }) async {
    final result = await _api.requestJson(
      action == 'all' ? 'POST' : 'DELETE',
      action == 'erasure'
          ? '/api/users/me'
          : action == 'all'
          ? '/api/auth/logout-all'
          : '/api/auth/sessions/$sessionId',
      bearer: accessToken,
      expectedStatus: action == 'erasure'
          ? 202
          : action == 'all'
          ? 200
          : 204,
      body: action == 'erasure'
          ? {'confirmation_token': confirmationToken}
          : action == 'all'
          ? {'confirm': true}
          : null,
    );
    if (action == 'erasure') {
      final j = jsonObject(result);
      serverId(j, 'request_id');
      if (j['status'] != 'in_progress') {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      return 'erasure_accepted';
    } else if (action == 'all') {
      if (jsonField<int>(jsonObject(result), 'revoked_sessions') < 0) {
        throw const ApiFailure(ApiFailureKind.invalidResponse);
      }
      return 'logout_all_confirmed';
    }
    return null;
  }
}
