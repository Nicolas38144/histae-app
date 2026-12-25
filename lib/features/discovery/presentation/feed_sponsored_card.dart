import 'package:material_ui/material_ui.dart';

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
  double _upwardDrag = 0;

  bool get _readyToPass => _upwardDrag >= HistaeTokens.feedPassDragThreshold;

  void _trackDrag(double distance) {
    final ready = distance >= HistaeTokens.feedPassDragThreshold;
    if (ready == _readyToPass) {
      _upwardDrag = distance;
      return;
    }
    setState(() => _upwardDrag = distance);
  }

  @override
  Widget build(BuildContext context) {
    final text = AppStrings.of(context).messages;
    final passButton = _readyToPass
        ? HistaeButton.icon
        : HistaeButton.outlinedIcon;
    return Listener(
      // Flutter can finish an accepted drag when its pointer is cancelled.
      onPointerCancel: (_) => _trackDrag(0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) =>
            _trackDrag(_upwardDrag - (details.primaryDelta ?? 0)),
        onVerticalDragEnd: (_) {
          final pass = _readyToPass;
          _trackDrag(0);
          if (pass) widget.onPass();
        },
        onVerticalDragCancel: () => _trackDrag(0),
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
                    child: passButton(
                      onPressed: widget.onPass,
                      icon: const Icon(Icons.arrow_upward),
                      label: Text(
                        _readyToPass
                            ? text.feedProfileCardReleaseToPass
                            : text.feedSponsoredCardPass,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
