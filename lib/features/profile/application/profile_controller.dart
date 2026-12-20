import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/media/private_photo_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/read_snapshots.dart';
import '../../../core/network/retry_after.dart';
import '../../auth/domain/authenticated_session.dart';
import '../../consents/domain/consent_state.dart';
import '../../drafts/application/draft_controller.dart';
import '../data/profile_models.dart';
import '../data/profile_repository.dart';
import 'profile_feed_preview.dart';
import 'profile_photos.dart';

class ProfileController extends ChangeNotifier {
  ProfileController(this.repository, {this.drafts, this.photoBudget}) {
    _key = session.resourceKey;
    _localeRevision = session.localizationRevision;
    session.addListener(_sessionChanged);
  }
  final ProfileRepository repository;
  final DraftController? drafts;
  static const ownerPreviewPhotoKey = 'owner-preview';
  static const ownerPreviewPhotoWidth = 640;
  final PrivatePhotoBudget? photoBudget;
  late final _photos = ProfilePhotos(session.photoUrls, photoBudget);
  PrivatePhotoCache get ownerPreviewPhotos => _photos.cache;

  SessionApi get session => repository.session;
  OwnerProfile? _profile;
  OwnerProfile? get profile => _profile;
  Preferences? _preferences;
  Preferences? get preferences => _preferences;
  List<ProfileTrait> _traits = [], _selectedTraits = [];
  List<ProfileQuestion> _questions = [];
  List<ProfileAnswer> _answers = [];
  final _errors = <String, ApiFailure>{};
  bool _loading = false;
  bool get loading => _loading;
  bool _saving = false;
  bool get saving => _saving;
  bool _uncertain = false;
  bool get uncertain => _uncertain;
  bool _disposed = false;
  int _generation = 0, _readRevision = 0;
  late int _localeRevision;
  bool _languageDirty = false;
  late String _key;
  RequestCancellation _scope = RequestCancellation();
  late final RetryTicker _timer = RetryTicker(
    remaining: () => retrySeconds,
    onTick: () {
      if (!_disposed) notifyListeners();
    },
  );
  int get photoRevision => _photos.revision;
  int _discoveryDetailsRevision = 0;
  int get discoveryDetailsRevision => _discoveryDetailsRevision;
  bool _discoveryDetailsConfirmed = false;
  bool get discoveryDetailsConfirmed => _discoveryDetailsConfirmed;
  PhotoIntent? get photoIntent => _photos.intent;
  DateTime? get photoReadAt => _photos.readAt;
  @visibleForTesting
  set photoReadAt(DateTime? value) => _photos.readAt = value;

  bool get sensitiveAllowed =>
      session.consents?.consents.any(
        (c) => c.type == ConsentType.sensitive && c.current,
      ) ??
      false;

  List<ProfileTrait> get traits => List.unmodifiable(_traits);

  List<ProfileTrait> get selectedTraits => List.unmodifiable(_selectedTraits);

  List<ProfileQuestion> get questions => List.unmodifiable(_questions);

  List<ProfileAnswer> get answers => List.unmodifiable(_answers);

  Map<String, ApiFailure> get errors => Map.unmodifiable(_errors);

  bool get accessible =>
      !_disposed && session.hasSession && session.phase == SessionPhase.ready;

  bool get canWrite =>
      accessible && !saving && !loading && !uncertain && retrySeconds == 0;
  DateTime? _retryAt;
  DateTime? get retryAt => _retryAt;

  int get retrySeconds => retrySecondsUntil(retryAt);

  bool get hasFeedPreview =>
      accessible &&
      profile != null &&
      !['profile', 'answers', 'selectedTraits'].any(_errors.containsKey);

  ProfileFeedPreview? feedPreviewAt(DateTime now) => hasFeedPreview
      ? ProfileFeedPreview.fromProfile(
          profile: profile!,
          traits: _selectedTraits,
          answers: _answers,
          now: now,
        )
      : null;

  void _acceptProfile(OwnerProfile? value) {
    if (profile != null) {
      _photos.accept(profile?.photo, value?.photo, repository.profileReadAt);
    } else {
      _photos.readAt = repository.profileReadAt;
    }
    _profile = value;
  }

  void _notify() {
    if (_disposed) return;
    final photo = accessible ? profile?.photo : null;
    ownerPreviewPhotos.retainAuthorized({ownerPreviewPhotoKey: ?photo});
    notifyListeners();
  }

  void _sessionChanged() {
    if (_key == session.resourceKey && accessible) {
      if (_localeRevision != session.localizationRevision) {
        _localeRevision = session.localizationRevision;
        _readRevision++;
        _photos.invalidate();
        _scope.cancel();
        _scope = RequestCancellation();
        _loading = false;
        _languageDirty = true;
        if (!saving) unawaited(load());
      }
      return;
    }
    _key = session.resourceKey;
    _localeRevision = session.localizationRevision;
    _generation++;
    _photos.invalidate();
    _scope.cancel();
    _scope = RequestCancellation();
    _profile = null;
    _preferences = null;
    _traits = [];
    _selectedTraits = [];
    _questions = [];
    _answers = [];
    _photos.replace(null);
    _photos.readAt = null;
    _errors.clear();
    _loading = false;
    _saving = false;
    _uncertain = false;
    _retryAt = null;
    _timer.cancel();
    _notify();
  }

  void _cooldown(ApiFailure e) {
    if (e.retryAt != null &&
        (retryAt == null || e.retryAt!.isAfter(retryAt!))) {
      _retryAt = e.retryAt;
    }
    if (retrySeconds > 0) {
      _timer.cancel();
      _timer.restart();
    }
  }

  Future<void> ensureLoaded() => load(policy: ReadPolicy.cached);

  /// Renew an expired owner-photo URL without reloading answers or preferences.
  Future<void> refreshPhotoPreview() {
    if (!accessible || loading || saving || retrySeconds > 0) {
      return Future.value();
    }
    final generation = _generation,
        revision = _readRevision,
        photo = photoRevision;
    final scope = _scope;
    return _photos.renew(() async {
      try {
        final value = await repository.profile(
          scope,
          policy: ReadPolicy.refresh,
        );
        if (!accessible ||
            generation != _generation ||
            revision != _readRevision ||
            photo != photoRevision ||
            saving ||
            scope.isCancelled) {
          return;
        }
        _acceptProfile(value);
        _notify();
      } on ApiFailure catch (error) {
        if (accessible &&
            generation == _generation &&
            revision == _readRevision &&
            photo == photoRevision &&
            !scope.isCancelled) {
          _cooldown(error);
          if (error.kind == ApiFailureKind.consentRequired) {
            unawaited(session.synchronize());
          }
        }
        rethrow;
      }
    });
  }

  Future<void> refreshDiscoveryDetails() => _load(discoveryDetailsOnly: true);

  Future<void> load({ReadPolicy policy = ReadPolicy.refresh}) =>
      _load(policy: policy);

  Future<void> _load({
    ReadPolicy policy = ReadPolicy.refresh,
    bool discoveryDetailsOnly = false,
  }) async {
    if (_disposed || !accessible || loading || saving || retrySeconds > 0) {
      return;
    }
    _languageDirty = false;
    final generation = _generation;
    final readRevision = ++_readRevision;
    final scope = _scope;
    _loading = true;
    _notify();
    Future<void> read<T>(
      String section,
      Future<T> Function() fetch,
      void Function(T) assign,
    ) async {
      try {
        final result = await fetch();
        if (_disposed ||
            generation != _generation ||
            readRevision != _readRevision ||
            scope.isCancelled) {
          return;
        }
        assign(result);
        _errors.remove(section);
      } on ApiFailure catch (e) {
        if (_disposed || generation != _generation) return;
        if (readRevision != _readRevision) return;
        _errors[section] = e;
        _cooldown(e);
        if (e.kind == ApiFailureKind.consentRequired) {
          unawaited(session.synchronize());
        }
      }
    }

    await Future.wait([
      read(
        'profile',
        () => repository.profile(scope, policy: policy),
        _acceptProfile,
      ),
      if (!discoveryDetailsOnly) ...[
        read(
          'preferences',
          () => repository.preferences(scope, policy: policy),
          (p) => _preferences = p,
        ),
        read(
          'traits',
          () => repository.traits(scope, policy: policy),
          (v) => _traits = v,
        ),
        read(
          'questions',
          () => repository.questions(scope, policy: policy),
          (v) => _questions = v,
        ),
      ],
      read(
        'selectedTraits',
        () => repository.selectedTraits(scope, policy: policy),
        (v) => _selectedTraits = v,
      ),
      read(
        'answers',
        () => repository.answers(scope, policy: policy),
        (v) => _answers = v,
      ),
    ]);
    if (_disposed || generation != _generation) return;
    if (readRevision != _readRevision) return;
    _loading = false;
    if (_errors.isEmpty) _uncertain = false;
    _notify();
  }

  String questionPrompt(String id, String fallback) {
    for (final question in _questions) {
      if (question.id == id) return question.prompt;
    }
    return fallback;
  }

  Future<void> saveBiography(String? bio) => mutate(
    () => repository.saveBiography(bio),
    confirmsDiscoveryDetails: () =>
        !_errors.containsKey('profile') && profile?.bio == bio?.trim(),
  );

  Future<void> setInitialSex(String sex) async {
    if (!sensitiveAllowed ||
        profile?.sexLocked != false ||
        profile?.sex != null) {
      throw const ApiFailure(
        ApiFailureKind.conflict,
        code: 'profile_identity_locked',
      );
    }
    try {
      await mutate(
        () => repository.setInitialSex(sex),
        confirmsDiscoveryDetails: () =>
            !_errors.containsKey('profile') &&
            profile?.sex == sex &&
            profile?.sexLocked == true,
      );
    } on ApiFailure catch (error) {
      if (error.code == 'profile_identity_locked') await load();
      rethrow;
    }
  }

  Future<void> saveIdentity(ProfileDraft draft) async {
    final current = profile;
    if (current != null && !draft.preservesIdentityOf(current)) {
      throw const ApiFailure(
        ApiFailureKind.conflict,
        code: 'profile_identity_locked',
      );
    }
    await mutate(
      () => current == null
          ? repository.saveProfile(draft)
          : repository.saveBiography(draft.bio),
      confirmsDiscoveryDetails: () =>
          !_errors.containsKey('profile') && profile?.bio == draft.bio?.trim(),
    );
  }

  Future<void> savePreferences(Preferences preferences) =>
      mutate(() => repository.savePreferences(preferences));

  Future<void> setTrait(String id, bool selected) => mutate(
    () => repository.setTrait(id, selected),
    confirmsDiscoveryDetails: () =>
        !_errors.containsKey('selectedTraits') &&
        _selectedTraits.any((trait) => trait.id == id) == selected,
  );

  Future<void> saveAnswers(List<AnswerDraft> drafts) => mutate(
    () => repository.saveAnswers(drafts),
    confirmsDiscoveryDetails: () =>
        !_errors.containsKey('answers') &&
        _answers.any((answer) => answer.answer.trim().isNotEmpty) ==
            drafts.isNotEmpty,
  );

  Future<void> removePhoto() async {
    await mutate(
      repository.removePhoto,
      photo: true,
      confirmsDiscoveryDetails: () =>
          !_errors.containsKey('profile') && profile?.photo == null,
    );
    setPhoto(null);
  }

  Future<void> mutate(
    Future<void> Function() action, {
    bool photo = false,
    bool Function()? confirmsDiscoveryDetails,
  }) async {
    if (!canWrite) throw const ApiFailure(ApiFailureKind.conflict);
    final generation = _generation;
    if (photo) {
      _readRevision++;
      _photos.invalidate();
    }
    _saving = true;
    _notify();
    var saved = false;
    try {
      await action();
      if (_disposed || generation != _generation || !accessible) {
        throw const ApiFailure(ApiFailureKind.cancelled);
      }
      if (photo) {
        _photos.replace(null);
        _profile = null;
        _photos.readAt = null;
      }
      saved = true;
    } on ApiFailure catch (e) {
      if (!_disposed && generation == _generation) {
        _cooldown(e);
        _uncertain = [
          ApiFailureKind.network,
          ApiFailureKind.timeout,
          ApiFailureKind.server,
          ApiFailureKind.invalidResponse,
          ApiFailureKind.unavailable,
        ].contains(e.kind);
        if (photo &&
            (e.code == 'idempotency_key_consumed' ||
                e.code == 'idempotency_key_conflict' ||
                e.kind == ApiFailureKind.expired)) {
          _photos.replace(null);
          _uncertain = true;
        }
        if (e.kind == ApiFailureKind.consentRequired) {
          unawaited(session.synchronize());
        }
      }
      rethrow;
    } finally {
      if (!_disposed && generation == _generation) {
        _saving = false;
        if (photo && saved) _photos.changed();
        _notify();
        if (_languageDirty) {
          _localeRevision = session.localizationRevision;
        }
        if (saved || _languageDirty) await load();
        if (confirmsDiscoveryDetails != null &&
            !_disposed &&
            generation == _generation) {
          _discoveryDetailsConfirmed = saved && confirmsDiscoveryDetails();
          _discoveryDetailsRevision++;
          _notify();
        }
        if (photo && !saved && uncertain && generation == _generation) {
          try {
            await refreshPhotoPreview();
          } on ApiFailure {
            // Explicit recovery remains available if this check fails.
          }
        }
      }
    }
  }

  Future<void> upload() async {
    final intent = photoIntent;
    if (intent == null) throw const ApiFailure(ApiFailureKind.validation);
    // Explicit resume with the identical intent is allowed after an uncertain
    // upload, even before a full read succeeds. No new key is generated here.
    if (uncertain && accessible && !saving && !loading && retrySeconds == 0) {
      _uncertain = false;
    }
    await mutate(
      () => repository.upload(intent),
      photo: true,
      confirmsDiscoveryDetails: () =>
          !_errors.containsKey('profile') && profile?.photo != null,
    );
  }

  void setPhoto(List<int>? bytes) {
    _photos.replace(bytes);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _photos.dispose();
    _generation++;
    _scope.cancel();
    _timer.cancel();
    session.removeListener(_sessionChanged);
    _profile = null;
    _preferences = null;
    _traits = [];
    _selectedTraits = [];
    _questions = [];
    _answers = [];
    super.dispose();
  }
}
