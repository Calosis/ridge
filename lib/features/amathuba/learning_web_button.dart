import 'package:material_ui/material_ui.dart';

import '../../ui/ridge_navigation.dart';
import '../services/uct_web_page.dart';

class LearningWebButton extends StatelessWidget {
  const LearningWebButton({
    super.key,
    required this.orgUnitId,
    required this.tool,
  });

  final String orgUnitId;
  final String tool;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        label: Text('Open $tool in Amathuba'),
        icon: const Icon(Icons.open_in_new, size: 16),
        onPressed: () => ridgePush(
          context,
          UctWebPage(
            title: tool,
            url: Uri.https(
              'amathuba.uct.ac.za',
              switch (tool) {
                'Assignments' => '/d2l/lms/dropbox/user/folders_list.d2l',
                'Discussions' => '/d2l/le/$orgUnitId/discussions/List',
                'Groups' => '/d2l/lms/group/user_group_list.d2l',
                _ => '/d2l/home/$orgUnitId',
              },
              {'ou': orgUnitId},
            ).toString(),
          ),
        ),
      ),
    ),
  );
}
