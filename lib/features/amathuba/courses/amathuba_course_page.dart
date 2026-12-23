import 'dart:math' as math;

import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../app/campus_store.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_select.dart';
import '../../services/uct_web_page.dart';
import '../../today/pins/pin_button.dart';
import '../../today/pins/today_shelf.dart';
import '../amathuba_groups_pane.dart';
import '../amathuba_updates_page.dart';
import '../assignments/amathuba_assignments_pane.dart';
import '../course_labels.dart';
import '../discussions/amathuba_discussions_pane.dart';
import '../learning_blank.dart';
import '../learning_content.dart';
import '../learning_course_components.dart';
import 'course_marks.dart';
import 'course_news.dart';

/// One course. Its cover becomes the header, and its sections share the dock.
class AmathubaCoursePage extends StatelessWidget {
  const AmathubaCoursePage({
    super.key,
    required this.course,
    this.initialTab = 0,
    this.client,
    this.store,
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

  final AmathubaCourse course;
  final int initialTab;
  final AmathubaClient? client;
  final CampusStore? store;

  AmathubaClient get _api => client ?? AmathubaClient.instance;

  /// What opens beside the course on a wide screen, until something else does.
  Widget get _updates => AmathubaUpdatesPage(
    courseId: course.id,
    courseTitle: learningCourseTitle(course),
    client: _api,
    splits: false,
  );

  void _openUpdates(BuildContext context) =>
      RidgeListDetail.open(context, _updates, id: 'updates');

  @override
  Widget build(BuildContext context) {
    // The updates stand beside the course when there is room for them.
    final news = !context.window.splits;
    return RidgeListDetail(
      placeholder: _updates,
      list: DefaultTabController(
        length: _tools.length,
        initialIndex: initialTab.clamp(0, _tools.length - 1),
        animationDuration: context.reduceMotion
            ? Duration.zero
            : RidgeMotion.quick,
        // Reads the size of its pane when an item is open beside it.
        child: Builder(
          builder: (context) => Scaffold(
            body: _CourseViewport(
              header: _header(context),
              panes: (padding) => _panes(padding, news: news),
              tools: _tools,
            ),
          ),
        ),
      ),
    );
  }

  RidgeHeader _header(BuildContext context) {
    final title = learningCourseTitle(course);
    final code = learningCourseCode(course);
    final paint = coursePaintOf(context, course);
    final home = _homeUrl;
    // Without room to spare the link moves into the bar.
    final tight = context.window.short || largeText(context);
    void openHome() => ridgePush(context, UctWebPage(title: title, url: home!));
    final facts = [
      if (code.isNotEmpty) code,
      if (course.semester.isNotEmpty)
        course.semester
      else if (course.year != null)
        '${course.year}',
      if (!course.active) 'Not active',
    ].join(' · ');
    return RidgeHeader(
      title: title,
      subtitle: facts.isEmpty ? null : facts,
      paint: paint,
      seed: courseSeed(course),
      onBack: () => Navigator.maybePop(context),
      actions: [
        if (tight && store != null)
          _more(context, store!, openHome: home == null ? null : openHome)
        else if (tight && home != null)
          RidgeRoundButton(
            icon: PhosphorIconsRegular.globeSimple,
            label: 'Slides and files on Amathuba',
            color: paint.onSolid,
            background: paint.onSolid.withValues(alpha: .16),
            onTap: openHome,
          ),
        RidgeRoundButton(
          icon: PhosphorIconsRegular.megaphoneSimple,
          label: 'Course updates',
          color: paint.onSolid,
          background: paint.onSolid.withValues(alpha: .16),
          onTap: () => _openUpdates(context),
        ),
      ],
      header: tight || home == null && store == null
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(60),
              // Both stay on one line on the narrowest phone too.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  spacing: RidgeSpace.s,
                  children: [
                    if (home != null)
                      Semantics(
                        container: true,
                        button: true,
                        label: _slides,
                        onTap: openHome,
                        excludeSemantics: true,
                        child: RidgeButton(
                          label: store == null ? _slides : 'Slides and files',
                          icon: PhosphorIconsRegular.globeSimple,
                          variant: RidgeButtonStyle.onPaint,
                          small: true,
                          onPressed: openHome,
                        ),
                      ),
                    if (store case final store?)
                      PinCourseToToday(store: store, course: course),
                  ],
                ),
              ),
            ),
    );
  }

  static const _slides = 'Slides and files on Amathuba';

  /// Everything the header has no room for, in words.
  Widget _more(
    BuildContext context,
    CampusStore store, {
    required VoidCallback? openHome,
  }) {
    final paint = coursePaintOf(context, course);
    return RidgeRoundButton(
      icon: PhosphorIconsBold.dotsThree,
      label: 'More for this course',
      color: paint.onSolid,
      background: paint.onSolid.withValues(alpha: .16),
      onTap: () async {
        final shelf = TodayShelf.of(store), pin = shelf.courseOf(course);
        final choice = await showRidgeOptions<String>(
          context,
          title: learningCourseTitle(course),
          options: [
            if (openHome != null)
              const RidgeOption(
                'slides',
                _slides,
                icon: PhosphorIconsRegular.globeSimple,
              ),
            RidgeOption(
              'pin',
              todayPinAction(pinned: shelf.contains(pin)),
              icon: PhosphorIconsRegular.pushPin,
            ),
          ],
        );
        if (!context.mounted) return;
        if (choice == 'slides') openHome?.call();
        if (choice == 'pin') await toggleTodayPin(context, store, pin);
      },
    );
  }

  /// The course's own site. Ridge has no access to its slides and files, so
  /// this is where they are.
  String? get _homeUrl => course.orgUnitId == null
      ? null
      : Uri.https(
          'amathuba.uct.ac.za',
          '/d2l/home/${course.orgUnitId}',
        ).toString();

  List<Widget> _panes(EdgeInsets padding, {required bool news}) => [
    if (course.orgUnitId case final id?) ...[
      AmathubaAssignmentsPane(
        orgUnitId: id,
        courseSeed: courseSeed(course),
        client: _api,
        padding: padding,
        above: news
            ? Builder(
                builder: (context) => CourseNews(
                  courseId: course.id,
                  client: _api,
                  onAll: () => _openUpdates(context),
                ),
              )
            : null,
      ),
      AmathubaDiscussionsPane(
        orgUnitId: id,
        courseSeed: courseSeed(course),
        client: _api,
        padding: padding,
      ),
      AmathubaGroupsPane(
        orgUnitId: id,
        courseSeed: courseSeed(course),
        client: _api,
        padding: padding,
      ),
    ] else
      for (var i = 0; i < 3; i++)
        Padding(
          padding: padding,
          child: const Align(
            alignment: Alignment.topCenter,
            child: LearningBlank(
              title: 'This page didn’t open',
              message: 'Refresh your courses, then open this course again.',
              icon: PhosphorIconsDuotone.linkBreak,
            ),
          ),
        ),
    LearningLoad<List<AmathubaGrade>>(
      embedded: true,
      title: 'Marks',
      initialLoading: const CourseMarksLoading(),
      padding: padding,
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
          course: course,
          store: store,
        ),
      ],
    ),
  ];
}

/// The course's sections under one header that folds with the section on
/// screen. Every section keeps its own scroll position, and swiping between
/// two of them moves the header from one's fold to the other's.
class _CourseViewport extends StatefulWidget {
  const _CourseViewport({
    required this.header,
    required this.panes,
    required this.tools,
  });

  final RidgeHeader header;
  final List<Widget> Function(EdgeInsets padding) panes;
  final List<RidgeDockDestination> tools;

  @override
  State<_CourseViewport> createState() => _CourseViewportState();
}

class _CourseViewportState extends State<_CourseViewport> {
  late final offsets = List.generate(
    widget.tools.length,
    (_) => ValueNotifier(0.0),
  );
  late TabController tabs;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    tabs = DefaultTabController.of(context);
  }

  @override
  void dispose() {
    for (final offset in offsets) {
      offset.dispose();
    }
    super.dispose();
  }

  bool _scrolled(int index, ScrollMetrics metrics, int depth) {
    if (depth == 0 && metrics.axis == Axis.vertical) {
      offsets[index].value = math.max(
        0,
        metrics.pixels - metrics.minScrollExtent,
      );
    }
    return false;
  }

  /// How far the header is folded, between the two sections in view.
  double _shrink(double range) {
    double of(int index) => offsets[index].value.clamp(0, range);
    final position = tabs.animation!.value.clamp(0, offsets.length - 1.0);
    if (tabs.indexIsChanging) {
      final from = tabs.previousIndex, to = tabs.index;
      final progress = ((position - from) / (to - from)).clamp(0.0, 1.0);
      return of(from) + (of(to) - of(from)) * progress;
    }
    final left = position.floor(), right = position.ceil();
    return of(left) + (of(right) - of(left)) * (position - left);
  }

  @override
  Widget build(BuildContext context) {
    final fold = widget.header.foldOf(context);
    final open = fold.open, folded = fold.folded;
    final media = MediaQuery.of(context);
    final typing = media.viewInsets.bottom > 0;
    final padding = ridgeGutters(context).copyWith(
      top: open + RidgeSpace.l,
      bottom: RidgeDock.contentClearance + media.padding.bottom,
    );
    return Stack(
      children: [
        Positioned.fill(
          // Refresh feedback shows below the header instead of on it.
          child: MediaQuery(
            data: media.copyWith(padding: media.padding.copyWith(top: open)),
            child: AnimatedBuilder(
              animation: Listenable.merge([tabs, tabs.animation!]),
              builder: (context, child) => RidgeDockLayout(
                // During a swipe TabBarView can keep its old index until the
                // scroll settles. Highlight the page nearest the center.
                index: tabs.indexIsChanging
                    ? tabs.index
                    : tabs.animation!.value.round().clamp(
                        0,
                        widget.tools.length - 1,
                      ),
                onSelect: tabs.animateTo,
                destinations: widget.tools,
                scrollDepth: 1,
                showDock: !typing,
                child: child!,
              ),
              child: TabBarView(
                children: [
                  for (final (index, pane) in widget.panes(padding).indexed)
                    NotificationListener<ScrollMetricsNotification>(
                      onNotification: (n) =>
                          _scrolled(index, n.metrics, n.depth),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (n) =>
                            _scrolled(index, n.metrics, n.depth),
                        child: pane,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: Listenable.merge([tabs.animation!, ...offsets]),
          builder: (context, _) => Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _DragThrough(
              solid: folded,
              child: fold.at(context, open - _shrink(open - folded)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lets a drag that starts on the open part of the header scroll the section
/// underneath. The bar at the top, [solid] high, keeps its touches.
class _DragThrough extends SingleChildRenderObjectWidget {
  const _DragThrough({required this.solid, required super.child});

  final double solid;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDragThrough(solid);

  @override
  void updateRenderObject(BuildContext context, _RenderDragThrough object) =>
      object.solid = solid;
}

class _RenderDragThrough extends RenderProxyBox {
  _RenderDragThrough(this.solid);

  double solid;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      super.hitTest(result, position: position) && position.dy < solid;
}
