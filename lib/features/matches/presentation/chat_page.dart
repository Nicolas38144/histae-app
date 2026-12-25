import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/text/text_limit_input_formatter.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/histae_button.dart';
import '../../../core/widgets/histae_scaffold.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../continuation/presentation/continuation_action.dart';
import '../../continuation/presentation/continuation_page.dart';
import '../../notifications/presentation/conversation_notification_sheet.dart';
import '../../privacy/presentation/report_page.dart';
import '../application/matches_controller.dart';
import '../data/match_models.dart';
import 'conversation_header.dart';
import 'match_photo_avatar.dart';
import 'matches_strings.dart';
import 'message_bubble.dart';
import 'message_metadata.dart';
import 'partner_page.dart';
import 'pending_message_tile.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.controller,
    required this.matchId,
    this.catalog,
  });
  final MatchesController controller;
  final String matchId;
  final CatalogRepository? catalog;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  MatchesController get c => widget.controller;
  late final _text = TextEditingController(text: c.draftFor(widget.matchId));
  late final _key = c.session.resourceKey;
  final _scroll = ScrollController();
  final _optionsMenu = MenuController();
  final _viewport = GlobalKey();
  final _incoming = <String, GlobalKey>{};
  Timer? _readTimer;
  String? _head;
  bool _profileOpening = false;
  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_changed);
    _scroll.addListener(_scheduleRead);
    _scheduleRead();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureContinuation());
  }

  void _ensureContinuation() {
    if (mounted &&
        _foreground &&
        ModalRoute.of(context)?.isCurrent == true &&
        c.selected?.id == widget.matchId &&
        c.selected?.status == MatchStatus.awaitingContinuation &&
        !c.continuation.active) {
      unawaited(c.continuation.activate());
    }
  }

  void _changed() {
    if (!mounted) return;
    if (c.selected == null && c.isRemoved(widget.matchId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            c.isRemoved(widget.matchId) &&
            ModalRoute.of(context)?.isCurrent == true &&
            Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      });
    }
    final draft = c.draftFor(widget.matchId);
    if (_text.text != draft) {
      _text.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
    }
    final head =
        c.pendingMessages.lastOrNull?.key ?? c.messages.firstOrNull?.id;
    final preserve =
        _head != null &&
        _head != head &&
        _scroll.hasClients &&
        _scroll.offset > 24;
    final oldMax = _scroll.hasClients ? _scroll.position.maxScrollExtent : 0.0;
    final oldOffset = _scroll.hasClients ? _scroll.offset : 0.0;
    _head = head;
    setState(() {});
    if (preserve) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(
            (oldOffset + _scroll.position.maxScrollExtent - oldMax).clamp(
              0,
              _scroll.position.maxScrollExtent,
            ),
          );
        }
      });
    }
    _scheduleRead();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureContinuation());
  }

  void _scheduleRead() {
    _readTimer?.cancel();
    if (!mounted || !_foreground || _optionsMenu.isOpen) return;
    _readTimer = Timer(const Duration(milliseconds: 450), _readVisible);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _readTimer?.cancel();
    if (state == AppLifecycleState.resumed) {
      _scheduleRead();
      _ensureContinuation();
    } else {
      unawaited(c.drafts.flush());
    }
  }

  void _readVisible({bool explicitRetry = false}) {
    if (!mounted ||
        !_foreground ||
        _optionsMenu.isOpen ||
        ModalRoute.of(context)?.isCurrent != true ||
        !c.canRead ||
        c.selectedId != widget.matchId) {
      return;
    }
    final view = _viewport.currentContext?.findRenderObject();
    if (view is! RenderBox || !view.attached || !view.hasSize) return;
    final bounds = view.localToGlobal(Offset.zero) & view.size;
    for (final message in c.messages) {
      if (message.senderId == c.ownerId || message.readAt != null) {
        continue;
      }
      final box = _incoming[message.id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.bottom > bounds.top &&
          rect.bottom <= bounds.bottom &&
          rect.left < bounds.right) {
        unawaited(c.markRead(message.id, explicitRetry: explicitRetry));
        return;
      }
    }
  }

  Future<void> _end({required bool block}) async {
    if (!await confirmAction(
          context,
          block
              ? AppStrings.of(context).messages.encounterPageBlockThisPerson
              : AppStrings.of(context).messages.chatPageEndThisMatch,
          block
              ? AppStrings.of(context).messages.chatPageTheMatchWillEndAndYou
              : AppStrings.of(context)
                    .messages
                    .chatPageTheConversationWillNoLongerBe,
          action: block
              ? AppStrings.of(context).messages.discoveryPageBlock
              : AppStrings.of(context).messages.chatPageEnd,
        ) ||
        !mounted) {
      return;
    }
    await c.endCurrent(block: block);
    if (mounted && c.selected == null) Navigator.of(context).pop();
  }

  Future<void> _decisions() async {
    final route = MaterialPageRoute<void>(
      builder: (_) => ContinuationPage(
        catalog: widget.catalog,
        controller: c.continuation,
        matchId: widget.matchId,
        onOpenProfile: () => unawaited(_profile(replaceDetails: true)),
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      await c.continuation.activate();
    }
  }

  Future<void> _profile({bool replaceDetails = false}) async {
    if (_profileOpening ||
        !c.accessible ||
        c.selected?.id != widget.matchId ||
        c.selected?.lifecycle.allowsHistoryAt(c.serverNow) != true) {
      return;
    }
    _profileOpening = true;
    _readTimer?.cancel();
    FocusScope.of(context).unfocus();
    final route = MaterialPageRoute<void>(
      builder: (_) => PartnerPage(controller: c, id: widget.matchId),
    );
    try {
      final navigator = Navigator.of(context);
      if (replaceDetails) {
        await navigator.pushReplacement<void, void>(route);
        await route.completed;
      } else {
        await navigator.push(route);
      }
      if (mounted) {
        if (replaceDetails) await c.continuation.activate();
        _scheduleRead();
      }
    } finally {
      _profileOpening = false;
    }
  }

  Future<void> _report() async {
    final match = c.selected;
    if (match == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportPage(
          session: c.session,
          target: match.partner.id,
          matchId: widget.matchId,
          onBlock: () => c.endCurrent(block: true),
        ),
      ),
    );
  }

  Widget _buildOptionsMenu(BuildContext context) {
    final text = AppStrings.of(context).messages;
    final theme = Theme.of(context).popupMenuTheme;
    final shape = theme.shape;
    final canEnd = !c.sending && !c.ending;
    final itemStyle = ButtonStyle(
      textStyle: WidgetStatePropertyAll(theme.textStyle),
    );
    MenuItemButton item(String label, VoidCallback? onPressed, {Key? key}) =>
        MenuItemButton(
          key: key,
          style: itemStyle,
          onPressed: onPressed,
          child: Text(label),
        );

    return MenuAnchor(
      controller: _optionsMenu,
      consumeOutsideTap: true,
      onOpen: () => _readTimer?.cancel(),
      onClose: _scheduleRead,
      style: MenuStyle(
        alignment: AlignmentDirectional.topEnd,
        backgroundColor: WidgetStatePropertyAll(theme.color),
        surfaceTintColor: WidgetStatePropertyAll(theme.surfaceTintColor),
        shape: shape is OutlinedBorder ? WidgetStatePropertyAll(shape) : null,
      ),
      builder: (context, menu, _) => PopScope(
        canPop: !menu.isOpen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && menu.isOpen) menu.close();
        },
        child: IconButton(
          key: const Key('chat-options'),
          tooltip: text.chatPageMatchOptions,
          icon: const Icon(Icons.more_vert),
          onPressed: menu.isOpen ? menu.close : () => menu.open(),
        ),
      ),
      menuChildren: [
        item(
          text.chatPagePhotosAndContinuation,
          _decisions,
          key: const Key('chat-decisions'),
        ),
        item(text.chatPageViewTheirProfile, _profile),
        item(
          text.notificationConversationTitle,
          () => showConversationNotifications(
            context,
            repository: c.notificationPreferences,
            matchId: widget.matchId,
            now: () => c.serverNow,
          ),
          key: const Key('chat-notifications'),
        ),
        item(text.encounterPageReportThisPerson, _report),
        item(text.chatPageEndMatch, canEnd ? () => _end(block: false) : null),
        item(
          text.encounterPageBlockThisPerson447,
          canEnd ? () => _end(block: true) : null,
        ),
      ],
    );
  }

  @override
  void dispose() {
    unawaited(c.drafts.flush());
    WidgetsBinding.instance.removeObserver(this);
    _readTimer?.cancel();
    c.removeListener(_changed);
    _scroll.removeListener(_scheduleRead);
    _scroll.dispose();
    _text.dispose();
    c.closeChat(widget.matchId, notify: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!c.accessible || c.session.resourceKey != _key) {
      return const HistaeScaffold(body: SizedBox.shrink());
    }
    final messages = c.messages;
    final pending = c.pendingMessages.reversed.toList();
    final messageLength = trimMessage(_text.text).runes.length;
    final limitReached = _text.text.runes.length >= messageCharacterLimit;
    final sent = messages.where((message) => message.senderId == c.ownerId);
    final lastSent = sent.firstOrNull?.id;
    final lastRead = sent
        .where((message) => message.readAt != null)
        .firstOrNull
        ?.id;
    final match = c.selectedId == widget.matchId ? c.selected : null;
    final unavailable =
        match == null || !match.lifecycle.allowsHistoryAt(c.serverNow);
    return HistaeScaffold(
      appBar: AppBar(
        title: Semantics(
          button: !unavailable,
          child: Tooltip(
            message: AppStrings.of(context).messages.chatPageViewTheirProfile,
            child: InkWell(
              onTap: unavailable ? null : _profile,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    if (match != null) ...[
                      MatchPhotoAvatar(
                        key: ValueKey('${c.ownerId}:${match.id}'),
                        url: match.partner.photo,
                        readAt: c.readAt,
                        refreshAccess: c.refreshPhotos,
                        memoryCache: c.thumbnails,
                        cacheKey: match.id,
                        allowed:
                            c.active &&
                            c.verified &&
                            match.historyAllowed &&
                            match.photosRevealed &&
                            !c.photosBlocked(match.id),
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        match?.partner.firstname ??
                            AppStrings.of(context)
                                .messages
                                .continuationPageYourMatch,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [if (match != null) _buildOptionsMenu(context)],
      ),
      body: SafeArea(
        child: unavailable
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  EditorialCard(
                    title:
                        c.awaitingAccess ||
                            c.failure != null ||
                            c.listLoading ||
                            c.notice != 'ended'
                        ? AppStrings.of(context)
                              .messages
                              .continuationPageYourMatch
                        : AppStrings.of(context)
                              .messages
                              .chatPageThisMatchHasEnded,
                    body: c.awaitingAccess || c.failure != null || c.listLoading
                        ? AppStrings.of(context)
                              .messages
                              .chatPageRefreshTheMatchToOpenThe
                        : c.notice == 'ended'
                        ? AppStrings.of(context)
                              .messages
                              .chatPageTheConversationIsNoLongerAvailable
                        : AppStrings.of(context)
                              .messages
                              .conversationAccessLost,
                  ),
                  if (c.failure case final error?)
                    Text(MatchesStrings(AppStrings.of(context)).failure(error)),
                  if (c.failure != null)
                    HistaeButton.outlined(
                      onPressed: c.listLoading || c.retrySeconds > 0
                          ? null
                          : c.refresh,
                      child: Text(
                        AppStrings.of(context).messages.appStringsTryAgain,
                      ),
                    ),
                ],
              )
            : LayoutBuilder(
                builder: (context, layout) => Column(
                  children: [
                    if (c.streamInterrupted)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          AppStrings.of(context)
                              .messages
                              .matchesSyncUnavailable,
                        ),
                      ),
                    ListenableBuilder(
                      listenable: c.continuation,
                      builder: (context, _) => ConversationHeader(
                        match: match,
                        compact:
                            layout.maxHeight < 480 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.4,
                        loading: c.showLoading && !c.continuation.continuing,
                        onDecisions: _decisions,
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        key: _viewport,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (event) {
                            _scheduleRead();
                            return false;
                          },
                          child: ListView.builder(
                            controller: _scroll,
                            reverse: true,
                            padding: const EdgeInsets.all(16),
                            itemCount:
                                pending.length +
                                messages.length +
                                (c.messageCursor == null ? 0 : 1),
                            itemBuilder: (context, index) {
                              if (index < pending.length) {
                                final intent = pending[index];
                                final first =
                                    intent.key == c.pendingMessage?.key;
                                return PendingMessageTile(
                                  key: ValueKey(
                                    'pending-message-${intent.key}',
                                  ),
                                  intent: intent,
                                  maxWidth: layout.maxWidth * .86,
                                  active: c.sending,
                                  failure: first ? c.sendFailure : null,
                                  onRetry: first && c.canSend && !c.sending
                                      ? () => unawaited(c.resumeSend())
                                      : null,
                                );
                              }
                              final messageIndex = index - pending.length;
                              if (messageIndex == messages.length) {
                                return HistaeButton.text(
                                  onPressed: c.historyLoading || c.listLoading
                                      ? null
                                      : c.older,
                                  child: Text(
                                    AppStrings.of(context)
                                        .messages
                                        .chatPageOlderMessages,
                                  ),
                                );
                              }
                              final m = messages[messageIndex];
                              final own = m.senderId == c.ownerId;
                              return Padding(
                                key: own
                                    ? ValueKey(m.id)
                                    : _incoming.putIfAbsent(
                                        m.id,
                                        GlobalKey.new,
                                      ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  mainAxisAlignment: own
                                      ? MainAxisAlignment.end
                                      : MainAxisAlignment.start,
                                  children: [
                                    Flexible(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: layout.maxWidth * .86,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            MessageBubble(message: m, own: own),
                                            if (own &&
                                                (m.id == lastSent ||
                                                    m.id == lastRead))
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 4,
                                                  right: 4,
                                                ),
                                                child: MessageMetadata(
                                                  key: ValueKey(
                                                    'message-receipt-${m.id}',
                                                  ),
                                                  message: m,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: layout.maxHeight * .5,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (c.chatFailure case final error?)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    MatchesStrings(AppStrings.of(context))
                                        .failure(error),
                                  ),
                                ),
                              ),
                            if (c.chatFailure != null)
                              HistaeButton.outlined(
                                onPressed: c.showLoading || c.retrySeconds > 0
                                    ? null
                                    : c.refresh,
                                child: Text(
                                  AppStrings.of(context)
                                      .messages
                                      .appStringsTryAgain,
                                ),
                              ),
                            if (c.readFailure != null)
                              HistaeButton.text(
                                onPressed: c.reading
                                    ? null
                                    : () => _readVisible(explicitRetry: true),
                                child: Text(
                                  AppStrings.of(context)
                                      .messages
                                      .chatPageResumeReadConfirmation,
                                ),
                              ),
                            if (c.validation != null)
                              Text(
                                AppStrings.of(context)
                                    .clientMessage(c.validation!),
                              ),
                            if (c.retrySeconds > 0)
                              Text(
                                AppStrings.of(context).messages
                                    .appStringsTryAgainInS(c.retrySeconds),
                              ),
                            if (c.pendingEnd == widget.matchId ||
                                c.pendingBlock == widget.matchId) ...[
                              Text(
                                AppStrings.of(context)
                                    .messages
                                    .chatPageClosingStillNeedsConfirmationNoNew,
                              ),
                              HistaeButton.outlined(
                                onPressed: c.ending || c.retrySeconds > 0
                                    ? null
                                    : () => c.endCurrent(
                                        block: c.pendingBlock == widget.matchId,
                                      ),
                                child: Text(
                                  AppStrings.of(context)
                                      .messages
                                      .chatPageResumeTheSameRequest,
                                ),
                              ),
                            ],
                            if (match.sendAllowed)
                              TextField(
                                key: const Key('chat-composer'),
                                controller: _text,
                                inputFormatters: const [
                                  TextLimitInputFormatter(
                                    TextLengthLimit(messageCharacterLimit),
                                  ),
                                ],
                                minLines: 1,
                                maxLines: 4,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                readOnly: !c.canSend,
                                decoration: InputDecoration(
                                  labelText: AppStrings.of(context)
                                      .messages
                                      .chatPageYourMessage,
                                  helperText: limitReached
                                      ? AppStrings.of(context)
                                            .messages
                                            .chatPageMessageLimitReached
                                      : null,
                                ),
                                onChanged: (text) {
                                  c.setDraft(widget.matchId, text);
                                  setState(() {});
                                },
                              ),
                            if (match.status ==
                                MatchStatus.awaitingContinuation)
                              ContinuationAction(
                                controller: c.continuation,
                                matchId: widget.matchId,
                                catalog: widget.catalog,
                              ),
                            if (match.sendAllowed)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: HistaeButton.icon(
                                  onPressed:
                                      c.canSend &&
                                          messageLength <= messageCharacterLimit
                                      ? () {
                                          if (trimMessage(_text.text)
                                              .isNotEmpty) {
                                            unawaited(c.send(_text.text));
                                          }
                                        }
                                      : null,
                                  icon: const Icon(Icons.send_outlined),
                                  label: Text(
                                    AppStrings.of(context)
                                        .messages
                                        .chatPageSend,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
