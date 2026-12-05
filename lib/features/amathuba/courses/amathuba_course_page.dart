import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_navigation.dart';
import '../amathuba_groups_pane.dart';
import '../amathuba_updates_page.dart';
import '../assignments/amathuba_assignments_pane.dart';
import '../course_labels.dart';
import '../discussions/amathuba_discussions_pane.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import 'course_marks.dart';

class AmathubaCoursePage extends StatelessWidget {
  const AmathubaCoursePage({
    super.key,
    required this.course,
    this.initialTab = 0,
    this.client,
  });

  static const _tools = <RidgeDockDestination>[
    (
      index: 0,
      label: 'Assignments',
      icon: PhosphorIconsRegular.clipboardText,
      selectedIcon: PhosphorIconsFill.clipboardText,
    ),
    (
      index: 1,
      label: 'Discussions',
      icon: PhosphorIconsRegular.chats,
      selectedIcon: PhosphorIconsFill.chats,
    ),
    (
      index: 2,
      label: 'Groups',
      icon: PhosphorIconsRegular.usersThree,
      selectedIcon: PhosphorIconsFill.usersThree,
    ),
    (
      index: 3,
      label: 'Marks',
      icon: PhosphorIconsRegular.chartBar,
      selectedIcon: PhosphorIconsFill.chartBar,
    ),
  ];
  static const _toolPadding = EdgeInsets.fromLTRB(
    22,
    26,
    22,
    RidgeDock.contentClearance,
  );

  final AmathubaCourse course;
  final int initialTab;
  final AmathubaClient? client;

  AmathubaClient get _api => client ?? AmathubaClient.instance;

  @override
  Widget build(BuildContext context) {
    final title = learningCourseTitle(course);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final cover = courseCoverColor(context);
    const coverInk = RidgeColors.cream;
    const titleSize = 26.0;
    final toolbarHeight =
        (MediaQuery.textScalerOf(context).scale(titleSize) + 12).clamp(
          48.0,
          double.infinity,
        );
    return DefaultTabController(
      length: _tools.length,
      initialIndex: initialTab.clamp(0, _tools.length - 1),
      animationDuration: context.reduceMotion
          ? Duration.zero
          : RidgeMotion.quick,
      child: Scaffold(
        body: _CourseViewport(
          typing: typing,
          cover: cover,
          header: AppBar(
            primary: false,
            toolbarHeight: toolbarHeight,
            titleSpacing: 8,
            centerTitle: false,
            backgroundColor: cover,
            foregroundColor: coverInk,
            leading: const BackButton(color: coverInk),
            title: Tooltip(
              message: title,
              excludeFromSemantics: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RidgeType.display(titleSize, color: coverInk),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Course updates',
                icon: const Icon(Icons.notifications_none_rounded),
                onPressed: () => ridgePush(
                  context,
                  AmathubaUpdatesPage(
                    courseId: course.id,
                    courseTitle: title,
                    client: _api,
                  ),
                ),
              ),
            ],
          ),
          child: Builder(
            builder: (context) {
              final controller = DefaultTabController.of(context);
              final position = controller.animation!;
              return AnimatedBuilder(
                animation: Listenable.merge([controller, position]),
                builder: (context, child) {
                  // During a swipe TabBarView can keep its old index until
                  // the scroll settles. Highlight the page nearest the center.
                  final index = controller.indexIsChanging
                      ? controller.index
                      : position.value.round().clamp(0, _tools.length - 1);
                  return RidgeDockLayout(
                    index: index,
                    onSelect: (index) => controller.animateTo(index),
                    destinations: _tools,
                    scrollDepth: 1,
                    showDock: !typing,
                    child: child!,
                  );
                },
                child: TabBarView(
                  children: [
                    if (course.orgUnitId case final id?) ...[
                      AmathubaAssignmentsPane(
                        orgUnitId: id,
                        client: _api,
                        padding: _toolPadding,
                      ),
                      AmathubaDiscussionsPane(
                        orgUnitId: id,
                        client: _api,
                        padding: _toolPadding,
                      ),
                      AmathubaGroupsPane(
                        orgUnitId: id,
                        client: _api,
                        padding: _toolPadding,
                      ),
                    ] else ...[
                      for (var i = 0; i < 3; i++)
                        const Padding(
                          padding: _toolPadding,
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: CourseEmpty(
                              'Course tools unavailable',
                              'Refresh your courses to try loading the Amathuba course address again.',
                              icon: Icons.menu_book_outlined,
                            ),
                          ),
                        ),
                    ],
                    LearningLoad<List<AmathubaGrade>>(
                      embedded: true,
                      title: 'Marks & feedback',
                      initialLoading: const CourseMarksLoading(),
                      padding: _toolPadding,
                      load: course.gradesEnabled
                          ? () => _api.grades(course.id)
                          : () async => [],
                      loadInitial: course.gradesEnabled
                          ? () => _api.grades(course.id, preferCached: true)
                          : null,
                      content: (grades) => [
                        CourseMarks(
                          grades: grades,
                          enabled: course.gradesEnabled,
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CourseViewport extends StatefulWidget {
  const _CourseViewport({
    required this.header,
    required this.child,
    required this.typing,
    required this.cover,
  });

  final Widget header;
  final Widget child;
  final bool typing;
  final Color cover;

  @override
  State<_CourseViewport> createState() => _CourseViewportState();
}

class _CourseViewportState extends State<_CourseViewport> {
  bool collapsed = false;
  double upwardTravel = 0;

  bool _onScroll(ScrollNotification notification) {
    // Only the active tool's list, one viewport inside the tab pager.
    final metrics = notification.metrics;
    if (widget.typing ||
        notification.depth != 1 ||
        metrics.axis != Axis.vertical) {
      return false;
    }

    final offset = metrics.pixels - metrics.minScrollExtent;
    if (notification is ScrollStartNotification) upwardTravel = 0;
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (notification.dragDetails != null) {
        upwardTravel = delta < 0 ? upwardTravel - delta : 0;
      }
      if (!collapsed && delta > 0 && offset >= 12) {
        setState(() => collapsed = true);
      } else if (collapsed &&
          delta < 0 &&
          (offset <= 4 || upwardTravel >= 12)) {
        setState(() => collapsed = false);
      }
    } else if (collapsed &&
        notification is OverscrollNotification &&
        notification.overscroll < 0 &&
        offset <= 4) {
      setState(() => collapsed = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TweenAnimationBuilder<double>(
        tween: Tween(end: collapsed || widget.typing ? 0 : 1),
        duration: context.reduceMotion || widget.typing
            ? Duration.zero
            : RidgeMotion.standard,
        curve: RidgeMotion.curve,
        child: widget.header,
        builder: (context, progress, child) {
          final background = Color.lerp(
            context.rc.canvas,
            widget.cover,
            progress,
          )!;
          final dark =
              ThemeData.estimateBrightnessForColor(background) ==
              Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                    .copyWith(statusBarColor: Colors.transparent),
            child: ColoredBox(
              color: background,
              child: Padding(
                padding: EdgeInsets.only(
                  top: MediaQuery.paddingOf(context).top,
                ),
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: progress,
                    child: FractionalTranslation(
                      translation: Offset(0, -.18 * (1 - progress)),
                      child: Opacity(opacity: progress, child: child),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
      ),
    ],
  );
}
