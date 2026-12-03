import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/histae_button.dart';

class FeedSponsoredCard extends StatefulWidget {
  const FeedSponsoredCard({
    super.key,
    required this.creative,
    required this.onPass,
  });

  final Widget creative;
  final VoidCallback onPass;

  @override
  State<FeedSponsoredCard> createState() => _FeedSponsoredCardState();
}

class _FeedSponsoredCardState extends State<FeedSponsoredCard> {
  double _drag = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragStart: (_) => _drag = 0,
    onVerticalDragUpdate: (details) => _drag += details.primaryDelta ?? 0,
    onVerticalDragEnd: (_) {
      if (_drag <= -64) widget.onPass();
    },
    child: Card(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: HistaeTokens.panelGradient(context),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: SizedBox(
                      width: double.infinity,
                      height: 380,
                      child: widget.creative,
                    ),
                  ),
                ),
              ),
              Center(
                child: HistaeButton.outlinedIcon(
                  onPressed: widget.onPass,
                  icon: const Icon(Icons.arrow_upward),
                  label: Text(
                    AppStrings.of(context).messages.feedSponsoredCardPass,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
