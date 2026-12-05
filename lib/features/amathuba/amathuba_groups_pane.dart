import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/course_tools_api.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';
import 'learning_content.dart';
import 'learning_course_components.dart';
import 'learning_web_button.dart';

class AmathubaGroupsPane extends StatefulWidget {
  const AmathubaGroupsPane({
    super.key,
    required this.orgUnitId,
    this.client,
    this.padding = coursePagePadding,
  });

  final String orgUnitId;
  final AmathubaClient? client;
  final EdgeInsetsGeometry padding;

  @override
  State<AmathubaGroupsPane> createState() => _GroupsState();
}

class _GroupsState extends State<AmathubaGroupsPane>
    with AutomaticKeepAliveClientMixin {
  AmathubaClient get api => widget.client ?? AmathubaClient.instance;

  final scroll = ScrollController();
  AmathubaGroupList? data;
  bool busy = false;
  String? error;
  String? notice;
  bool? browsing;
  String query = '';
  String category = '';
  bool placesOnly = false;

  @override
  bool get wantKeepAlive => true;

  void _showBrowse(bool value) {
    browsing = value;
    query = '';
    category = '';
    placesOnly = false;
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (busy) return;

    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await api.courseGroups(widget.orgUnitId);
      if (mounted) setState(() => data = result);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = learningError(e);
          data = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(AmathubaGroup group, {required bool leave}) async {
    if (busy) return;
    if (leave) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Leave ${group.name}?'),
          content: const Text(
            'You will leave this course group. Rejoining depends on available places and the course’s enrolment rules.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Leave group'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || busy) return;
    }
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    var success = false;
    try {
      if (leave) {
        await api.leaveCourseGroup(widget.orgUnitId, group);
      } else {
        await api.joinCourseGroup(widget.orgUnitId, group);
      }
      success = true;
      if (mounted) {
        setState(() {
          notice = leave
              ? 'You left ${group.name}.'
              : 'You joined ${group.name}.';
          if (!leave) _showBrowse(false);
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = learningError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (success && mounted) {
      if (scroll.hasClients) scroll.jumpTo(0);
      await refresh();
    }
  }

  Widget _groupRow(
    AmathubaGroup group, {
    required bool mine,
    String? categoryLabel,
  }) {
    final canLeave =
        data?.categories[group.categoryId]?.canSelfEnroll(DateTime.now()) ==
        true;
    final colors = context.rc;
    final canChange = mine ? canLeave : !group.full;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RidgeGlyph(
            Icons.people_outline_rounded,
            color: colors.fynbos,
            size: 36,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (categoryLabel != null) ...[
                  CourseMeta(categoryLabel),
                  const SizedBox(height: 4),
                ],
                Text(
                  group.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                if (group.members != null || !mine) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (group.members != null)
                        CourseMeta(
                          '${group.members} ${group.members == 1 ? 'member' : 'members'}',
                        ),
                      if (!mine)
                        CourseMeta(
                          group.full ? 'Full' : 'Open for enrolment',
                          color: group.full ? colors.ink2 : colors.fynbos,
                        ),
                    ],
                  ),
                ],
                if (group.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  nativeLearningHtml(context, group.description),
                ],
                if (mine && !canLeave) ...[
                  const SizedBox(height: 7),
                  const CourseMeta(
                    'Leaving is unavailable in the app.',
                    icon: Icons.lock_outline,
                  ),
                ],
                if (canChange) ...[
                  const SizedBox(height: 7),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                    ),
                    onPressed: busy || error != null
                        ? null
                        : () => change(group, leave: mine),
                    child: Text(mine ? 'Leave group' : 'Join group'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _groupBrowser(BuildContext context, AmathubaGroupList value) {
    final viewAvailable = browsing ?? value.mine.isEmpty;
    final groups = viewAvailable ? value.available : value.mine;
    final categories = {
      for (final group in groups)
        group.categoryId:
            value.categories[group.categoryId]?.name ?? group.category,
    };
    final visible = groups.where(
      (group) =>
          (category.isEmpty || category == group.categoryId) &&
          (!viewAvailable || !placesOnly || !group.full) &&
          learningMatches(query, [
            group.name,
            categories[group.categoryId]!,
            plainText(group.description),
          ]),
    );
    final sections = <String, List<AmathubaGroup>>{};
    for (final group in visible) {
      sections.putIfAbsent(group.categoryId, () => []).add(group);
    }
    final failed = viewAvailable ? value.availableError : value.categoryError;
    return [
      CourseToolHeading(
        'Groups',
        searchHint: 'Search by group or category',
        query: query,
        onSearch: groups.isNotEmpty || query.isNotEmpty
            ? (value) => setState(() => query = value)
            : null,
      ),
      if (MediaQuery.textScalerOf(context).scale(13) <= 23)
        RidgeSegment<bool>(
          value: viewAvailable,
          values: const {false: 'Your groups', true: 'Find a group'},
          onChanged: (browse) {
            if (browse != viewAvailable) setState(() => _showBrowse(browse));
          },
        )
      else
        Wrap(
          spacing: 8,
          children: [
            for (final (browse, title) in [
              (false, 'Your groups'),
              (true, 'Find a group'),
            ])
              RidgeChip(
                title,
                selected: viewAvailable == browse,
                onSelected: () {
                  if (browse != viewAvailable) {
                    setState(() => _showBrowse(browse));
                  }
                },
              ),
          ],
        ),
      if (failed != null) CourseNotice(failed),
      if (categories.length > 1 ||
          category.isNotEmpty ||
          (viewAvailable && groups.any((g) => g.full))) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (categories.length > 1 || category.isNotEmpty)
              RidgeSelect<String>(
                label: 'Group category',
                compact: true,
                value: category,
                options: [
                  const RidgeOption('', 'All categories'),
                  for (final item in categories.entries)
                    RidgeOption(item.key, item.value),
                  if (category.isNotEmpty && !categories.containsKey(category))
                    RidgeOption(category, 'Previous category'),
                ],
                onChanged: (value) => setState(() => category = value),
              ),
            if (viewAvailable && (placesOnly || groups.any((g) => g.full)))
              RidgeChip(
                'Places available',
                selected: placesOnly,
                onSelected: () => setState(() => placesOnly = !placesOnly),
              ),
          ],
        ),
      ],
      if (viewAvailable)
        for (final section in sections.entries) ...[
          CourseSection(categories[section.key]!, count: section.value.length),
          CourseRuleList(
            rows: [
              for (final group in section.value) _groupRow(group, mine: false),
            ],
          ),
        ]
      else if (sections.isNotEmpty) ...[
        const SizedBox(height: 20),
        CourseRuleList(
          rows: [
            for (final section in sections.entries)
              for (final group in section.value)
                _groupRow(
                  group,
                  mine: true,
                  categoryLabel: categories[section.key],
                ),
          ],
        ),
      ],
      if (sections.isEmpty && (!viewAvailable || failed == null))
        CourseEmpty(
          groups.isNotEmpty
              ? 'No matching groups'
              : viewAvailable
              ? 'No groups to join'
              : 'No group memberships yet',
          groups.isNotEmpty
              ? 'Try a different search or change your filters.'
              : viewAvailable
              ? 'Your lecturer may assign groups or open enrolment later.'
              : 'Open Find a group to see available places.',
          icon: Icons.group_outlined,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: widget.padding,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (data == null) const CourseToolHeading('Groups'),
            if (notice != null)
              CourseNotice(notice!, icon: Icons.check_circle_outline),
            if (error != null) ...[
              CourseNotice(error!),
              TextButton(
                onPressed: busy ? null : refresh,
                child: const Text('Refresh groups'),
              ),
            ],
            if (busy) const Center(child: RidgeLoader()),
            if (data case final value?) ..._groupBrowser(context, value),
            LearningWebButton(orgUnitId: widget.orgUnitId, tool: 'Groups'),
          ],
        ),
      ),
    );
  }
}
