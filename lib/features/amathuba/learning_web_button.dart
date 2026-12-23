import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/amathuba/org_unit.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../services/uct_web_page.dart';

/// Opens a course tool on the Amathuba website, inside Ridge.
class LearningWebButton extends StatelessWidget {
  const LearningWebButton({
    super.key,
    required this.orgUnitId,
    required this.tool,
    this.label,
    this.padding = const EdgeInsets.only(top: RidgeSpace.l),
  }) : primary = true,
       bare = false,
       detail = null;

  /// The same as a row, for when it is not the page's main action. It has a
  /// surface of its own unless it is [bare], inside a card or a group.
  const LearningWebButton.row({
    super.key,
    required this.orgUnitId,
    required this.tool,
    this.detail,
    this.bare = false,
  }) : primary = false,
       label = null,
       padding = const EdgeInsets.only(top: RidgeSpace.l);

  /// Without a course the start page of Amathuba opens.
  final OrgUnit? orgUnitId;
  final String tool;
  final String? label;
  final String? detail;

  /// The page's one main action, at full width.
  final bool primary;
  final bool bare;
  final EdgeInsets padding;

  void _open(BuildContext context) => ridgePush(
    context,
    UctWebPage(
      title: orgUnitId == null ? 'Amathuba' : tool,
      url: Uri.https('amathuba.uct.ac.za', switch (tool) {
        _ when orgUnitId == null => '/d2l/home',
        'Assignments' => '/d2l/lms/dropbox/user/folders_list.d2l',
        'Announcements' => '/d2l/lms/news/main.d2l',
        'Discussions' => '/d2l/le/$orgUnitId/discussions/List',
        'Groups' => '/d2l/lms/group/user_group_list.d2l',
        _ => '/d2l/home/$orgUnitId',
      }, orgUnitId == null ? null : {'ou': '$orgUnitId'}).toString(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final label =
        this.label ??
        (orgUnitId == null ? 'Open Amathuba' : 'Open $tool in Amathuba');
    if (primary) {
      return Padding(
        padding: padding,
        child: RidgeButton(
          label: label,
          icon: PhosphorIconsRegular.globeSimple,
          expand: true,
          onPressed: () => _open(context),
        ),
      );
    }
    final row = RidgeRow(
      title: label,
      subtitle: detail,
      subtitleLines: 4,
      icon: PhosphorIconsDuotone.browser,
      onTap: () => _open(context),
    );
    return bare
        ? row
        : Padding(
            padding: padding,
            child: RidgeGroup(children: [row]),
          );
  }
}
