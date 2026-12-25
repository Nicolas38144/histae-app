import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/histae_button.dart';
import '../../../core/widgets/preference_field.dart';
import '../../../core/widgets/preference_slider.dart';
import '../../profile/data/profile_models.dart';
import '../../profile/presentation/profile_strings.dart';
import '../application/registration_draft.dart';

class RegistrationPreferencesStep extends StatefulWidget {
  const RegistrationPreferencesStep({
    super.key,
    required this.draft,
    required this.onContinue,
  });
  final RegistrationDraft draft;
  final VoidCallback onContinue;

  @override
  State<RegistrationPreferencesStep> createState() =>
      _RegistrationPreferencesStepState();
}

class _RegistrationPreferencesStepState
    extends State<RegistrationPreferencesStep> {
  late int _min = widget.draft.preferences.minAge;
  late int _max = widget.draft.preferences.maxAge;
  late int _distance = widget.draft.preferences.distance;
  late String _looking = widget.draft.preferences.lookingFor;
  ClientMessage? _error;

  void _changed() {
    widget.draft.preferences = Preferences(_min, _max, _distance, _looking);
    _error = null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final copy = strings.messages;
    final lookingLabel = copy.preferencesEditorIWantToMeet;
    return ListView(
      key: const PageStorageKey('registration-preferences'),
      padding: HistaeTokens.pagePadding,
      children: [
        PreferenceField(
          label: lookingLabel,
          child: Semantics(
            label: lookingLabel,
            child: DropdownButtonFormField<String>(
              key: const Key('registration-looking-for'),
              initialValue: _looking,
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              decoration: const InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              items: [
                DropdownMenuItem(
                  value: '',
                  child: Text(copy.profileStringsNotProvided),
                ),
                for (final entry in ProfileStrings(strings).lookingFor.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => setState(() {
                _looking = value ?? '';
                _changed();
              }),
            ),
          ),
        ),
        PreferenceSlider(
          key: const Key('registration-min-age'),
          label: copy.preferencesEditorMinimumAge,
          valueLabel: copy.registrationAgeValue(_min),
          value: _min,
          minimum: 18,
          maximum: _max,
          onChanged: _looking.isEmpty
              ? null
              : (value) => setState(() {
                  _min = value;
                  _changed();
                }),
        ),
        PreferenceSlider(
          key: const Key('registration-max-age'),
          label: copy.preferencesEditorMaximumAge,
          valueLabel: copy.registrationAgeValue(_max),
          value: _max,
          minimum: _min,
          maximum: 99,
          onChanged: _looking.isEmpty
              ? null
              : (value) => setState(() {
                  _max = value;
                  _changed();
                }),
        ),
        PreferenceSlider(
          key: const Key('registration-distance'),
          label: copy.preferencesEditorMaximumDistanceKm,
          valueLabel: copy.registrationDistanceValue(_distance),
          value: _distance,
          minimum: 1,
          maximum: 500,
          onChanged: _looking.isEmpty
              ? null
              : (value) => setState(() {
                  _distance = value;
                  _changed();
                }),
        ),
        const SizedBox(height: HistaeTokens.contentSpacing),
        Text(copy.registrationSensitiveDraft),
        if (_error case final error?) ...[
          const SizedBox(height: HistaeTokens.textSpacing),
          Semantics(
            liveRegion: true,
            child: Text(strings.clientMessage(error)),
          ),
        ],
        const SizedBox(height: HistaeTokens.contentSpacing),
        HistaeButton(
          key: const Key('registration-next'),
          onPressed: _continue,
          child: Text(copy.registrationContinue),
        ),
      ],
    );
  }

  void _continue() {
    final error = widget.draft.hasPreferences
        ? widget.draft.preferences.validate()
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    FocusScope.of(context).unfocus();
    widget.onContinue();
  }
}
