import 'package:material_ui/material_ui.dart';

import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';

class ContentStatus extends StatelessWidget {
  const ContentStatus({super.key, required this.content});

  final UctContent content;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: content,
    builder: (context, _) => Column(
      children: [
        if (content.error != null)
          RidgeNote(
            content.error!,
            action: 'Refresh',
            onAction: () => content.refresh(force: true),
          ),
        if (content.loading)
          const RidgeLoader()
        else if (content.features.isNotEmpty)
          Text(
            content.updatedAt == null
                ? 'Published UCT content · offline copy'
                : 'Updated ${shortDate(content.updatedAt!)} · refreshes automatically',
            style: TextStyle(fontSize: 11.5, color: context.rc.ink2),
            textAlign: TextAlign.center,
          ),
      ],
    ),
  );
}
