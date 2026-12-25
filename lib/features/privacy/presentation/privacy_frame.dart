import 'package:material_ui/material_ui.dart';

import '../../../core/theme/histae_tokens.dart';
import '../../../core/widgets/histae_scaffold.dart';

class PrivacyFrame extends StatelessWidget {
  const PrivacyFrame({
    super.key,
    required this.title,
    required this.children,
    this.itemCount = 0,
    this.itemBuilder,
  }) : assert(itemCount == 0 || itemBuilder != null);
  final int itemCount;
  final IndexedWidgetBuilder? itemBuilder;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => HistaeScaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView.builder(
            padding: HistaeTokens.pagePadding,
            itemCount: children.length + itemCount,
            itemBuilder: (context, index) => index < children.length
                ? children[index]
                : itemBuilder!(context, index - children.length),
          ),
        ),
      ),
    ),
  );
}
