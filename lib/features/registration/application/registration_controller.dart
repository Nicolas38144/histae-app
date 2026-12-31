import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/diagnostics.dart';
import '../../../core/l10n/api_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/retry_after.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../../consents/data/legal_repository.dart';
import '../../consents/domain/consent_state.dart';
import '../../profile/data/profile_repository.dart';
import 'registration_draft.dart';

enum RegistrationStep { profile, preferences, consents, phone }

/// Coordinates the draft and authenticated writes; widgets never call the API.
class RegistrationController extends ChangeNotifier {
  RegistrationController(this.session, {ProfileRepository? profiles})
    : _profiles = profiles ?? ProfileRepository(session),
      _legal = LegalRepository(session) {
    _language = session.language;
    session.addListener(_sessionChanged);
  }
  final SessionController session;
  final ProfileRepository _profiles;
  final LegalRepository _legal;
  final draft = RegistrationDraft();
  RegistrationStep step = RegistrationStep.profile;
  List<PublicConsent> documents = const [];
  final _choices = <ConsentType, bool>{};
  ApiFailure? failure;
  bool loadingDocuments = false;
  bool saving = false;
  bool verified = false;
  bool existingAccount = false;
  bool completed = false;
  bool _disposed = false;
  bool _consentsSaved = false;
  bool _profileStarted = false;
  bool _profileSaved = false;
  bool _preferencesSaved = false;
  bool _documentsAvailable = false;
  DateTime? _retryAt;
  String? _owner;
  late ApiLanguage _language;
  RequestCancellation _scope = RequestCancellation();
  late final RetryTicker _retryTimer = RetryTicker(
    remaining: () => retrySeconds,
    onTick: _notify,
  );

  int get retrySeconds {
    final own = retrySecondsUntil(_retryAt);
    return own > session.retrySeconds ? own : session.retrySeconds;
  }

  void _fail(ApiFailure error) {
    failure = error;
    if (error.retryAt case final deadline?) {
      if (_retryAt == null || deadline.isAfter(_retryAt!)) _retryAt = deadline;
    }
    _retryTimer.cancel();
    if (retrySeconds > 0) _retryTimer.restart();
  }

  bool choice(ConsentType type) => _choices[type] ?? false;
  // The profile step requires a selection, but a later refusal erases it.
  bool get _validDraft =>
      draft.profile.validate(DateTime.now()) == null &&
      (!draft.hasPreferences || draft.preferences.validate() == null);
  bool get _sensitive => choice(ConsentType.sensitive);
  bool get needsSex =>
      _sensitive &&
      draft.profile.sex == null &&
      !_profileStarted &&
      !_profileSaved;
  bool get canVerify => canContinueFromConsents && !needsSex;
  bool get canContinueFromConsents =>
      _validDraft &&
      retrySeconds == 0 &&
      documents.length == ConsentType.values.length &&
      _documentsAvailable &&
      !loadingDocuments &&
      choice(ConsentType.terms) &&
      choice(ConsentType.privacy);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _sessionChanged() {
    if (_disposed || session.language == _language) return;
    _language = session.language;
    // A submitted intent keeps its displayed documents. saveConsents performs
    // the authoritative comparison before writing, including language changes.
    if (saving || _consentsSaved) return;
    _choices.clear();
    _documentsAvailable = false;
    documents = const [];
    if (step == RegistrationStep.phone || step == RegistrationStep.consents) {
      draft.clearSensitive();
      step = RegistrationStep.consents;
      unawaited(loadDocuments());
    } else if (loadingDocuments) {
      _scope.cancel();
      loadingDocuments = false;
    }
  }

  Future<void> next() async {
    if (saving) return;
    switch (step) {
      case RegistrationStep.profile:
        if (draft.profileError(DateTime.now()) != null) return;
        step = RegistrationStep.preferences;
      case RegistrationStep.preferences:
        if (!_validDraft) return;
        step = RegistrationStep.consents;
        if (!_documentsAvailable && !loadingDocuments && retrySeconds == 0) {
          await loadDocuments();
          return;
        }
      case RegistrationStep.consents:
        if (!canContinueFromConsents) return;
        if (needsSex) {
          step = RegistrationStep.profile;
          break;
        }
        if (!_sensitive) draft.clearSensitive();
        step = RegistrationStep.phone;
        failure = null;
      case RegistrationStep.phone:
        return;
    }
    _notify();
  }

  // A renewed consent review may require re-entering discarded draft fields.
  // Never edit identity once a profile write may have reached the server.
  bool get canGoBack =>
      !saving &&
      step != RegistrationStep.profile &&
      (!verified ||
          (step != RegistrationStep.phone &&
              !_profileStarted &&
              !_profileSaved));

  void back() {
    if (!canGoBack) return;
    step = RegistrationStep.values[step.index - 1];
    if (step == RegistrationStep.consents) failure = null;
    _notify();
  }

  void setChoice(ConsentType type, bool value) {
    if (saving || loadingDocuments || !_documentsAvailable) return;
    _choices[type] = value;
    if (type == ConsentType.sensitive && !value) draft.clearSensitive();
    _consentsSaved = false;
    failure = null;
    _notify();
  }

  Future<void> loadDocuments() async {
    if (_disposed || retrySeconds > 0) return;
    _scope.cancel();
    final scope = _scope = RequestCancellation();
    loadingDocuments = true;
    _documentsAvailable = false;
    failure = null;
    _notify();
    try {
      final next = await _legal.loadCatalog(scope);
      if (_disposed || scope.isCancelled) return;
      final hadSensitiveConsent = _sensitive;
      _choices.removeWhere(
        (type, _) => !documents.any(
          (old) =>
              old.type == type &&
              old.sameDocument(next.firstWhere((d) => d.type == type)),
        ),
      );
      if (hadSensitiveConsent && !_sensitive) draft.clearSensitive();
      documents = next;
      _documentsAvailable = true;
    } on ApiFailure catch (error) {
      if (!_disposed && !scope.isCancelled) _fail(error);
    } finally {
      if (!_disposed && identical(scope, _scope)) {
        loadingDocuments = false;
        _notify();
      }
    }
  }

  Future<void> authenticate(TokenPair tokens) async {
    if (session.hasSession) return;
    if (_disposed || saving || step != RegistrationStep.phone || !canVerify) {
      try {
        await session.repository.logout(tokens);
      } on ApiFailure catch (error) {
        diagnose(DiagnosticArea.session, error.kind);
      }
      return;
    }
    saving = true;
    failure = null;
    _notify();
    try {
      await session.establish(tokens);
      if (_disposed) return;
      verified = session.hasSession;
      await _startVerifiedRegistration();
    } on ApiFailure catch (error) {
      if (!_disposed) _fail(error);
    } finally {
      saving = false;
      _notify();
    }
  }

  Future<void> _startVerifiedRegistration() async {
    if (_disposed) return;
    final identity = session.identity;
    if (!session.hasSession || identity == null) {
      throw session.failure ?? const ApiFailure(ApiFailureKind.unauthenticated);
    }
    final changedOwner = _owner != null && _owner != identity.userId;
    _owner = identity.userId;
    if (changedOwner) {
      _consentsSaved = _profileStarted = _profileSaved = _preferencesSaved =
          false;
      _choices.clear();
      draft.clearSensitive();
    }
    if (identity.onboardingComplete) {
      existingAccount = true;
      return;
    }
    if (changedOwner) {
      step = RegistrationStep.consents;
      await loadDocuments();
      throw ConsentReview(ConsentType.values);
    }
    await _saveDraft();
  }

  Future<void> retrySave() async {
    if (_disposed ||
        saving ||
        !verified ||
        step != RegistrationStep.phone ||
        existingAccount ||
        !canVerify ||
        retrySeconds > 0) {
      return;
    }
    if (!session.hasSession) {
      verified = false;
      _consentsSaved = false;
      _notify();
      return;
    }
    saving = true;
    failure = null;
    _notify();
    try {
      if (session.phase == SessionPhase.unavailable) {
        await session.synchronize();
      }
      // A failed first sync can leave a session without an identified owner.
      if (_owner == null) {
        await _startVerifiedRegistration();
      } else {
        await _saveDraft();
      }
    } on ApiFailure catch (error) {
      if (!_disposed) _fail(error);
    } finally {
      saving = false;
      _notify();
    }
  }

  void _checkOwner() {
    if (_disposed ||
        _owner == null ||
        !session.hasSession ||
        session.identity?.userId != _owner) {
      throw const ApiFailure(ApiFailureKind.cancelled);
    }
  }

  Future<void> _saveDraft() async {
    _checkOwner();
    try {
      await _writeSteps();
    } on ApiFailure catch (error) {
      _checkOwner();
      if (error is! ConsentReview &&
          error.kind != ApiFailureKind.consentRequired &&
          !const {
            'legal_document_version_conflict',
            'required_consent_missing',
            'onboarding_incomplete',
            'consent_result_unknown',
          }.contains(error.code)) {
        rethrow;
      }
      final choicesWereSaved = _consentsSaved;
      step = RegistrationStep.consents;
      _consentsSaved = false;
      _documentsAvailable = false;
      if (error is ConsentReview) {
        _choices.removeWhere((type, _) => error.affected.contains(type));
      }
      if (error.code == 'consent_result_unknown') _choices.clear();
      await session.synchronize();
      _checkOwner();
      final state = session.consents;
      final unavailable =
          session.phase == SessionPhase.unavailable || state == null;
      if (unavailable) {
        _choices.clear();
        draft.clearSensitive();
        _preferencesSaved = false;
        throw session.failure ?? error;
      }
      if (choicesWereSaved) {
        // A previously committed authorization can have been withdrawn.
        _choices.removeWhere(
          (type, value) => value && !state.forType(type).current,
        );
      }
      await loadDocuments();
      _checkOwner();
      if (!_documentsAvailable || !_sensitive) {
        draft.clearSensitive();
        _preferencesSaved = false;
      }
      throw failure ?? error;
    }
  }

  Future<void> _writeSteps() async {
    if (!canVerify) throw const ApiFailure(ApiFailureKind.validation);
    if (!_consentsSaved) {
      await session.saveConsents({
        for (final document in documents)
          if (choice(document.type))
            document.type: true
          // Never turn an untouched registration checkbox into a withdrawal
          // when an existing account needs to renew its mandatory documents.
          else if (_choices[document.type] == false &&
              document.type.withdrawable &&
              session.consents?.forType(document.type).granted == true)
            document.type: false,
      }, documents);
      _checkOwner();
      _consentsSaved = true;
    }
    if (session.consents?.consents.every((c) => !choice(c.type) || c.current) !=
        true) {
      throw const ApiFailure(ApiFailureKind.consentRequired);
    }
    if (!_sensitive) draft.clearSensitive();
    final intended = draft.profile;
    if (!_profileSaved) {
      final current = await _profiles.profile(_scope);
      _checkOwner();
      if (current != null && !_profileStarted) {
        existingAccount = true;
        return;
      }
      final matches =
          current != null &&
          current.firstname == intended.firstname.trim() &&
          current.birthdate == intended.birthdate &&
          current.sex == intended.sex &&
          current.bio == intended.bio?.trim();
      if (!matches) {
        if (current != null) {
          // A previous write may have succeeded before consent changed.
          // Preserve the server-owned identity, including an erased sex.
          if (current.firstname != intended.firstname.trim() ||
              current.birthdate != intended.birthdate) {
            existingAccount = true;
            return;
          }
          if (_sensitive &&
              current.sexLocked == false &&
              current.sex == null &&
              intended.sex != null) {
            await _profiles.setInitialSex(intended.sex!);
            _checkOwner();
          }
          if (current.bio != intended.bio?.trim()) {
            await _profiles.saveBiography(intended.bio);
          }
        } else {
          // A lost response keeps identity locked until this authoritative read.
          _profileStarted = false;
          if (needsSex) {
            step = RegistrationStep.profile;
            return;
          }
          _profileStarted = true;
          try {
            await _profiles.saveProfile(intended);
          } on ApiFailure catch (error) {
            final status = error.statusCode;
            if (status != null &&
                status >= 400 &&
                status < 500 &&
                status != 408) {
              _profileStarted = false;
            }
            rethrow;
          }
        }
      }
      _checkOwner();
      _profileSaved = true;
    }
    if (_sensitive && draft.hasPreferences && !_preferencesSaved) {
      final current = await _profiles.preferences(_scope);
      _checkOwner();
      final intended = draft.preferences;
      final matches =
          current != null &&
          current.minAge == intended.minAge &&
          current.maxAge == intended.maxAge &&
          current.distance == intended.distance &&
          current.lookingFor == intended.lookingFor;
      if (!matches) await _profiles.savePreferences(intended);
      _checkOwner();
      _preferencesSaved = true;
    }
    completed = true;
  }

  @override
  void dispose() {
    _disposed = true;
    _scope.cancel();
    _retryTimer.cancel();
    session.removeListener(_sessionChanged);
    super.dispose();
  }
}
