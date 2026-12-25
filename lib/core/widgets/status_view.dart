import 'package:material_ui/material_ui.dart';

import '../theme/histae_tokens.dart';

class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.info_outline,
    this.action,
    this.reference,
  });
  final String title;
  final String message;
  final IconData icon;
  final Widget? action;
  final String? reference;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(
            icon,
            size: 28,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
      const SizedBox(height: HistaeTokens.sectionSpacing),
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
      ),
      const SizedBox(height: HistaeTokens.textSpacing),
      Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      if (action != null) ...[
        const SizedBox(height: HistaeTokens.sectionSpacing),
        action!,
      ],
      if (reference != null) ...[
        const SizedBox(height: HistaeTokens.sectionSpacing),
        SelectableText(
          reference!,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ],
  );
}
