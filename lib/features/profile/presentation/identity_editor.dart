import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/editorial_card.dart';
import '../application/profile_controller.dart';
import '../data/profile_models.dart';
import 'biography_field.dart';
import 'birthdate_field.dart';
import 'profile_editor.dart';
import 'profile_identity_summary.dart';
import 'profile_strings.dart';

class IdentityEditor extends StatefulWidget {
  const IdentityEditor({super.key, required this.controller});
  final ProfileController controller;

  @override
  State<IdentityEditor> createState() => _IdentityEditorState();
}

class _IdentityEditorState extends ProfileEditorState<IdentityEditor> {
  @override
  ProfileController get controller => widget.controller;
  late final firstname = TextEditingController(
    text: controller.profile?.firstname,
  );
  late DateTime? birthdate = parseBirthdate(
    controller.profile?.birthdate ?? '',
  );
  late final bio = TextEditingController(text: controller.profile?.bio);
  late String sex = controller.profile?.sex ?? '';

  @override
  void dispose() {
    firstname.dispose();
    bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final text = strings.messages;
    final current = controller.profile;
    final missingSex =
        current != null && current.sex == null && controller.sensitiveAllowed;
    final pendingSex = missingSex && !current.sexLocked && sex.isNotEmpty;
    return page(
      text.discoveryStringsYourIntroduction,
      [
        EditorialCard(
          title: text.identityEditorYourOwnWay,
          body: text.identityEditorEverydayDetailsOftenMakeTheBest,
        ),
        const SizedBox(height: HistaeTokens.sectionSpacing),
        if (current == null)
          ..._creationFields(strings)
        else
          ProfileIdentitySummary(profile: current),
        if (missingSex)
          if (current.sexLocked)
            Text(text.identityReactivation)
          else ...[
            Text(text.initialSexWarning),
            _sexField(
              strings,
              !busy &&
                  !controller.saving &&
                  (pendingSex || bio.text == (current.bio ?? '')),
            ),
            OutlinedButton(
              onPressed: busy || sex.isEmpty || bio.text != (current.bio ?? '')
                  ? null
                  : () => submit(() => controller.setInitialSex(sex)),
              child: Text(text.initialSexSave),
            ),
          ],
        const SizedBox(height: HistaeTokens.sectionSpacing),
        Padding(
          padding: const EdgeInsets.only(bottom: HistaeTokens.panelInset),
          child: BiographyField(
            controller: bio,
            enabled: !busy && !controller.saving && !pendingSex,
            onChanged: (_) => setState(changed),
          ),
        ),
      ],
      save: _save,
      saveEnabled: !pendingSex && validateBiography(bio.text) == null,
    );
  }

  List<Widget> _creationFields(AppStrings strings) {
    final text = strings.messages;
    final editable = !busy && !controller.saving;
    return [
      field(firstname, text.identityEditorFirstName),
      Padding(
        padding: const EdgeInsets.only(bottom: HistaeTokens.panelInset),
        child: BirthdateField(
          key: const Key('profile-birthdate'),
          value: birthdate,
          onChanged: editable
              ? (value) => setState(() {
                  birthdate = value;
                  changed();
                })
              : null,
        ),
      ),
      if (controller.sensitiveAllowed)
        _sexField(strings, editable)
      else
        Text(text.identityEditorSexIsOptionalWhenSavingThis),
    ];
  }

  Widget _sexField(AppStrings strings, bool editable) {
    final text = strings.messages;
    return DropdownButtonFormField<String>(
      initialValue: sex,
      isExpanded: true,
      decoration: InputDecoration(labelText: text.identityEditorSex),
      items: ProfileStrings(strings).sexes.entries
          .map(
            (entry) =>
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          )
          .toList(),
      onChanged: editable
          ? (value) => setState(() {
              sex = value!;
              changed();
            })
          : null,
    );
  }

  Future<void> _save() async {
    if (controller.profile != null) {
      await submit(() => controller.saveBiography(bio.text));
      return;
    }
    final draft = ProfileDraft(
      firstname.text,
      birthdate?.toIso8601String().substring(0, 10) ?? '',
      !controller.sensitiveAllowed || sex.isEmpty ? null : sex,
      bio.text,
    );
    final error = draft.validate(DateTime.now());
    if (error != null) {
      setState(() => message = error);
      return;
    }
    await submit(() => controller.saveIdentity(draft));
  }
}
