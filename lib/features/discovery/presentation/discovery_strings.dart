import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_failure.dart';
import '../data/device_location.dart';
import '../data/discovery_models.dart';

class DiscoveryStrings {
  const DiscoveryStrings(this.strings);
  final AppStrings strings;

  String failure(ApiFailure e) => switch (e.code) {
    'discovery_not_ready' =>
      strings
          .messages
          .discoveryStringsYourDiscoveryConditionsHaveChangedRefresh,
    'discovery_unavailable' =>
      strings.messages.discoveryStringsDiscoveryIsTemporarilyUnavailable,
    'invalid_cursor' =>
      strings.messages.discoveryStringsThisPageHasExpiredRefreshProfiles,
    'invalid_feed_query' || 'invalid_feed_request' =>
      strings.messages.discoveryStringsProfilesCannotBeLoadedRightNow,
    'swipe_already_recorded' =>
      strings.messages.discoveryStringsAChoiceIsAlreadyRecordedFor,
    'discovery_candidate_not_found' || 'match_blocked' =>
      strings.messages.discoveryStringsThisProfileIsNoLongerAvailable,
    _ => strings.failureMessage(e.kind),
  };

  String location(LocationIssue issue) => switch (issue) {
    LocationIssue.disabled =>
      strings.messages.discoveryStringsDeviceLocationIsDisabledEnableIt,
    LocationIssue.denied =>
      strings.messages.discoveryStringsLocationAccessWasDeniedYouCan,
    LocationIssue.deniedForever =>
      strings.messages.discoveryStringsAllowLocationAccessInYourDevice,
    LocationIssue.timeout =>
      strings.messages.discoveryStringsYourLocationWasNotFoundIn,
    LocationIssue.stale =>
      strings.messages.discoveryStringsThisLocationIsTooOldOr,
    LocationIssue.unavailable =>
      strings.messages.discoveryStringsYourLocationCannotBeObtainedRight,
    LocationIssue.cancelled =>
      strings.messages.discoveryStringsLocationWasInterruptedYouCanRequest,
  };

  String actionBody(
    DiscoveryAction action, {
    required bool locationExpired,
    required bool sensitiveAllowed,
    required bool sexLocked,
  }) => switch (action) {
    DiscoveryAction.photo => strings.messages.discoveryPhotoBody,
    DiscoveryAction.biography => strings.messages.discoveryBiographyBody,
    DiscoveryAction.traits => strings.messages.discoveryTraitsBody,
    DiscoveryAction.conversationStarters =>
      strings.messages.discoveryAnswersBody,
    DiscoveryAction.profile =>
      strings.messages.discoveryStringsAddYourFirstNameDateOf,
    DiscoveryAction.resumeDiscovery =>
      strings.messages.discoveryStringsYourProfileIsHiddenFromNew,
    DiscoveryAction.sex when sensitiveAllowed =>
      sexLocked
          ? strings.messages.discoveryIdentityCorrectionNeeded
          : strings.messages.discoveryInitialSexNeeded,
    DiscoveryAction.preferences =>
      strings.messages.discoveryStringsChooseThePeopleAgesAndDistance,
    DiscoveryAction.sex || DiscoveryAction.sensitiveConsent =>
      strings.messages.discoveryStringsUsingSexAndPreferencesRequiresYour,
    DiscoveryAction.locationConsent =>
      strings.messages.discoveryStringsDecideWhetherHistaeCanUseYour,
    DiscoveryAction.freshPresence =>
      locationExpired
          ? strings.messages.discoveryLocationExpiredBody
          : strings.messages.discoveryLocationMissingBody,
  };

  String notice(String? code) => switch (code) {
    'location_approximate' => strings.messages.discoveryLocationApproximateFix,
    'blocked' => strings.messages.discoveryStringsThisProfileIsBlockedYouCan,
    'candidate_unavailable' =>
      strings.messages.discoveryStringsThisProfileWasRemovedFromDiscovery,
    _ => '',
  };

  String locationUpdateFailure(ApiFailure error) {
    if (error.code == 'presence_update_limited') {
      return strings.messages.discoveryLocationUpdateLimited;
    }
    return switch (error.kind) {
      ApiFailureKind.timeout ||
      ApiFailureKind.network ||
      ApiFailureKind.server ||
      ApiFailureKind.unavailable =>
        strings.messages.discoveryLocationUpdateUnconfirmed,
      _ => failure(error),
    };
  }

  String distance(double km) =>
      strings.messages.discoveryApproximateDistance(strings.decimal(km));

  String pending(PendingAction action) => switch (action) {
    PendingAction.like => strings.messages.discoveryStringsResumeTheSameLike,
    PendingAction.pass => strings.messages.discoveryStringsResumeTheSamePass,
    PendingAction.block => strings.messages.discoveryStringsResumeBlocking,
  };
}
