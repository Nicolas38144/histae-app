import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/histae_button.dart';
import '../../profile/presentation/profile_panels.dart';
import '../../profile/presentation/profile_section.dart';
import '../data/device_location.dart';
import '../data/discovery_models.dart';
import 'discovery_strings.dart';

class DiscoveryReadinessIntro extends StatelessWidget {
  const DiscoveryReadinessIntro({super.key, required this.paused});
  final bool paused;

  @override
  Widget build(BuildContext context) => EditorialCard(
    title: paused
        ? AppStrings.of(context).messages.discoveryStatusSectionsTakeYourTime
        : AppStrings.of(context)
              .messages
              .discoveryStatusSectionsALittleAboutYouThenThe,
    body: paused
        ? AppStrings.of(context)
              .messages
              .discoveryStatusSectionsNewEncountersCanWaitYourMatches
        : AppStrings.of(context)
              .messages
              .discoveryStatusSectionsCompleteTheseStepsAtYourOwn,
  );
}

class DiscoveryReadinessCard extends StatelessWidget {
  const DiscoveryReadinessCard({
    super.key,
    required this.action,
    required this.onRepair,
    required this.sensitiveAllowed,
    required this.sexLocked,
    required this.locationExpired,
    this.feedback,
  });
  final DiscoveryAction action;
  final VoidCallback? onRepair;
  final bool sensitiveAllowed;
  final bool sexLocked;
  final bool locationExpired;
  final Widget? feedback;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final text = strings.messages;
    final summary = DiscoveryStrings(strings).actionBody(
      action,
      locationExpired: locationExpired,
      sensitiveAllowed: sensitiveAllowed,
      sexLocked: sexLocked,
    );
    final section = switch (action) {
      DiscoveryAction.profile ||
      DiscoveryAction.biography => ProfileSection.introduction.describe(
        text,
        createProfile: action == DiscoveryAction.profile,
      ),
      DiscoveryAction.conversationStarters => ProfileSection.answers.describe(
        text,
      ),
      DiscoveryAction.traits => ProfileSection.traits.describe(text),
      DiscoveryAction.photo => ProfileSection.photo.describe(text),
      DiscoveryAction.preferences => ProfileSection.preferences.describe(
        text,
        sensitiveAllowed: sensitiveAllowed,
      ),
      DiscoveryAction.sex => (
        title: text.discoveryStringsYourProfileSSex,
        action: !sensitiveAllowed
            ? text.profileSectionsChooseMyConsents
            : sexLocked
            ? text.discoveryRequestIdentityCorrection
            : text.discoveryEnterSex,
        icon: Icons.badge_outlined,
      ),
      DiscoveryAction.sensitiveConsent => (
        title: text.discoveryStringsSensitiveData,
        action: text.profileSectionsChooseMyConsents,
        icon: Icons.shield_outlined,
      ),
      DiscoveryAction.locationConsent => (
        title: text.discoveryStringsYourLocationChoice,
        action: text.profileSectionsChooseMyConsents,
        icon: Icons.location_on_outlined,
      ),
      DiscoveryAction.freshPresence => (
        title: locationExpired
            ? text.discoveryLocationExpiredTitle
            : text.discoveryLocationTitle,
        action: text.discoveryPageRefreshMyLocation,
        icon: Icons.location_on_outlined,
      ),
      DiscoveryAction.resumeDiscovery => (
        title: text.discoveryStringsYourProfileIsPaused,
        action: text.discoveryStatusSectionsResumeDiscovery,
        icon: Icons.pause_circle_outline_rounded,
      ),
    };
    return switch (action) {
      DiscoveryAction.profile ||
      DiscoveryAction.biography ||
      DiscoveryAction.conversationStarters => ProfilePanel(
        title: section.title,
        icon: section.icon,
        action: section.action,
        onPressed: onRepair,
        child: Text(summary),
      ),
      _ => ProfileDetailTile(
        title: section.title,
        icon: section.icon,
        summary: summary,
        action: section.action,
        onTap: onRepair,
        feedback: feedback,
      ),
    };
  }
}

class DiscoveryLocationFeedback extends StatelessWidget {
  const DiscoveryLocationFeedback({
    super.key,
    required this.issue,
    required this.failure,
    required this.retrySeconds,
    required this.locating,
    required this.onOpenSettings,
  });

  final LocationIssue? issue;
  final ApiFailure? failure;
  final int retrySeconds;
  final bool locating;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final copy = DiscoveryStrings(strings);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (locating)
          LinearProgressIndicator(
            semanticsLabel: strings.messages.discoveryLocationFinding,
          ),
        if (issue != null || failure != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                issue != null
                    ? copy.location(issue!)
                    : copy.locationUpdateFailure(failure!),
              ),
            ),
          ),
        if (retrySeconds > 0)
          Text(strings.messages.appStringsTryAgainInS(retrySeconds)),
        if (issue == LocationIssue.deniedForever ||
            issue == LocationIssue.disabled)
          HistaeButton.outlined(
            onPressed: onOpenSettings,
            child: Text(strings.messages.discoveryPageOpenSettings),
          ),
      ],
    );
  }
}

class DiscoveryPendingChoiceCard extends StatelessWidget {
  const DiscoveryPendingChoiceCard({
    super.key,
    required this.intent,
    required this.uncertain,
    required this.onResume,
  });
  final PendingChoice intent;
  final bool uncertain;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: HistaeTokens.panelPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.of(context).messages
                .discoveryStatusSectionsYourChoiceFor(intent.profile.firstname),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: HistaeTokens.textSpacing),
          Text(
            uncertain
                ? AppStrings.of(context)
                      .messages
                      .discoveryStatusSectionsTheResponseIsUnconfirmedYourChoice
                : AppStrings.of(context)
                      .messages
                      .discoveryStatusSectionsYourRequestIsAwaitingConfirmationNo,
          ),
          const SizedBox(height: HistaeTokens.labelSpacing),
          HistaeButton(
            onPressed: onResume,
            child: Text(
              DiscoveryStrings(AppStrings.of(context)).pending(intent.action),
            ),
          ),
        ],
      ),
    ),
  );
}
