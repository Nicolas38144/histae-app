import 'package:material_ui/material_ui.dart';

import '../theme/histae_tokens.dart';

/// A shared heading and optional value for registration and saved preferences.
class PreferenceField extends StatelessWidget {
  const PreferenceField({
    super.key,
    required this.label,
    required this.child,
    this.valueLabel,
  });

  final String label;
  final String? valueLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.6),
            width: 0.5,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: HistaeTokens.contentSpacing,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: HistaeTokens.textSpacing,
              runSpacing: HistaeTokens.labelSpacing,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (valueLabel case final value?)
                  Text(
                    value,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: HistaeTokens.labelSpacing),
            child,
          ],
        ),
      ),
    );
  }
}
