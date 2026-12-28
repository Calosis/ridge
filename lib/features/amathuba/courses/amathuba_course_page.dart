import 'dart:math' as math;

import 'package:flutter/rendering.dart'
    show BoxHitTestResult, RenderProxyBox, ScrollDirection;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../app/campus_store.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/subjects/course_scene.dart';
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
              pane: (index, padding) => _panes(padding, news: news)[index],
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
      // The picture of the cover that this page grew out of.
      scene: RidgeHeaderScene(
        // Low enough that each section has the larger part of the screen.
        height: (MediaQuery.sizeOf(context).width * .23).clamp(84, 150),
        builder: (context, clear) =>
            CourseScene(courseSeed(course), words: clear),
      ),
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
              place: LearningPlace.failed,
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
/// screen. Every section keeps its own scroll position. One that is opened
/// while the header is folded starts below it, so that the header stays as it
/// is and only its own section moves it.
class _CourseViewport extends StatefulWidget {
  const _CourseViewport({
    required this.header,
    required this.pane,
    required this.tools,
  });

  final RidgeHeader header;
  final Widget Function(int index, EdgeInsets padding) pane;
  final List<RidgeDockDestination> tools;

  @override
  State<_CourseViewport> createState() => _CourseViewportState();
}

class _CourseViewportState extends State<_CourseViewport> {
  late final offsets = List.generate(
    widget.tools.length,
    (_) => ValueNotifier(0.0),
  );

  /// Each section, once it has been on screen.
  late final _views = List<ScrollableState?>.filled(widget.tools.length, null);

  /// How far a section was scrolled for the header to stay as it is. 0 from
  /// the moment somebody scrolls it.
  late final _held = List.filled(widget.tools.length, 0.0);

  /// Space at the end of a section that is too short to be scrolled so far,
  /// and whether it still has to be laid out. It doesn't come with the
  /// sections, because a TabBarView on its way takes no new ones.
  late final _room = List.generate(
    widget.tools.length,
    (_) => ValueNotifier(0.0),
  );
  late final _waits = List.filled(widget.tools.length, false);

  /// The section that the header goes by.
  int _shown = 0;
  bool _between = false;
  double _range = 0;
  TabController? _tabs;
  TabController get tabs => _tabs!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.of(context);
    if (tabs == _tabs) return;
    _tabs?.removeListener(_moved);
    _tabs?.animation?.removeListener(_moved);
    _tabs = tabs
      ..addListener(_moved)
      ..animation!.addListener(_moved);
    _shown = tabs.index;
  }

  @override
  void dispose() {
    _tabs?.removeListener(_moved);
    _tabs?.animation?.removeListener(_moved);
    for (final value in [...offsets, ..._room]) {
      value.dispose();
    }
    super.dispose();
  }

  void _moved() {
    final position = tabs.animation!.value;
    if (position != position.roundToDouble()) {
      _between = true;
      _hold();
    } else if (!tabs.indexIsChanging) {
      // With less motion the next section is there at once.
      if (!_between && position.round() != _shown) _hold();
      _between = false;
      _shown = position.round();
    }
  }

  /// The other sections take over how far the header is folded. One that
  /// somebody scrolled further keeps its place.
  void _hold() {
    final folded = _foldBy(_shown);
    for (var i = 0; i < offsets.length; i++) {
      if (i == _shown || _held[i] == 0 && offsets[i].value >= folded) continue;
      _held[i] = folded;
      if (folded > 0) {
        _align(i);
      } else if (_views[i] case final view? when view.mounted) {
        view.position.jumpTo(0);
      }
    }
  }

  /// Scrolls a section to where it is held, as soon as it is long enough.
  void _align(int index) {
    final view = _views[index];
    if (_waits[index] || view == null || !view.mounted) return;
    final position = view.position;
    if (!position.hasContentDimensions) return;

    final own = position.maxScrollExtent - _room[index].value;
    final needed = math.max(0.0, _foldBy(index) - own);
    if ((needed - _room[index].value).abs() > .5) {
      _room[index].value = needed;
      _waits[index] = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _waits[index] = false;
        _align(index);
      });
      return;
    }
    final held = _held[index];
    if (held > 0 && (position.pixels - held).abs() > .5) position.jumpTo(held);
  }

  /// A section was laid out, for the first time or with other content.
  bool _measured(int index, ScrollMetricsNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    _views[index] = Scrollable.maybeOf(n.context);
    _follow(index, n.metrics);
    if (_held[index] > 0 || _room[index].value > 0) _align(index);
    return false;
  }

  bool _scrolled(int index, ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    // Not when the list moves by itself, because its content got shorter.
    if (n is UserScrollNotification && n.direction != ScrollDirection.idle) {
      _held[index] = 0;
    }
    _follow(index, n.metrics);
    return false;
  }

  void _follow(int index, ScrollMetrics metrics) => offsets[index].value = math
      .max(0, metrics.pixels - metrics.minScrollExtent);

  double _foldBy(int index) =>
      math.max(offsets[index].value, _held[index]).clamp(0, _range);

  /// How far the header is folded, between the two sections in view.
  double get _shrink {
    final position = tabs.animation!.value.clamp(0, offsets.length - 1.0);
    if (tabs.indexIsChanging) {
      final from = tabs.previousIndex, to = tabs.index;
      final progress = ((position - from) / (to - from)).clamp(0.0, 1.0);
      return _foldBy(from) + (_foldBy(to) - _foldBy(from)) * progress;
    }
    final left = position.floor(), right = position.ceil();
    return _foldBy(left) + (_foldBy(right) - _foldBy(left)) * (position - left);
  }

  @override
  Widget build(BuildContext context) {
    final fold = widget.header.foldOf(context);
    final open = fold.open, folded = fold.folded;
    _range = open - folded;
    final media = MediaQuery.of(context);
    final typing = media.viewInsets.bottom > 0;
    final padding = ridgeGutters(context).copyWith(
      top: open + RidgeSpace.xl,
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
                  for (var i = 0; i < widget.tools.length; i++)
                    NotificationListener<ScrollMetricsNotification>(
                      onNotification: (n) => _measured(i, n),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (n) => _scrolled(i, n),
                        child: ValueListenableBuilder(
                          valueListenable: _room[i],
                          builder: (context, room, _) => widget.pane(
                            i,
                            padding.copyWith(bottom: padding.bottom + room),
                          ),
                        ),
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
              child: fold.at(context, open - _shrink),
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
