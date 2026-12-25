import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/histae_button.dart';
import '../../../core/widgets/histae_scaffold.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../matches/data/match_models.dart';
import '../../matches/presentation/matches_strings.dart';
import '../application/continuation_controller.dart';
import 'continuation_action.dart';
import 'continuation_strings.dart';
import 'photo_reveal_panel.dart';

class ContinuationPage extends StatefulWidget {
  const ContinuationPage({
    super.key,
    required this.controller,
    required this.matchId,
    required this.onOpenProfile,
    this.catalog,
  });
  final ContinuationController controller;
  final String matchId;
  final VoidCallback onOpenProfile;
  final CatalogRepository? catalog;

  @override
  State<ContinuationPage> createState() => _ContinuationPageState();
}

class _ContinuationPageState extends State<ContinuationPage>
    with WidgetsBindingObserver {
  ContinuationController get c => widget.controller;
  late final _key = c.access.session.resourceKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  Future<void> _start() async {
    if (mounted && c.access.session.resourceKey == _key) await c.activate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_start());
    } else {
      c.suspend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.suspend(notify: false);
    super.dispose();
  }

  Future<void> _openCredits() =>
      openContinuationCredits(context, controller: c, catalog: widget.catalog);

  Future<void> _reveal() async {
    if (await confirmAction(
          context,
          AppStrings.of(context).messages.continuationPageRevealYourPhotos,
          AppStrings.of(context)
              .messages
              .continuationPageYourPhotoMayBecomeVisibleIn,
          action: AppStrings.of(context).messages.continuationPageGiveMyConsent,
        ) &&
        mounted) {
      await c.reveal();
    }
  }

  Future<void> _withdrawReveal() async {
    final text = AppStrings.of(context).messages;
    if (await confirmAction(
          context,
          text.photoRevealWithdrawTitle,
          text.photoRevealWithdrawBody,
          action: text.photoRevealWithdraw,
        ) &&
        mounted) {
      await c.withdrawReveal();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, c.access]),
    builder: (context, _) {
      final match = c.match;
      final m =
          c.accessible &&
              c.access.session.resourceKey == _key &&
              match?.id == widget.matchId &&
              match?.historyAllowed == true
          ? match
          : null;
      final strings = AppStrings.of(context);
      final theme = Theme.of(context);
      final titleStyle = theme.appBarTheme.titleTextStyle;
      final titleSize = MediaQuery.textScalerOf(context)
          .scale(titleStyle?.fontSize ?? 22);
      return HistaeScaffold(
        appBar: AppBar(
          toolbarHeight: math.max(
            theme.appBarTheme.toolbarHeight ?? kToolbarHeight,
            2 * titleSize * (titleStyle?.height ?? 1.3) + 8,
          ),
          title: Text(
            m == null
                ? strings.messages.continuationPageYourConversation
                : strings.messages.continuationPageYourConversationWith(
                    m.partner.firstname,
                  ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: HistaeTokens.pagePadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (m == null)
                  EditorialCard(
                    title: AppStrings.of(context)
                        .messages
                        .continuationPageThisMatchIsNoLongerAvailable,
                    body: AppStrings.of(context)
                        .messages
                        .continuationPageReturnToYourMatchesToCheck,
                  )
                else ...[
                  if (m.status != MatchStatus.active)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: HistaeTokens.textSpacing,
                      ),
                      child: Text(
                        MatchesStrings(strings).stateBody(m),
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (!c.continuing &&
                      (c.loading || c.busy || !c.access.verified))
                    LinearProgressIndicator(
                      semanticsLabel: AppStrings.of(context)
                          .messages
                          .continuationPageRefreshingMatch,
                    ),
                  if (c.failure case final error?)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        ContinuationStrings(AppStrings.of(context))
                            .failure(error),
                      ),
                    ),
                  if (c.notice == 'cost_changed')
                    Text(
                      AppStrings.of(context)
                          .messages
                          .continuationPageTheCostMustBeCheckedAnd,
                    ),
                  const SizedBox(height: 20),
                  PhotoRevealPanel(
                    controller: c,
                    onReveal: _reveal,
                    onWithdraw: _withdrawReveal,
                    onOpenProfile: widget.onOpenProfile,
                  ),
                  if (m.status == MatchStatus.awaitingContinuation) ...[
                    const EditorialDivider(),
                    Text(
                      AppStrings.of(context)
                          .messages
                          .continuationPageContinueThisConversation,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.of(context).messages
                          .continuationPageYouCanDecideUntilYouCan(
                            MatchesStrings(AppStrings.of(context))
                                .date(m.expiresAt),
                          ),
                    ),
                    if (c.myContinued && !c.continuing)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          AppStrings.of(context)
                              .messages
                              .continuationPageYourChoiceToContinueHasBeen,
                        ),
                      )
                    else ...[
                      if (c.pendingCost case final cost?)
                        Text(
                          AppStrings.of(context).messages
                              .continuationPageThisRequestStillNeedsConfirmationWith(
                                cost,
                              ),
                        ),
                      ContinuationAction(
                        key: ValueKey(m.id),
                        controller: c,
                        matchId: widget.matchId,
                        catalog: widget.catalog,
                        showFeedback: false,
                      ),
                    ],
                    HistaeButton.text(
                      onPressed: c.busy ? null : _openCredits,
                      child: Text(
                        AppStrings.of(context)
                            .messages
                            .continuationPageViewMyCredits,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppStrings.of(context)
                          .messages
                          .continuationPageEachPersonChoosesIndependentlyTheOther,
                    ),
                    if (c.retrySeconds > 0)
                      Text(
                        AppStrings.of(context).messages
                            .appStringsTryAgainInS(c.retrySeconds),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}
