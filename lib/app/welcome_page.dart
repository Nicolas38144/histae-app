import 'package:material_ui/material_ui.dart';

import '../core/l10n/app_strings.dart';
import '../core/l10n/language_picker.dart';
import '../core/theme/histae_tokens.dart';
import '../core/widgets/connection_artwork.dart';
import '../core/widgets/histae_button.dart';
import '../core/widgets/histae_scaffold.dart';
import '../core/widgets/histae_wordmark.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/presentation/otp_page.dart';
import '../features/privacy/presentation/privacy_strings.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, this.session, this.onRegister});
  final SessionController? session;
  final VoidCallback? onRegister;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return HistaeScaffold(
      appBar: AppBar(
        title: const HistaeWordmark(),
        actions: const [LanguageButton()],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: HistaeTokens.pagePadding,
              children: [
                const SizedBox(height: HistaeTokens.textSpacing),
                Semantics(
                  header: true,
                  child: Text(
                    strings.welcomeTitle,
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                ),
                const SizedBox(height: HistaeTokens.contentSpacing),
                Text(
                  strings.welcomeBody,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: HistaeTokens.sectionSpacing),
                if (session case final auth?) ...[
                  if (auth.notice != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        sessionNotice(AppStrings.of(context), auth.notice),
                      ),
                    ),
                  if (auth.failure case final failure?)
                    Text(strings.authFailure(failure)),
                  HistaeButton(
                    onPressed: onRegister,
                    child: Text(strings.createAccount),
                  ),
                  HistaeButton.outlined(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => OtpPage(session: auth),
                      ),
                    ),
                    child: Text(strings.existingAccount),
                  ),
                ],
                const SizedBox(height: HistaeTokens.sectionSpacing),
                const ConnectionArtwork(),
                const SizedBox(height: HistaeTokens.contentSpacing),
                Text(
                  AppStrings.of(context)
                      .messages
                      .welcomePageTimeReciprocityConsent,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: HistaeTokens.textSpacing),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
