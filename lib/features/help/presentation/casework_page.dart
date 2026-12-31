import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/generated/app_messages.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/request_cancellation.dart';
import '../../../core/network/retry_after.dart';
import '../../../core/text/text_limit_input_formatter.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/text/whitespace.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/histae_button.dart';
import '../../../core/widgets/histae_scaffold.dart';
import '../../../core/widgets/text_limit_highlight.dart';
import '../../auth/domain/authenticated_session.dart';
import '../../privacy/presentation/privacy_strings.dart';
import '../data/casework_entry.dart';
import '../data/casework_repository.dart';
import 'casework_strings.dart';
import 'support_request_widgets.dart';

export '../data/casework_repository.dart' show CaseworkView;

enum _WriteState { idle, unconfirmed, reviewed }

class CaseworkPage extends StatefulWidget {
  const CaseworkPage({
    super.key,
    required this.view,
    required this.session,
    this.requestId,
    this.showExport = false,
    this.openExport,
  });

  final CaseworkView view;
  final SessionApi session;
  final String? requestId;
  final bool showExport;
  final ValueChanged<String>? openExport;

  @override
  State<CaseworkPage> createState() => _CaseworkPageState();
}

class _CaseworkPageState extends State<CaseworkPage>
    with WidgetsBindingObserver {
  final _scope = RequestCancellation();
  final _message = TextEditingController();
  final _rows = <CaseworkEntry>[];
  late final String _account;
  final _cursors = <String>{};
  String? _before;
  Timer? _codeDeadline;
  DateTime? _retryAt;
  bool get _blocked => _busy || retrySecondsUntil(_retryAt) > 0;
  late final _cooldown = RetryTicker(
    remaining: () => retrySecondsUntil(_retryAt),
    onTick: () {
      if (mounted) setState(() {});
    },
  );
  String? _initial;
  String? _threadStatus;
  ({String id, DateTime expiresAt})? _export;
  Timer? _exportDeadline;
  String? _issuedCode;
  DateTime? _codeExpiry;
  ApiFailure? _error;
  String _category = 'login';
  bool _busy = false;
  bool _sessionLost = false;
  _WriteState _writeState = _WriteState.idle;

  bool get _canReply =>
      _threadStatus == 'pending' || _threadStatus == 'in_progress';

  bool get _singleSupportCase =>
      widget.view == CaseworkView.support && widget.requestId != null;

  bool get _hasList => {
    CaseworkView.reports,
    CaseworkView.support,
    CaseworkView.thread,
  }.contains(widget.view);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _account = widget.session.resourceKey;
    widget.session.addListener(_onSessionChanged);
    if (_hasList) unawaited(_run(() => _load()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_codeExpiry?.isAfter(DateTime.now()) == false) setState(_clearCode);
    if (_hasList) {
      unawaited(_run(_load));
    }
  }

  void _onSessionChanged() {
    if (widget.session.resourceKey == _account && widget.session.hasSession) {
      return;
    }
    _scope.cancel();
    setState(() {
      _sessionLost = true;
      _rows.clear();
      _initial = null;
      _clearCode();
      _cooldown.cancel();
      _clearExport();
      _message.clear();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_onSessionChanged);
    _scope.cancel();
    _clearExport();
    _clearCode();
    _cooldown.cancel();
    _message.dispose();
    super.dispose();
  }

  CaseworkRepository get _cases =>
      CaseworkRepository(widget.session, _scope, widget.view, widget.requestId);

  Future<void> _run(Future<void> Function() action) async {
    if (_blocked || _scope.isCancelled) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiFailure catch (error) {
      if (!_scope.isCancelled) {
        _error = error;
        _retryAt = error.retryAt;
        _cooldown.restart();
        if (error.code == 'case_not_found') {
          _rows.clear();
          _before = null;
          _initial = null;
          _threadStatus = null;
          _clearExport();
        }
      }
    } finally {
      if (mounted && !_scope.isCancelled) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool more = false, bool reviewWrite = false}) async {
    final (rows, before, initial, status) = await _cases.load(
      more ? _before : null,
    );
    final isThread = widget.view == CaseworkView.thread;
    if (_scope.isCancelled) return;
    if (!more) {
      _cursors.clear();
      _rows.clear();
    }
    if (before != null && !_cursors.add(before)) {
      _before = null;
      throw const ApiFailure(
        ApiFailureKind.invalidResponse,
        code: 'invalid_pagination',
      );
    }
    final ids = _rows.map((row) => row.id).toSet();
    _rows.addAll(rows.where((row) => ids.add(row.id)));
    _before = before;
    if (reviewWrite && _writeState == _WriteState.unconfirmed) {
      _writeState = _WriteState.reviewed;
    }
    if (isThread) {
      _initial = initial;
      _threadStatus = status;
      if (widget.showExport && !more) {
        _clearExport();
        final grant = await _cases.assistedExport();
        if (!_scope.isCancelled && grant != null) _setExport(grant);
      }
    }
  }

  void _clearExport() {
    _exportDeadline?.cancel();
    _exportDeadline = null;
    _export = null;
  }

  void _setExport(({String id, DateTime expiresAt}) grant) {
    final expiresAt = grant.expiresAt;
    final remaining = expiresAt.difference(DateTime.now().toUtc());
    if (remaining <= Duration.zero) return;
    _export = grant;
    _exportDeadline = Timer(remaining, () => setState(_clearExport));
  }

  void _openAssistedExport() {
    final grant = _export;
    if (grant == null) return;
    if (!grant.expiresAt.isAfter(DateTime.now().toUtc())) {
      setState(_clearExport);
      return;
    }
    widget.openExport?.call(grant.id);
  }

  bool get _validMessage {
    final text = trimOuterWhitespace(_message.text);
    return text.isNotEmpty &&
        text.runes.length <= longTextCharacterLimit &&
        !RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]').hasMatch(text);
  }

  Future<bool> _write(Future<void> Function() action) async {
    try {
      await action();
      if (_scope.isCancelled) return false;
      _writeState = _WriteState.idle;
      return true;
    } on ApiFailure catch (error) {
      if (error.isRequestBodyTimeout) rethrow;
      if (!const {
        ApiFailureKind.network,
        ApiFailureKind.timeout,
        ApiFailureKind.invalidResponse,
        ApiFailureKind.payloadTooLarge,
        ApiFailureKind.server,
        ApiFailureKind.unavailable,
      }.contains(error.kind)) {
        rethrow;
      }
      if (!_scope.isCancelled) _writeState = _WriteState.unconfirmed;
      if (error.retryAt != null) rethrow;
      return false;
    }
  }

  Future<void> _send() async {
    if (!_validMessage || _writeState != _WriteState.idle) return;
    final message = trimOuterWhitespace(_message.text);
    final isThread = widget.view == CaseworkView.thread;
    if (isThread && !_canReply) return;
    final sent = await _write(() => _cases.send(message, _category));
    if (!sent) return;
    _message.clear();
    if (_hasList) await _load();
  }

  void _clearCode() {
    _codeDeadline?.cancel();
    _issuedCode = null;
    _codeExpiry = null;
  }

  Future<void> _issueReceipt() => _write(() async {
    _clearCode();
    final (code, expiry) = await _cases.issueReceipt();
    if (_scope.isCancelled) return;
    final remaining = expiry.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      throw const ApiFailure(ApiFailureKind.invalidResponse);
    }
    _codeDeadline = Timer(remaining, () => setState(_clearCode));
    _issuedCode = code;
    _codeExpiry = expiry;
  });

  void _resumeDraft({bool discard = false}) {
    setState(() {
      if (discard) _message.clear();
      _writeState = _WriteState.idle;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final text = strings.messages;
    final support = widget.view == CaseworkView.support;
    final receipt = widget.view == CaseworkView.receipt;
    final title = switch (widget.view) {
      CaseworkView.reports => text.caseworkReports,
      CaseworkView.support => text.caseworkSupport,
      CaseworkView.receipt => text.caseworkReceipt,
      CaseworkView.thread => text.caseworkThread,
    };
    return HistaeScaffold(
      appBar: AppBar(title: Text(title)),
      body: _sessionLost
          ? const SizedBox.shrink()
          : ListView(
              padding: HistaeTokens.pagePadding,
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (retrySecondsUntil(_retryAt) > 0)
                  Text(text.appStringsTryAgainInS(retrySecondsUntil(_retryAt))),
                if (_error case final error?)
                  Text(
                    error.code == 'case_not_found'
                        ? text.caseworkUnavailable
                        : strings.authFailure(error),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_writeState != _WriteState.idle)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: HistaeTokens.contentSpacing,
                    ),
                    child: Text(
                      receipt
                          ? text.caseworkReceiptUnconfirmed
                          : _writeState == _WriteState.reviewed
                          ? text.caseworkWriteReviewed
                          : text.caseworkWriteUnconfirmed,
                    ),
                  ),
                if (receipt) ...[
                  Text(text.caseworkReceiptHelp),
                  const SizedBox(height: 12),
                  if (_issuedCode == null)
                    HistaeButton(
                      onPressed: _blocked ? null : () => _run(_issueReceipt),
                      child: Text(
                        _writeState == _WriteState.unconfirmed
                            ? text.caseworkGenerateNewReceipt
                            : text.caseworkGenerate,
                      ),
                    ),
                ],
                if (support && !_singleSupportCase) ...[
                  SupportRequestForm(
                    category: _category,
                    onCategoryChanged: _busy || _writeState != _WriteState.idle
                        ? null
                        : (value) =>
                              setState(() => _category = value ?? _category),
                    composer: _compose(text),
                  ),
                  const SizedBox(height: HistaeTokens.contentSpacing),
                ],
                if (_issuedCode case final code?)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(text.caseworkSaveCode),
                          SelectableText(code),
                          if (_codeExpiry case final expiresAt?)
                            Text(privacyDate(strings, expiresAt)),
                          HistaeButton.text(
                            onPressed: () {
                              if (_issuedCode == code &&
                                  _codeExpiry?.isAfter(DateTime.now()) ==
                                      true) {
                                unawaited(
                                  Clipboard.setData(ClipboardData(text: code)),
                                );
                              }
                            },
                            child: Text(text.caseworkCopy),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_hasList) ...[
                  if (support && !_singleSupportCase)
                    _supportHistoryHeading(text)
                  else if (!_singleSupportCase || _error != null) ...[
                    const SizedBox(height: HistaeTokens.textSpacing),
                    HistaeButton.text(
                      onPressed: _blocked
                          ? null
                          : () => _run(() => _load(reviewWrite: true)),
                      child: Text(text.caseworkRefresh),
                    ),
                  ],
                  if (widget.view == CaseworkView.thread && _initial != null)
                    _entry(text.caseworkYou, _initial!),
                  for (final row
                      in widget.view == CaseworkView.thread
                          ? _rows.reversed
                          : _rows)
                    if (widget.view == CaseworkView.thread)
                      _entry(
                        row.fromTeam ? text.caseworkTeam : text.caseworkYou,
                        row.body,
                      )
                    else if (support)
                      SupportRequestCard(entry: row)
                    else
                      _reportCard(row, text),
                  if (!_busy &&
                      _rows.isEmpty &&
                      _initial == null &&
                      _error == null)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: HistaeTokens.labelSpacing,
                      ),
                      child: Text(
                        support ? text.supportNoRequests : text.caseworkEmpty,
                      ),
                    ),
                  if (_before != null)
                    HistaeButton.outlined(
                      onPressed: _blocked
                          ? null
                          : () => _run(() => _load(more: true)),
                      child: Text(text.caseworkMore),
                    ),
                ],
                if (widget.view == CaseworkView.thread &&
                    (_canReply || _writeState != _WriteState.idle))
                  _compose(text),
                if (_export != null)
                  HistaeButton.outlined(
                    onPressed: _blocked ? null : _openAssistedExport,
                    child: Text(text.caseworkAssistedExport),
                  ),
              ],
            ),
    );
  }

  Widget _compose(AppMessages text) {
    final support = widget.view == CaseworkView.support;
    final decoration = InputDecoration(
      labelText: text.caseworkMessage,
      helperText: support ? null : text.caseworkLimit,
      alignLabelWithHint: true,
    );
    Widget field(InputDecoration decoration) => TextField(
      controller: _message,
      enableIMEPersonalizedLearning: false,
      inputFormatters: const [
        TextLimitInputFormatter(TextLengthLimit(longTextCharacterLimit)),
      ],
      minLines: 3,
      maxLines: 8,
      enabled: !_busy,
      readOnly: _writeState != _WriteState.idle,
      decoration: decoration,
      onChanged: (_) => setState(() {}),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (support)
          TextLimitHighlight(
            reached: _message.text.runes.length >= longTextCharacterLimit,
            limitHint: text.caseworkMessageLimitReached,
            decoration: decoration,
            builder: field,
          )
        else
          field(decoration),
        const SizedBox(
          height: HistaeTokens.contentSpacing - HistaeTokens.actionSpacing / 2,
        ),
        if (_writeState == _WriteState.reviewed) ...[
          if (support || _canReply)
            HistaeButton.outlined(
              onPressed: _blocked ? null : _resumeDraft,
              child: Text(text.caseworkResumeDraft),
            ),
          HistaeButton.text(
            onPressed: _blocked ? null : () => _resumeDraft(discard: true),
            child: Text(text.caseworkDiscardDraft),
          ),
        ] else
          HistaeButton(
            onPressed:
                _blocked || !_validMessage || _writeState != _WriteState.idle
                ? null
                : () => _run(_send),
            child: Text(text.caseworkSend),
          ),
      ],
    );
  }

  Widget _supportHistoryHeading(AppMessages text) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              text.supportRequestHistory,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
        const SizedBox(width: HistaeTokens.labelSpacing),
        IconButton(
          onPressed: _blocked
              ? null
              : () => _run(() => _load(reviewWrite: true)),
          icon: const Icon(Icons.refresh_rounded),
          tooltip: text.caseworkRefresh,
        ),
      ],
    );
  }

  Widget _reportCard(CaseworkEntry entry, AppMessages text) {
    final topic = caseworkValueLabel(text, entry.topic);
    final status = caseworkValueLabel(text, entry.status);
    return _entry(
      '$topic · $status',
      entry.body,
      response: entry.response,
      team: text.caseworkTeam,
    );
  }

  Widget _entry(String title, String body, {String? response, String? team}) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              if (body.isNotEmpty) SelectableText(body),
              if (response != null) ...[
                const SizedBox(height: 12),
                Text(team!, style: Theme.of(context).textTheme.titleSmall),
                SelectableText(response),
              ],
            ],
          ),
        ),
      );
}
