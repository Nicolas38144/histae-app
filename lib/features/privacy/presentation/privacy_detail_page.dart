import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:share_plus/share_plus.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/read_snapshots.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/histae_button.dart';
import '../../../core/widgets/histae_scaffold.dart';
import '../../help/presentation/casework_page.dart';
import '../application/privacy_controller.dart';
import '../data/privacy_models.dart';
import 'privacy_frame.dart';
import 'privacy_request_form.dart';
import 'privacy_strings.dart';

class PrivacyDetailPage extends StatefulWidget {
  const PrivacyDetailPage({
    super.key,
    required this.controller,
    required this.section,
    this.notificationFlow = false,
    this.initialRequestId,
    this.openInitialThread = false,
    this.assistedExportId,
  });
  final PrivacyController controller;
  final PrivacySection section;
  final bool notificationFlow;
  final String? initialRequestId;
  final bool openInitialThread;
  final String? assistedExportId;

  @override
  State<PrivacyDetailPage> createState() => _PrivacyDetailPageState();
}

class _PrivacyDetailPageState extends State<PrivacyDetailPage>
    with WidgetsBindingObserver {
  PrivacyController get c => widget.controller;
  final _confirmation = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.assistedExportId != null) {
      WidgetsBinding.instance.addObserver(this);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_enter()));
  }

  Future<void> _enter() async {
    if (!mounted) return;
    await c.enter(
      widget.section,
      policy: widget.notificationFlow ? ReadPolicy.refresh : ReadPolicy.cached,
    );
    if (!mounted ||
        !c.active ||
        c.failure != null ||
        !widget.openInitialThread) {
      return;
    }
    final request = c.rights
        .where((request) => request.id == widget.initialRequestId)
        .firstOrNull;
    if (request != null && _hasThread(request)) await _openThread(request);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(c.resume());
    } else {
      c.suspend();
    }
  }

  @override
  void dispose() {
    if (widget.assistedExportId != null) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _confirmation.dispose();
    super.dispose();
  }

  bool get enabled =>
      c.active && !c.busy && !c.loading && !c.sharing && c.retrySeconds == 0;

  Future<bool> _confirm(String title, String body, {String? action}) =>
      confirmAction(context, title, body, action: action);

  bool _hasThread(RightsRequest request) =>
      request.type != DataRight.restriction &&
      request.type != DataRight.objection;

  Future<void> _openThread(RightsRequest request) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (threadContext) => CaseworkPage(
          view: CaseworkView.thread,
          session: c.session,
          requestId: request.id,
          showExport:
              request.type == DataRight.access ||
              request.type == DataRight.portability,
          openExport: (grant) => unawaited(_openExport(threadContext, grant)),
        ),
      ),
    );
    if (mounted) await c.load();
  }

  Future<void> _openExport(BuildContext threadContext, String grant) async {
    final controller = PrivacyController(
      c.session,
      repository: c.repository,
      exportStore: c.exportStore,
    );
    try {
      await Navigator.of(threadContext).push(
        MaterialPageRoute<void>(
          builder: (_) => PrivacyDetailPage(
            controller: controller,
            section: PrivacySection.export,
            assistedExportId: grant,
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      if (!c.accessible) return const HistaeScaffold(body: SizedBox.shrink());
      final blocks = widget.section == PrivacySection.blocks
          ? c.blocks
          : const <BlockedPerson>[];
      final title = switch (widget.section) {
        PrivacySection.sessions => AppStrings.of(
          context,
        ).messages.privacyDetailPageMySessions,
        PrivacySection.blocks => AppStrings.of(
          context,
        ).messages.privacyDetailPageBlockedPeople,
        PrivacySection.rights => AppStrings.of(
          context,
        ).messages.privacyDetailPageMyDataRequests,
        PrivacySection.export => AppStrings.of(
          context,
        ).messages.privacyDetailPageExportMyData,
        PrivacySection.deletion => AppStrings.of(
          context,
        ).messages.privacyDetailPageDeleteMyAccount,
      };
      return PopScope(
        canPop: !c.deleting && !c.sharing,
        child: PrivacyFrame(
          title: title,
          itemCount:
              blocks.length +
              (widget.section == PrivacySection.blocks && c.hasMoreBlocks
                  ? 1
                  : 0),
          itemBuilder: (context, index) => index < blocks.length
              ? _blockedPerson(blocks[index])
              : _moreBlocks(),
          children: [
            if (c.loading || c.busy)
              Padding(
                padding: EdgeInsets.only(bottom: 20),
                child: LinearProgressIndicator(
                  semanticsLabel: AppStrings.of(context)
                      .messages
                      .privacyDetailPageOperationInProgress,
                ),
              ),
            if (c.notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(privacyNotice(AppStrings.of(context), c.notice)),
                ),
              ),
            if (c.failure != null && !c.blockPageFailed)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    privacyFailure(AppStrings.of(context), c.failure!),
                  ),
                ),
              ),
            if (c.retrySeconds > 0)
              Text(
                AppStrings.of(context).messages
                    .appStringsTryAgainInS(c.retrySeconds),
              ),
            ...switch (widget.section) {
              PrivacySection.sessions => _sessions(),
              PrivacySection.blocks => _blocks(),
              PrivacySection.rights => _rights(),
              PrivacySection.export => _export(),
              PrivacySection.deletion => _delete(),
            },
          ],
        ),
      );
    },
  );

  List<Widget> _sessions() => [
    Text(
      AppStrings.of(context)
          .messages
          .privacyDetailPageClosingASessionRemovesItsAccess,
    ),
    const SizedBox(height: 16),
    if (c.pendingRevoke != null)
      Text(
        AppStrings.of(context)
            .messages
            .privacyDetailPageARevocationStillNeedsConfirmationRefresh,
      ),
    for (final session in c.sessions)
      Card(
        child: Padding(
          padding: HistaeTokens.panelPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                session.current
                    ? AppStrings.of(context)
                          .messages
                          .privacyDetailPageThisDevice
                    : AppStrings.of(context)
                          .messages
                          .privacyDetailPageOtherSession,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: HistaeTokens.labelSpacing),
              Text(
                AppStrings.of(context).messages.privacyDetailPageCreatedOn(
                  privacyDate(AppStrings.of(context), session.createdAt),
                ),
              ),
              Text(
                AppStrings.of(context).messages.privacyDetailPageLastRenewedOn(
                  privacyDate(AppStrings.of(context), session.refreshedAt),
                ),
              ),
              Text(
                AppStrings.of(context).messages.privacyDetailPageExpiresOn(
                  privacyDate(AppStrings.of(context), session.expiresAt),
                ),
              ),
              const SizedBox(height: HistaeTokens.labelSpacing),
              HistaeButton.outlined(
                onPressed:
                    enabled &&
                        (c.pendingRevoke == null ||
                            c.pendingRevoke == session.id)
                    ? () async {
                        if (await _confirm(
                              AppStrings.of(context)
                                  .messages
                                  .privacyDetailPageCloseThisSession,
                              session.current
                                  ? AppStrings.of(context)
                                        .messages
                                        .privacyDetailPageYouWillBeSignedOutOn
                                  : AppStrings.of(context)
                                        .messages
                                        .privacyDetailPageThisAccessWillBeRevokedThe,
                            ) &&
                            mounted) {
                          await c.revoke(session);
                        }
                      }
                    : null,
                child: Text(
                  c.pendingRevoke == session.id
                      ? AppStrings.of(context)
                            .messages
                            .privacyDetailPageResumeRevocation
                      : AppStrings.of(context)
                            .messages
                            .privacyDetailPageCloseThisSession594,
                ),
              ),
            ],
          ),
        ),
      ),
    if (!c.loading && c.sessions.isEmpty)
      Text(AppStrings.of(context).messages.privacyDetailPageNoSessionsLoaded),
    if (c.failure != null || c.pendingRevoke != null)
      HistaeButton.outlined(
        onPressed: enabled ? c.load : null,
        child: Text(
          AppStrings.of(context).messages.privacyDetailPageRefreshSessions,
        ),
      ),
    if (c.cursor != null)
      HistaeButton.outlined(
        onPressed: enabled ? () => c.load(more: true) : null,
        child: Text(AppStrings.of(context).messages.privacyDetailPageLoadMore),
      ),
    const SizedBox(height: HistaeTokens.labelSpacing),
    HistaeButton.text(
      onPressed: enabled
          ? () async {
              if (await _confirm(
                    AppStrings.of(context)
                        .messages
                        .privacyDetailPageCloseAllSessions,
                    AppStrings.of(context)
                        .messages
                        .privacyDetailPageYouWillAlsoBeSignedOut,
                    action: AppStrings.of(context)
                        .messages
                        .privacyDetailPageCloseAll,
                  ) &&
                  mounted) {
                await c.logoutEverywhere();
              }
            }
          : null,
      child: Text(
        AppStrings.of(context).messages.privacyDetailPageCloseAllMySessions,
      ),
    ),
  ];

  List<Widget> _blocks() => [
    Text(
      AppStrings.of(context)
          .messages
          .privacyDetailPageUnblockingSomeoneDoesNotRestoreAny,
    ),
    if (c.pendingUnblock != null)
      Text(
        AppStrings.of(context)
            .messages
            .privacyDetailPageUnblockingStillNeedsConfirmationRefreshBefore,
      ),
    const SizedBox(height: 16),
    HistaeButton.outlined(
      onPressed: enabled || c.loadingMoreBlocks ? c.load : null,
      child: Text(
        AppStrings.of(context).messages.privacyDetailPageRefreshBlocks,
      ),
    ),
    if (!c.loading && c.failure == null && !c.hasMoreBlocks && c.blocks.isEmpty)
      Text(
        AppStrings.of(context)
            .messages
            .privacyDetailPageNoBlockedPeopleInThisList,
      ),
  ];

  Widget _moreBlocks() {
    final strings = AppStrings.of(context);
    if (c.loadingMoreBlocks) {
      return LinearProgressIndicator(semanticsLabel: strings.actionInProgress);
    }
    return Column(
      children: [
        if (c.blockPageFailed)
          Semantics(
            liveRegion: true,
            child: Text(strings.messages.blocksPageFailed),
          ),
        HistaeButton.outlined(
          onPressed: enabled ? () => c.load(more: true) : null,
          child: Text(
            !c.blockPageFailed
                ? strings.messages.privacyDetailPageLoadMore
                : strings.retry,
          ),
        ),
      ],
    );
  }

  Widget _blockedPerson(BlockedPerson person) => Card(
    child: Padding(
      padding: HistaeTokens.panelPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            person.firstname ??
                AppStrings.of(context).messages.privacyDetailPageBlockedProfile,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: HistaeTokens.labelSpacing),
          Text(
            AppStrings.of(context).messages.privacyDetailPageBlockedOn(
              privacyDate(AppStrings.of(context), person.blockedAt),
            ),
          ),
          const SizedBox(height: HistaeTokens.labelSpacing),
          HistaeButton.outlined(
            onPressed:
                (enabled || c.loadingMoreBlocks) &&
                    (c.pendingUnblock == null || c.pendingUnblock == person.id)
                ? () async {
                    final owner = c.session.resourceKey;
                    if (await _confirm(
                          AppStrings.of(context)
                              .messages
                              .privacyDetailPageUnblockThisPerson,
                          AppStrings.of(context)
                              .messages
                              .privacyDetailPageYouMayDiscoverEachOtherAgain,
                          action: AppStrings.of(context)
                              .messages
                              .privacyDetailPageUnblock,
                        ) &&
                        mounted &&
                        owner == c.session.resourceKey) {
                      await c.unblock(person.id);
                    }
                  }
                : null,
            child: Text(
              c.pendingUnblock == person.id
                  ? AppStrings.of(context)
                        .messages
                        .privacyDetailPageResumeUnblocking
                  : AppStrings.of(context).messages.privacyDetailPageUnblock,
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _rights() {
    final requestId = widget.notificationFlow ? widget.initialRequestId : null;
    final requests = requestId == null
        ? c.rights
        : c.rights.where((request) => request.id == requestId);
    return [
      if (requestId == null) ...[
        Text(
          AppStrings.of(context)
              .messages
              .privacyDetailPageTheseRequestsAreSubmittedForProcessing,
        ),
        const SizedBox(height: 24),
        PrivacyRequestForm(controller: c, enabled: enabled),
        const SizedBox(height: 24),
        Text(
          AppStrings.of(context).messages.privacyDetailPageTrackYourRequests,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ],
      for (final request in requests)
        Card(
          child: request.details == null && request.response == null
              ? ListTile(
                  title: Text(rightLabel(AppStrings.of(context), request.type)),
                  subtitle: Text(
                    '${rightStatus(AppStrings.of(context), request.status)} · ${privacyDate(AppStrings.of(context), request.requestedAt)}${request.completedAt == null ? '' : AppStrings.of(context).messages.privacyDetailPageCompletedOn(privacyDate(AppStrings.of(context), request.completedAt!))}',
                  ),
                  onTap: _hasThread(request)
                      ? () => _openThread(request)
                      : null,
                )
              : ExpansionTile(
                  key: ValueKey(('privacy-request', request.id)),
                  initiallyExpanded: request.id == widget.initialRequestId,
                  title: Text(rightLabel(AppStrings.of(context), request.type)),
                  subtitle: Text(
                    '${rightStatus(AppStrings.of(context), request.status)} · ${privacyDate(AppStrings.of(context), request.requestedAt)}',
                  ),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  children: [
                    if (_hasThread(request))
                      HistaeButton.text(
                        onPressed: () => _openThread(request),
                        child: Text(
                          AppStrings.of(context).messages.caseworkThread,
                        ),
                      ),
                    if (request.details != null) ...[
                      Text(
                        AppStrings.of(context)
                            .messages
                            .privacyRequestYourMessage,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      SelectableText(request.details!),
                    ],
                    if (request.response != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        AppStrings.of(context)
                            .messages
                            .privacyRequestTeamResponse,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      SelectableText(request.response!),
                    ],
                    if (request.completedAt != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        AppStrings.of(context).messages
                            .privacyDetailPageCompletedOn(
                              privacyDate(
                                AppStrings.of(context),
                                request.completedAt!,
                              ),
                            ),
                      ),
                    ],
                  ],
                ),
        ),
      if (!c.loading && requests.isEmpty)
        Text(
          requestId == null
              ? AppStrings.of(context)
                    .messages
                    .privacyDetailPageNoRequestsToTrack
              : AppStrings.of(context).messages.caseworkUnavailable,
        ),
      if (c.failure != null || requests.any((request) => request.open))
        HistaeButton.outlined(
          onPressed: enabled ? c.load : null,
          child: Text(
            AppStrings.of(context).messages.privacyDetailPageRefreshTracking,
          ),
        ),
    ];
  }

  List<Widget> _export() => [
    EditorialCard(
      title: AppStrings.of(context)
          .messages
          .privacyDetailPageYourDataWithinReach,
      body: AppStrings.of(context)
          .messages
          .privacyDetailPageYourExportContainsPersonalInformationIt,
    ),
    const SizedBox(height: HistaeTokens.textSpacing),
    Text(
      AppStrings.of(context)
          .messages
          .privacyDetailPagePreparationMayTakeAFewMinutes,
    ),
    const SizedBox(height: HistaeTokens.labelSpacing),
    HistaeButton.icon(
      onPressed: enabled
          ? () => c.downloadExport(assistedExportId: widget.assistedExportId)
          : null,
      icon: const Icon(Icons.download_outlined),
      label: Text(
        c.exportPath == null
            ? AppStrings.of(context).messages.privacyDetailPageDownloadMyExport
            : AppStrings.of(context).messages.privacyDetailPageDownloadAgain,
      ),
    ),
    if (c.exportPath != null) ...[
      Builder(
        builder: (buttonContext) => HistaeButton.outlinedIcon(
          onPressed: enabled
              ? () async {
                  if (!await _confirm(
                        AppStrings.of(context)
                            .messages
                            .privacyDetailPageShareYourExport,
                        AppStrings.of(context)
                            .messages
                            .privacyDetailPageChooseATrustedDestinationForThis,
                        action: AppStrings.of(context)
                            .messages
                            .privacyDetailPageChooseADestination,
                      ) ||
                      !buttonContext.mounted) {
                    return;
                  }
                  final box = buttonContext.findRenderObject();
                  if (box is! RenderBox || !box.hasSize) return;
                  final origin = box.localToGlobal(Offset.zero) & box.size;
                  await c.shareExport((path) async {
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [XFile(path, mimeType: 'application/json')],
                        title: AppStrings.of(context)
                            .messages
                            .privacyDetailPageMyHistaeExport,
                        sharePositionOrigin: origin,
                      ),
                    );
                  });
                }
              : null,
          icon: const Icon(Icons.ios_share),
          label: Text(
            AppStrings.of(context)
                .messages
                .privacyDetailPageChooseWhereToShareTheFile,
          ),
        ),
      ),
    ],
    HistaeButton.text(
      onPressed: enabled ? c.clearExport : null,
      child: Text(
        AppStrings.of(context).messages.privacyDetailPageEraseTemporaryFile,
      ),
    ),
  ];

  List<Widget> _delete() => [
    Text(AppStrings.of(context).messages.billingStoreDeletionNotice),
    HistaeButton.outlined(
      onPressed: enabled
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CaseworkPage(
                  view: CaseworkView.receipt,
                  session: c.session,
                ),
              ),
            )
          : null,
      child: Text(AppStrings.of(context).messages.caseworkReceipt),
    ),
    const SizedBox(height: 16),
    EditorialCard(
      title: AppStrings.of(context).messages.privacyDetailPageCloseThisChapter,
      body: AppStrings.of(context)
          .messages
          .privacyDetailPageDeletionClosesYourAccountAndSessions,
    ),
    const SizedBox(height: 24),
    Text(
      AppStrings.of(context)
          .messages
          .privacyDetailPageOnceAcceptedYourDataContinuesTo,
    ),
    const SizedBox(height: 24),
    TextField(
      controller: _confirmation,
      enabled: enabled,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: AppStrings.of(context)
            .messages
            .privacyDetailPageTypeDeleteToConfirm,
      ),
      onChanged: (_) => setState(() {}),
    ),
    const SizedBox(height: HistaeTokens.labelSpacing),
    HistaeButton(
      onPressed:
          enabled &&
              _confirmation.text ==
                  AppStrings.of(context).messages.privacyDetailPageDelete
          ? () async {
              if (await _confirm(
                    AppStrings.of(context)
                        .messages
                        .privacyDetailPagePermanentlyDeleteYourAccount,
                    AppStrings.of(context)
                        .messages
                        .privacyDetailPageYourAccountClosesAsSoonAs,
                    action: AppStrings.of(context)
                        .messages
                        .privacyDetailPageDeleteMyAccount,
                  ) &&
                  mounted) {
                _confirmation.clear();
                await c.erase();
              }
            }
          : null,
      child: Text(
        c.deleting
            ? AppStrings.of(context).messages.privacyDetailPageRequestInProgress
            : AppStrings.of(context)
                  .messages
                  .privacyDetailPagePermanentlyDeleteMyAccount,
      ),
    ),
  ];
}
