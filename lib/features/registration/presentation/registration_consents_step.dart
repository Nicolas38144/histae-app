import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/histae_button.dart';
import '../../consents/domain/consent_state.dart';
import '../../consents/presentation/consent_strings.dart';
import '../../consents/presentation/legal_reader.dart';
import '../application/registration_controller.dart';

class RegistrationConsentsStep extends StatefulWidget {
  const RegistrationConsentsStep({
    super.key,
    required this.controller,
    required this.onContinue,
  });
  final RegistrationController controller;
  final VoidCallback onContinue;

  @override
  State<RegistrationConsentsStep> createState() =>
      _RegistrationConsentsStepState();
}

class _RegistrationConsentsStepState extends State<RegistrationConsentsStep> {
  bool _openFailed = false;

  Future<void> _open(PublicConsent consent) async {
    final opened = await readLegalDocument(
      context,
      widget.controller.session,
      consent,
    );
    if (mounted) setState(() => _openFailed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final strings = AppStrings.of(context);
    return ListView(
      key: const PageStorageKey('registration-consents'),
      padding: HistaeTokens.pagePadding,
      children: [
        Text(strings.messages.registrationConsentIntro),
        const SizedBox(height: HistaeTokens.contentSpacing),
        if (controller.loadingDocuments)
          LinearProgressIndicator(semanticsLabel: strings.actionInProgress),
        if (controller.failure case final failure?) ...[
          Semantics(
            liveRegion: true,
            child: Text(strings.authFailure(failure)),
          ),
          const SizedBox(height: HistaeTokens.textSpacing),
          HistaeButton.outlined(
            onPressed:
                controller.loadingDocuments || controller.retrySeconds > 0
                ? null
                : controller.loadDocuments,
            child: Text(
              controller.retrySeconds > 0
                  ? strings.retryIn(controller.retrySeconds)
                  : strings.retry,
            ),
          ),
        ],
        if (_openFailed) Text(strings.openDocumentError),
        for (final consent in controller.documents) _documentCard(consent),
        const SizedBox(height: HistaeTokens.contentSpacing),
        HistaeButton(
          key: const Key('registration-next'),
          onPressed: !controller.saving && controller.canContinueFromConsents
              ? widget.onContinue
              : null,
          child: Text(
            controller.needsSex
                ? strings.messages.discoveryEnterSex
                : strings.messages.registrationContinue,
          ),
        ),
      ],
    );
  }

  Widget _documentCard(PublicConsent consent) {
    final controller = widget.controller;
    final strings = AppStrings.of(context);
    final type = consent.type;
    final label = switch (type) {
      ConsentType.terms || ConsentType.privacy => strings.consentLabel(type),
      ConsentType.sensitive => strings.messages.registrationSensitiveConsent,
      ConsentType.location => strings.messages.registrationLocationConsent,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: HistaeTokens.contentSpacing,
          vertical: HistaeTokens.labelSpacing,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              key: Key(type.wireName),
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              value: controller.choice(type),
              onChanged: controller.loadingDocuments || controller.saving
                  ? null
                  : (value) => controller.setChoice(type, value ?? false),
            ),
            HistaeButton.text(
              onPressed: () => _open(consent),
              child: Text(strings.readDocument),
            ),
          ],
        ),
      ),
    );
  }
}
