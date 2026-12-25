import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/text/text_limit_input_formatter.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/confirmation_dialog.dart';
import '../../../core/widgets/editorial_card.dart';
import '../../../core/widgets/histae_button.dart';
import '../../drafts/data/saved_answer_draft.dart';
import '../application/profile_controller.dart';
import '../data/profile_models.dart';
import 'profile_editor.dart';
import 'profile_panels.dart';
import 'question_picker.dart';

class AnswersEditor extends StatefulWidget {
  const AnswersEditor({super.key, required this.controller});
  final ProfileController controller;

  @override
  State<AnswersEditor> createState() => _AnswersEditorState();
}

class _AnswerInput {
  _AnswerInput(this.id, this.prompt, String value)
    : text = TextEditingController(text: value);
  final String id, prompt;
  final TextEditingController text;
  final focus = FocusNode();

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

class _AnswersEditorState extends ProfileEditorState<AnswersEditor> {
  @override
  ProfileController get controller => widget.controller;
  late final inputs =
      (controller.answers.toList()
            ..sort((a, b) => a.position.compareTo(b.position)))
          .map((a) => _AnswerInput(a.questionId, a.question, a.answer))
          .toList();
  final removedInputs = <_AnswerInput>[];
  late final _draftKey = controller.session.resourceKey;

  @override
  bool get retainsDraft => controller.drafts?.storageFailed == false;

  @override
  void initState() {
    super.initState();
    controller.drafts?.addListener(_draftChanged);
    if (controller.drafts != null) {
      busy = true;
      unawaited(_restoreDraft());
    }
  }

  void _draftChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _restoreDraft() async {
    final local = controller.drafts!;
    await local.ready;
    if (!mounted || controller.session.resourceKey != _draftKey) return;
    final saved = local.answers;
    final same =
        saved != null &&
        saved.length == inputs.length &&
        List.generate(
          inputs.length,
          (i) =>
              saved[i].questionId == inputs[i].id &&
              saved[i].answer.trim() == inputs[i].text.text.trim(),
        ).every((v) => v);
    setState(() {
      busy = false;
      if (saved != null && !same) {
        removedInputs.addAll(inputs);
        inputs
          ..clear()
          ..addAll(
            saved.map((a) => _AnswerInput(a.questionId, a.prompt, a.answer)),
          );
        dirty = true;
      }
    });
    if (same) local.setAnswers(null);
  }

  @override
  void changed() {
    super.changed();
    controller.drafts?.setAnswers([
      for (final input in inputs)
        SavedAnswerDraft(input.id, input.prompt, input.text.text),
    ]);
  }

  Future<void> _discardDraft() async {
    if (!await confirmAction(
          context,
          AppStrings.of(context).messages.draftsDiscardTitle,
          AppStrings.of(context).messages.draftsDiscardBody,
          action: AppStrings.of(context).messages.draftsDiscard,
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      removedInputs.addAll(inputs);
      inputs
        ..clear()
        ..addAll(
          (controller.answers.toList()
                ..sort((a, b) => a.position.compareTo(b.position)))
              .map((a) => _AnswerInput(a.questionId, a.question, a.answer)),
        );
      dirty = false;
    });
    controller.drafts?.setAnswers(null);
    await controller.drafts?.flush();
  }

  @override
  void dispose() {
    controller.drafts?.removeListener(_draftChanged);
    unawaited(controller.drafts?.flush());
    for (final a in [...inputs, ...removedInputs]) {
      a.dispose();
    }
    super.dispose();
  }

  Future<void> _addQuestion() async {
    if (busy || inputs.length >= 3) return;
    final question = await pickProfileQuestion(
      context,
      questions: controller.questions,
      selected: inputs.map((a) => a.id).toSet(),
    );
    if (!mounted ||
        busy ||
        question == null ||
        inputs.length >= 3 ||
        inputs.any((a) => a.id == question.id)) {
      return;
    }
    final input = _AnswerInput(question.id, question.prompt, '');
    setState(() {
      inputs.add(input);
      changed();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || busy || !inputs.contains(input)) return;
      final field = input.focus.context;
      if (field == null) return;
      input.focus.requestFocus();
      unawaited(Scrollable.ensureVisible(field, alignment: .15));
    });
  }

  @override
  Widget build(BuildContext context) => page(
    AppStrings.of(context).messages.answersEditorYourAnswers,
    [
      EditorialCard(
        title: AppStrings.of(context)
            .messages
            .answersEditorThreeQuestionsAThousandWaysTo,
        body: AppStrings.of(context)
            .messages
            .answersEditorChooseWhatYouWantToShare,
      ),
      const SizedBox(height: HistaeTokens.contentSpacing),
      if (controller.drafts case final local?) ...[
        Text(
          local.storageFailed
              ? AppStrings.of(context).messages.draftsStorageFailed
              : AppStrings.of(context).messages.draftsAutosave,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (dirty)
          HistaeButton.text(
            onPressed: busy ? null : _discardDraft,
            child: Text(AppStrings.of(context).messages.draftsDiscard),
          ),
        const SizedBox(height: HistaeTokens.contentSpacing),
      ],
      Wrap(
        spacing: HistaeTokens.textSpacing,
        runSpacing: HistaeTokens.labelSpacing,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            AppStrings.of(context).messages.answersEditorYourSelection,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            AppStrings.of(context).messages
                .answersEditor3Answers(inputs.length),
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: Theme.of(context).colorScheme.primary),
          ),
        ],
      ),
      const SizedBox(height: HistaeTokens.textSpacing),
      if (inputs.isEmpty)
        Card(
          child: Padding(
            padding: HistaeTokens.panelPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.edit_note_rounded,
                  size: 36,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: HistaeTokens.textSpacing),
                Text(
                  AppStrings.of(context).messages.answersEditorYourFirstWord,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: HistaeTokens.labelSpacing),
                Text(
                  AppStrings.of(context)
                      .messages
                      .answersEditorAHabitAWishALittle,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      for (var i = 0; i < inputs.length; i++)
        Card(
          key: ValueKey(inputs[i].id),
          child: Padding(
            padding: HistaeTokens.panelPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  controller.questionPrompt(inputs[i].id, inputs[i].prompt),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: HistaeTokens.contentSpacing),
                TextField(
                  controller: inputs[i].text,
                  focusNode: inputs[i].focus,
                  onChanged: (_) => setState(changed),
                  enabled: !busy && !controller.saving,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.deny(
                      RegExp(r'[\r\n]'),
                      replacementString: ' ',
                    ),
                    const TextLimitInputFormatter(AnswerDraft.textLimit),
                  ],
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    labelText: AppStrings.of(context).messages
                        .answersEditorAnswer737(i + 1),
                    alignLabelWithHint: true,
                    helperText: AppStrings.of(context)
                        .messages
                        .answersEditor10To300Characters,
                    helperMaxLines: 2,
                    counterText: AppStrings.of(context).messages
                        .answersEditor300(inputs[i].text.text.runes.length),
                    counterStyle: TextStyle(
                      color: !AnswerDraft.textLimit.allows(inputs[i].text.text)
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: HistaeTokens.textSpacing),
                if (!controller.questions.any((q) => q.id == inputs[i].id))
                  Text(
                    AppStrings.of(context)
                        .messages
                        .answersEditorThisQuestionIsNoLongerIn,
                  ),
                for (final a in controller.answers.where(
                  (a) => a.questionId == inputs[i].id,
                ))
                  ProfileModerationLabel(moderation: a.moderation),
                Wrap(
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: AppStrings.of(context).messages
                          .answersEditorMoveAnswerUp(i + 1),
                      onPressed: i == 0 || busy
                          ? null
                          : () => setState(() {
                              final a = inputs.removeAt(i);
                              inputs.insert(i - 1, a);
                              changed();
                            }),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      tooltip: AppStrings.of(context).messages
                          .answersEditorMoveAnswerDown(i + 1),
                      onPressed: i == inputs.length - 1 || busy
                          ? null
                          : () => setState(() {
                              final a = inputs.removeAt(i);
                              inputs.insert(i + 1, a);
                              changed();
                            }),
                      icon: const Icon(Icons.arrow_downward),
                    ),
                    HistaeButton.text(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              removedInputs.add(inputs.removeAt(i));
                              changed();
                            }),
                      child: Text(
                        AppStrings.of(context).messages.devicesPageRemove,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: HistaeTokens.contentSpacing),
      if (inputs.length < 3)
        HistaeButton.outlinedIcon(
          onPressed: busy ? null : _addQuestion,
          icon: const Icon(Icons.add_rounded),
          label: Text(
            AppStrings.of(context).messages.answersEditorAddAQuestion,
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            AppStrings.of(context)
                .messages
                .answersEditorYourSelectionIsCompleteRemoveA,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      const SizedBox(height: HistaeTokens.contentSpacing),
      Text(
        AppStrings.of(context)
            .messages
            .answersEditorYourAnswersWillAppearOnYour,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
    saveLabel: AppStrings.of(context).messages.answersEditorSaveMyAnswers,
    saveInFooter: true,
    save: () async {
      final drafts = inputs.map((a) => AnswerDraft(a.id, a.text.text)).toList();
      for (final d in drafts) {
        final error = d.validate();
        if (error != null) {
          setState(() {
            message = error;
          });
          return;
        }
        if (!controller.questions.any((q) => q.id == d.questionId)) {
          setState(() {
            message = ClientMessage.questionUnavailable;
          });
          return;
        }
      }
      if (!await confirmAction(
            context,
            inputs.isEmpty
                ? AppStrings.of(context)
                      .messages
                      .answersEditorEraseAllYourAnswers
                : AppStrings.of(context)
                      .messages
                      .answersEditorSaveThisSelection,
            AppStrings.of(context)
                .messages
                .answersEditorThisSelectionWillReplaceAllYour,
            action: inputs.isEmpty
                ? AppStrings.of(context).messages.answersEditorEraseAll
                : AppStrings.of(context).messages.answersEditorSave,
          ) ||
          !mounted) {
        return;
      }
      await submit(() async {
        await controller.saveAnswers(drafts);
        controller.drafts?.setAnswers(null);
        await controller.drafts?.flush();
      });
    },
  );
}
