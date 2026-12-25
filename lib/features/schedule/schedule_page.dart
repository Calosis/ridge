import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../core/course_names.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart' show dateName;
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/schedule/schedule_calendar.dart';
import '../../data/schedule/student_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_date_picker.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../campus_info/academic_dates_page.dart';
import '../exams/exam_widgets.dart';
import '../exams/exams_page.dart';
import '../personal/personal_notice.dart';
import '../personal/personal_sheets.dart';
import '../profile/reminders_page.dart';
import 'beside_scroll.dart';
import 'day_travel.dart';
import 'schedule_agenda.dart';
import 'schedule_day_pager.dart';
import 'schedule_event_sheet.dart';
import 'schedule_exam_entry.dart';
import 'schedule_link.dart';
import 'schedule_timeline.dart';
import 'schedule_week_grid.dart';
import 'schedule_week_strip.dart';

export 'schedule_link.dart';
export 'schedule_timeline.dart';

/// How the schedule uses the room it has. Large text counts as less room.
enum _Shape {
  /// One column: the day.
  phone,

  /// Little height: the day, with its heading beside it.
  side,

  /// The day beside the details of one event.
  split,

  /// All seven days as columns.
  week;

  static _Shape of(BuildContext context) {
    final window = context.window;
    final width =
        window.size.width /
        math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);
    if (width < 600) return phone;
    if (window.short) return side;
    return width < 840 ? split : week;
  }
}

/// Where do I have to be, and when?
class SchedulePage extends StatefulWidget {
  const SchedulePage({
    super.key,
    required this.briefing,
    required this.scrollController,
    required this.onSignIn,
    this.store,
    this.examSync,
    this.reminders,
    this.link,
  });

  /// Opens a day from elsewhere in the app.
  final ScheduleLink? link;
  final CampusBriefing briefing;
  final CampusStore? store;
  final ExamSync? examSync;

  /// Adds the reminder settings, here and on each event.
  final CalendarReminders? reminders;
  final ScrollController scrollController;
  final VoidCallback onSignIn;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage>
    with SingleTickerProviderStateMixin {
  late final calendar = ScheduleCalendar(
    widget.briefing.portal,
    classes: widget.briefing.classes,
  )..addListener(_remember);
  late DayTravel travel;
  DateTime? _today;
  _Shape? _shape;

  /// The [eventId] of what the student opened, wherever it is shown.
  String? _chosen;

  /// The student's own entries on that day when it was opened.
  Set<String?> _ownThen = const {};

  /// The day whose month is in the title.
  DateTime? _titled;

  /// The [eventId] to open when its day has loaded.
  String? _awaited;
  ScheduleFilter filter = ScheduleFilter.all;
  final _pager = GlobalKey();

  /// Weeks already seen this session, so their days are there while swiping.
  /// Holds one account's data only.
  final _seen = <DateTime, CalendarFeed>{};
  late int _generation = widget.briefing.portal.generation;

  @override
  void initState() {
    super.initState();
    widget.link?.addListener(_followLink);
  }

  @override
  void didUpdateWidget(covariant SchedulePage old) {
    super.didUpdateWidget(old);
    if (old.link == widget.link) return;
    old.link?.removeListener(_followLink);
    widget.link?.addListener(_followLink);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final today = dateOnly(ClockScope.now(context));
    final before = _today;
    _today = today;
    if (before == null) travel = DayTravel(this, today);
    _reshape();
    if (before == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        calendar.showWeek(travel.day);
        widget.store?.live.openAcademicYear();
        _followLink();
      });
    } else if (before != today && travel.day == before) {
      // Left open past midnight: today is a different day now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) chooseDay(today);
      });
    }
  }

  @override
  void dispose() {
    widget.link?.removeListener(_followLink);
    calendar.dispose();
    travel.dispose();
    super.dispose();
  }

  /// Turning or unfolding the device keeps the day, and whatever is open.
  void _reshape() {
    final shape = _Shape.of(context);
    final before = _shape;
    if (shape == before) return;

    _shape = shape;
    travel.stride = shape == _Shape.week ? 7 : 1;
    if (before != _Shape.split || _chosen == null) return;

    // The panel is gone, so what was open in it becomes a sheet.
    final event = _on(travel.day).events
        .where((event) => eventId(event) == _chosen)
        .firstOrNull;
    if (event == null || !TickerMode.valuesOf(context).enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _shape == shape &&
          ModalRoute.of(context)?.isCurrent != false) {
        _openSheet(event);
      }
    });
  }

  /// The student's own entries, which need no account.
  PersonalCalendar? get _personal => widget.store?.personal;

  /// UCT's published terms and holidays, as far as they have been read.
  AcademicYear? _year;

  /// What makes a day unlike an ordinary one: a holiday, or else a part of the
  /// year without lectures.
  AcademicDate? _specialOn(DateTime day) {
    final special = _year?.holidayOn(day) ?? _year?.seasonOn(day);
    return special?.kind == AcademicKind.quarter ? null : special;
  }

  StudentSession get _session => widget.briefing.portal.session;

  /// Nobody has signed in here, so nothing on show comes from UCT.
  bool get _visitor => _session == StudentSession.visitor;

  /// What was kept of the week of [day], when nothing newer has arrived since
  /// Ridge started.
  SavedWeek? _savedOn(DateTime day) =>
      _loadedOn(day) == null ? widget.briefing.classes.week(day) : null;

  /// Whether what is shown of [day] is all there is. A session that has ended
  /// or a start without a connection leaves classes out, and nobody knows
  /// which.
  bool _complete(DateTime day) =>
      _visitor ||
      (_loadedOn(day) == null
          ? _savedOn(day)?.complete ?? false
          : _errorOn(day) == null);

  /// Whether nothing on [day] can be called a free day. UCT has answered now,
  /// and has classes in the same week: a week without any may only mean that
  /// the timetable isn't out yet.
  bool _surelyFree(DateTime day) =>
      !_visitor &&
      _session == StudentSession.active &&
      _complete(day) &&
      (_loadedOn(day)?.isNotEmpty ?? false);

  double get _width => switch (_shape!) {
    _Shape.phone => RidgeSpace.maxContent,
    _ => RidgeSpace.maxWide,
  };

  void _remember() {
    final portal = widget.briefing.portal;
    if (_generation != portal.generation || !portal.authenticated) {
      _generation = portal.generation;
      _seen.clear();
    }
    final week = calendar.week, feed = calendar.feed;
    if (!portal.authenticated || week == null || feed == null) return;

    _seen.remove(week);
    _seen[week] = feed;
    if (_seen.length > 12) _seen.remove(_seen.keys.first);
    _openAwaited();
  }

  void _followLink() {
    final target = widget.link?.take();
    if (target == null) return;

    chooseDay(target.day);
    _awaited = target.id;
    _openAwaited();
  }

  void _openAwaited() {
    final id = _awaited;
    if (id == null) return;

    final (:events, :loaded) = _on(travel.day);
    final found = events.where((event) => isLinkedBy(event, id)).toList();
    // One time can belong to two events, and then only the day is certain.
    final event = found.length == 1 ? found.single : null;
    if (found.isEmpty && !loaded) return;

    _awaited = null;
    if (event == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent != false) open(event);
    });
  }

  void chooseDay(DateTime day) {
    final from = travel.day;
    _awaited = null;
    travel.show(
      dateOnly(day),
      animate: !context.reduceMotion && TickerMode.valuesOf(context).enabled,
    );
    if (travel.day != from) _chosen = null;
    setState(() {});
    _settle(travel.day);
  }

  /// After a swipe both days and the strip are there already. Where they stand
  /// alone, only the title may still need a new month.
  void _swiped(DateTime day) {
    final titled = _titled;
    if (_shape != _Shape.phone ||
        day.month != titled?.month ||
        day.year != titled?.year) {
      setState(() {});
    }
    _settle(day);
  }

  void _settle(DateTime day) {
    if (ScheduleCalendar.weekOf(day) != calendar.week) calendar.showWeek(day);
    // A new day starts at its beginning, without unfolding the header.
    final box = _pager.currentContext?.findRenderObject();
    if (box == null || !widget.scrollController.hasClients) return;
    final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
    if (widget.scrollController.offset <= top) return;
    if (context.reduceMotion) {
      widget.scrollController.jumpTo(top);
    } else {
      widget.scrollController.animateTo(
        top,
        duration: RidgeMotion.standard,
        curve: RidgeMotion.curve,
      );
    }
  }

  /// UCT's events on a day, to check a new entry against. Null when some may
  /// be missing.
  List<StudentEvent>? _known(DateTime day) =>
      _complete(day) ? _listedOn(day).events : null;

  /// Takes campus times, or else starts from the day on show.
  Future<void> _add({DateTime? start, DateTime? end}) async {
    final added = await addPersonalItem(
      context,
      widget.store!,
      day: travel.day,
      start: start,
      end: end,
      events: _known,
    );
    if (added == null || !mounted) return;

    // It lands in sight.
    if (filter != ScheduleFilter.own) filter = ScheduleFilter.all;
    if (added.day == travel.day) {
      setState(() {});
    } else {
      chooseDay(added.day);
    }
  }

  Future<void> pickDate() async {
    final date = await showScheduleDatePicker(
      context: context,
      initialDate: travel.day,
      today: ClockScope.now(context),
    );
    if (date != null && mounted) chooseDay(date);
  }

  Future<void> pickFilter(List<ScheduleFilter> choices) async {
    final choice = await showRidgeSheet<ScheduleFilter>(
      context,
      title: 'Show',
      builder: (context) => _FilterChoices(choices: choices, value: filter),
    );
    if (choice != null && mounted) setState(() => filter = choice);
  }

  void _openTermDates(AcademicDate date) => ridgePush<void>(
    context,
    AcademicDatesPage(store: widget.store!, day: date.first),
  );

  void _openExams() => ridgePush<void>(
    context,
    ExamsPage(sync: widget.examSync!, store: widget.store),
  );

  /// The two weeks Today has already loaded are as good as a week of our own,
  /// unless part of them is missing.
  bool _briefed(DateTime week) {
    final briefing = widget.briefing;
    final at = briefing.updatedAt;
    if (at == null || briefing.error != null || briefing.savedAt != null) {
      return false;
    }

    final first = ScheduleCalendar.weekOf(uctTime(at));
    return week == first || week == first.add(const Duration(days: 7));
  }

  /// Everything known about a day, and whether that is all of it.
  ({List<StudentEvent> events, bool loaded}) _on(DateTime day) {
    final (:events, :loaded) = _listedOn(day);
    return (
      events: [
        ...events,
        for (final item in _personal?.on(day) ?? const <PersonalOccurrence>[])
          OwnEvent(item, shownOn: day),
      ],
      loaded: loaded,
    );
  }

  /// The events of the week of [day], if UCT gave them since Ridge started.
  List<StudentEvent>? _loadedOn(DateTime day) {
    final week = ScheduleCalendar.weekOf(day);
    final seen = _seen[week]?.events;
    return (week == calendar.week ? calendar.feed : null)?.events ??
        // The student may have written a venue down since.
        (seen == null ? null : widget.briefing.classes.placed(seen)) ??
        (_session == StudentSession.active && _briefed(week)
            ? widget.briefing.events
            : null);
  }

  /// What UCT lists on a day.
  ({List<StudentEvent> events, bool loaded}) _listedOn(DateTime day) {
    final portal = widget.briefing.portal;
    final events = _loadedOn(day) ?? _savedOn(day)?.events;
    final exams = portal.examEvents.where((e) => occursOn(e, day)).toList();
    // The timetable's own card has the seat, so it replaces the calendar's copy
    // of the same exam.
    bool repeated(StudentEvent event) =>
        isExamEvent(event) &&
        exams.any(
          (exam) =>
              exam.courseCode == event.courseCode && exam.start == event.start,
        );
    return (
      events: [
        for (final event in events ?? const <StudentEvent>[])
          if (occursOn(event, day) && !repeated(event)) event,
        ...exams,
      ],
      // Without a session nothing more is coming. Right after a start, Ridge
      // is still asking.
      loaded:
          events != null ||
          !portal.authenticated &&
              (portal.offline || _session != StudentSession.unconfirmed),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.briefing,
      calendar,
      widget.briefing.portal,
      CourseNames.instance,
      ?_personal,
      widget.briefing.classes,
      ?widget.store?.live.academicChanges,
      ?widget.examSync,
    ]),
    builder: (context, _) {
      _year = widget.store?.live.academicYear;
      final now = ClockScope.now(context);
      final sync = widget.examSync;
      final day = _titled = travel.day;
      final month = campusMonths[day.month - 1];
      final week = _shape == _Shape.week;
      return RidgePage.tab(
        title: day.year == now.year ? month : '$month ${day.year}',
        scrollKey: 'schedule',
        view: LandscapeView.schedule,
        maxWidth: _width,
        controller: widget.scrollController,
        onTitleTap: pickDate,
        titleTapLabel: 'Choose calendar date, $month ${day.year}',
        refreshLabel: 'Refreshing schedule',
        onRefresh: _visitor
            ? null
            : () async {
                final day = travel.day;
                if (_session == StudentSession.unconfirmed &&
                    !await widget.briefing.portal.restore()) {
                  if (_session == StudentSession.unconfirmed) {
                    _sayWhy(day, Trouble.offline);
                  }
                  return;
                }
                await Future.wait([
                  calendar.showWeek(day, force: true),
                  if (sync != null) sync.refresh(),
                  ?widget.store?.live.openAcademicYear(),
                ]);
                _sayWhy(day, calendar.trouble);
              },
        actions: [
          if (widget.reminders case final reminders? when !_visitor)
            RidgeRoundButton(
              icon: PhosphorIconsRegular.bell,
              label: 'Reminders',
              glass: true,
              onTap: () =>
                  ridgePush<void>(context, RemindersPage(reminders: reminders)),
            ),
          if (widget.store != null)
            RidgeRoundButton(
              icon: PhosphorIconsBold.plus,
              label: 'Add to your calendar',
              color: context.rc.onPrimary,
              background: context.rc.primary,
              onTap: _add,
            ),
        ],
        pinnedHeight: ScheduleWeekStrip.heightOf(context, marked: !week),
        pinned: ScheduleWeekStrip(
          // A new set of columns starts at the week on show.
          key: ValueKey(week),
          travel: travel,
          now: now,
          axis: week ? ScheduleWeekGrid.axisOf(context) : null,
          eventsOn: (day) => _on(day).events,
          onSelect: chooseDay,
        ),
        slivers: [
          if (widget.store case final store?)
            SliverToBoxAdapter(
              child: PersonalNotice(
                store,
                padding: ridgeGutters(
                  context,
                  max: _width,
                ).copyWith(top: RidgeSpace.m),
              ),
            ),
          ..._content(context, now),
        ],
      );
    },
  );

  List<Widget> _content(BuildContext context, DateTime now) {
    final gutters = ridgeGutters(context, max: _width);
    final sync = widget.examSync;
    final Widget? first;
    if (_visitor) {
      // Someone who carries on without an account is not asked in full again.
      const title = 'Your classes and exams';
      const message = 'Here, next to what you add yourself.';
      first = !(_personal?.isEmpty ?? true)
          ? null
          // A narrow column on a phone on its side has no room for more.
          : _shape == _Shape.side
          ? RidgeNote(
              message,
              title: title,
              action: RidgeAccount.uct.action,
              onAction: widget.onSignIn,
            )
          : RidgeSignIn.section(
              title: title,
              message: message,
              onSignIn: widget.onSignIn,
            );
    } else {
      first = sync == null || !ScheduleExamEntry.isNeeded(sync, now)
          ? null
          : ScheduleExamEntry(sync: sync, onOpen: _openExams);
    }
    final exams = first == null ? null : RidgeEntrance(child: first);
    const top = RidgeSpace.m;
    switch (_shape!) {
      case _Shape.phone:
        return [
          if (exams != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: gutters.copyWith(top: top),
                child: exams,
              ),
            ),
          _pages(
            (day, height) => Padding(
              padding: gutters.copyWith(top: top),
              child: _day(context, day, now),
            ),
          ),
        ];

      // Height is scarce, so what heads the day moves beside it.
      case _Shape.side:
        return [
          _beside(
            leading: true,
            width: gutters.left + 252,
            panel: Padding(
              padding: EdgeInsets.fromLTRB(gutters.left, top, 0, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.m,
                children: [_heading(context, travel.day, now), ?exams],
              ),
            ),
            (day, height) => Padding(
              padding: EdgeInsets.fromLTRB(
                RidgeSpace.xl,
                top,
                gutters.right,
                0,
              ),
              child: _day(context, day, now, headed: false),
            ),
          ),
        ];

      case _Shape.split:
        final focus = _focus(now);
        final room = MediaQuery.sizeOf(context).width - gutters.horizontal - 28;
        return [
          _beside(
            leading: false,
            width: gutters.right + room / 2,
            panel: Padding(
              padding: EdgeInsets.fromLTRB(0, top, gutters.right, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.m,
                children: [
                  ?exams,
                  AnimatedSwitcher(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.standard,
                    switchInCurve: RidgeMotion.enter,
                    layoutBuilder: (child, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        // Fades under the new one without holding its height.
                        for (final old in previous)
                          Positioned(left: 0, right: 0, top: 0, child: old),
                        ?child,
                      ],
                    ),
                    child: focus == null
                        ? const SizedBox(width: double.infinity)
                        : EventPanel(
                            key: ValueKey(eventId(focus)),
                            event: focus,
                            chosen: _chosen != null,
                            store: widget.store,
                            reminders: widget.reminders,
                            events: _known,
                          ),
                  ),
                ],
              ),
            ),
            (day, height) => Padding(
              padding: EdgeInsets.fromLTRB(gutters.left, top, 28, 0),
              child: _day(
                context,
                day,
                now,
                focus: day == travel.day ? focus : null,
              ),
            ),
          ),
        ];

      case _Shape.week:
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: gutters.copyWith(top: RidgeSpace.l),
              child: Row(
                children: [
                  Expanded(child: _weekHeading(context, now)),
                  if (exams != null) ...[
                    const SizedBox(width: RidgeSpace.l),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: exams,
                    ),
                  ],
                ],
              ),
            ),
          ),
          _pages(
            (day, height) => Padding(
              padding: gutters.copyWith(top: RidgeSpace.xl),
              child: _week(context, day, now, height - RidgeSpace.xl - 10),
            ),
          ),
        ];
    }
  }

  /// The days, filling at least what is left of the screen. With [around] they
  /// get something beside them.
  Widget _pages(
    Widget Function(DateTime day, double height) builder, {
    Widget Function(Widget days, double start)? around,
  }) {
    // Constraints change with every scrolled pixel; the days do not.
    Widget? built;
    double? builtFor;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final before = constraints.precedingScrollExtent;
        final height =
            (constraints.viewportMainAxisExtent -
                    before -
                    RidgeDock.contentClearance -
                    MediaQuery.paddingOf(context).bottom)
                .clamp(0.0, double.infinity);
        if (built == null || builtFor != height) {
          builtFor = height;
          final days = ScheduleDayPager(
            key: _pager,
            travel: travel,
            minHeight: height,
            onLanded: _swiped,
            ready: (day) => _on(day).loaded,
            builder: (day) => builder(day, height),
          );
          built = SliverToBoxAdapter(
            child: around == null
                ? days
                : around(days, before - _pinnedHeight(context)),
          );
        }
        return built!;
      },
    );
  }

  /// The bar and the week, which stay at the top.
  double _pinnedHeight(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      56 +
      ScheduleWeekStrip.heightOf(context);

  /// The days next to a column that stays while they scroll.
  Widget _beside(
    Widget Function(DateTime day, double height) builder, {
    required bool leading,
    required double width,
    required Widget panel,
  }) => _pages(
    builder,
    around: (days, start) {
      final media = MediaQuery.of(context);
      final side = BesideScroll(
        controller: widget.scrollController,
        start: start,
        room:
            media.size.height -
            _pinnedHeight(context) -
            media.padding.bottom -
            RidgeDock.contentClearance,
        child: RepaintBoundary(
          child: SizedBox(width: width, child: panel),
        ),
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading) side,
          Expanded(child: days),
          if (!leading) side,
        ],
      );
    },
  );

  Widget _heading(BuildContext context, DateTime day, DateTime now) {
    final (:events, :loaded) = _on(day);
    final days = day.difference(dateOnly(now)).inDays;
    final agenda = loaded ? DayAgenda(events.where(filter.matches)) : null;
    final done =
        days == 0 &&
        agenda != null &&
        agenda.stops.isNotEmpty &&
        agenda.stops.every((stop) => !now.isBefore(stop.end));
    final special = _specialOn(day);
    // An empty day says below why it is empty and what comes next. A holiday
    // with something on it, or a day that is not known, says so here.
    final empty = agenda?.isEmpty ?? false;
    final note =
        (empty ? !_complete(day) : special?.kind == AcademicKind.holiday)
        ? special?.name
        : null;
    return _Heading(
      title: switch (days) {
        0 => 'Today',
        1 => 'Tomorrow',
        -1 => 'Yesterday',
        _ => '${campusDays[day.weekday - 1]} ${day.day}',
      },
      label: campusDate(day),
      detail: [
        ?note,
        done
            ? 'Done for today'
            : agenda == null
            ? 'Loading this week'
            : empty
            ? null
            : agenda.summary,
      ].nonNulls.join(' · '),
      filter: filter,
      onToday: days == 0 ? null : () => chooseDay(now),
      onFilter: _visitor ? null : _filterFrom,
      onClear: _showAll,
    );
  }

  Widget _weekHeading(BuildContext context, DateTime now) {
    final monday = ScheduleCalendar.weekOf(travel.day);
    final sunday = monday.add(const Duration(days: 6));
    final weeks =
        monday.difference(ScheduleCalendar.weekOf(dateOnly(now))).inDays ~/ 7;
    final dates = monday.month == sunday.month
        ? '${monday.day} to ${sunday.day} ${campusMonths[sunday.month - 1]}'
        : '${monday.day} ${campusMonths[monday.month - 1]} to '
              '${sunday.day} ${campusMonths[sunday.month - 1]}';
    final loaded = _on(monday).loaded;
    final season = _specialOn(monday);
    final counts = DayAgenda([
      for (var i = 0; i < 7; i++)
        ..._on(monday.add(Duration(days: i))).events.where(filter.matches),
    ]).counts;
    return _Heading(
      title: switch (weeks) {
        0 => 'This week',
        1 => 'Next week',
        -1 => 'Last week',
        _ => dates,
      },
      label: 'Week of $dates',
      detail: [
        // Only when it lasts all week. The columns name single days.
        if (season != null &&
            season.kind != AcademicKind.holiday &&
            season.includes(monday.add(const Duration(days: 4))))
          season.name,
        !loaded
            ? 'Loading this week'
            : counts ?? (_complete(monday) ? _nothing : 'Not loaded yet'),
      ].join(' · '),
      filter: filter,
      onToday: travel.day == dateOnly(now) ? null : () => chooseDay(now),
      onFilter: _visitor ? null : _filterFrom,
      onClear: _showAll,
    );
  }

  String get _nothing => filter == ScheduleFilter.all
      ? (_visitor ? 'Nothing planned' : 'Nothing scheduled')
      : 'No ${filter.label.toLowerCase()}';

  void _showAll() => setState(() => filter = ScheduleFilter.all);

  void _filterFrom() {
    final hasExams =
        widget.briefing.portal.examEvents.isNotEmpty ||
        _seen.values.any((feed) => feed.events.any(isExamEvent));
    final hasOwn = _personal?.entries.isNotEmpty ?? false;
    pickFilter([
      for (final choice in ScheduleFilter.values)
        if ((choice != ScheduleFilter.exams || hasExams) &&
            (choice != ScheduleFilter.own || hasOwn))
          choice,
    ]);
  }

  /// What stands between the reader and a complete answer, if anything.
  Widget? _notice(DateTime day, {required bool empty}) {
    final portal = widget.briefing.portal;
    final hasOwn = !(_personal?.isEmpty ?? true);
    if (_visitor) {
      return hasOwn
          ? RidgeNote(
              'You only see your own entries here.',
              action: RidgeAccount.uct.action,
              onAction: widget.onSignIn,
            )
          : null;
    }
    final saved = _savedOn(day);
    if (_session == StudentSession.unconfirmed) {
      if (!portal.offline) return null;
      return RidgeOfflineNote(
        savedAt: saved?.savedAt,
        waiting: saved == null ? 'Your classes for this week' : null,
        onRetry: portal.restore,
      );
    }
    if (_session == StudentSession.ended) {
      final kept = [
        if (portal.examEvents.isNotEmpty) 'your saved exams',
        if (hasOwn) 'your own entries',
      ].join(' and ');
      return RidgeSignIn.section(
        title: '',
        ended: true,
        message: kept.isEmpty
            ? 'Sign in again to see your classes.'
            : 'You still see $kept. Sign in again to see your classes.',
        onSignIn: widget.onSignIn,
      );
    }
    void again() => calendar.showWeek(day, force: true);
    if (saved != null) {
      return RidgeUpdated(
        saved.savedAt,
        goodFor: StudentTimetable.goodFor,
        loading: calendar.loading,
        onRetry: again,
      );
    }
    final error = _errorOn(day);
    if (error == null || empty) return null;

    return RidgeNote(error, action: 'Try again', onAction: again);
  }

  String? _errorOn(DateTime day) =>
      ScheduleCalendar.weekOf(day) == calendar.week ? calendar.error : null;

  Widget _failed(DateTime day, String error) {
    void again() => calendar.showWeek(day, force: true);
    // Without a reason UCT did answer, and part of the week is missing.
    return switch (calendar.trouble) {
      final trouble? => RidgeTrouble(
        trouble,
        what: 'your classes',
        onRetry: again,
      ),
      _ => RidgeNote(error, action: 'Try again', onAction: again),
    };
  }

  /// For a student who pulled down. A day without anything on it says by itself
  /// what went wrong.
  void _sayWhy(DateTime day, Object? trouble) {
    if (!mounted || trouble == null || _on(day).events.isEmpty) return;
    showRidgeTrouble(context, trouble);
  }

  Widget _day(
    BuildContext context,
    DateTime day,
    DateTime now, {
    bool headed = true,
    StudentEvent? focus,
  }) {
    final (:events, :loaded) = _on(day);
    final error = _errorOn(day);
    final shown = events.where(filter.matches).toList();
    final notice = _notice(day, empty: shown.isEmpty);
    final due = [
      if (filter == ScheduleFilter.all)
        for (final task in _personal?.tasks ?? const <PersonalTask>[])
          if (!task.isDone && task.dueDay == day) task,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (headed) ...[
          _heading(context, day, now),
          const SizedBox(height: RidgeSpace.l),
        ],
        if (notice != null) ...[notice, const SizedBox(height: RidgeSpace.l)],
        if (due.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: RidgeSpace.l),
            child: _TasksDue(
              due,
              onOpen: () => openTasks(context, widget.store!),
            ),
          ),
        if (shown.isNotEmpty)
          ScheduleTimeline(
            events: shown,
            date: day,
            now: now,
            store: widget.store,
            reminders: widget.reminders,
            // The panel already gives the class that matters its details.
            cards: _shape != _Shape.split,
            selected: focus == null ? null : eventId(focus),
            complete: filter == ScheduleFilter.all && _complete(day),
            onOpen: open,
            onAdd: _personal == null
                ? null
                : (start, end) => _add(start: start, end: end),
          )
        else if (error != null && _savedOn(day) == null)
          _failed(day, error)
        else if (!loaded)
          const _DaySkeleton()
        // Where classes may be missing, the note above says so and why.
        else if (_complete(day) || events.isNotEmpty)
          _FreeDay(
            filter: filter,
            special: _specialOn(day),
            onSpecial: _openTermDates,
            now: now,
            visitor: _visitor,
            sure: due.isEmpty && _surelyFree(day),
            hidden: events.length,
            next: filter == ScheduleFilter.all ? _nextAfter(day) : null,
            onNext: chooseDay,
            onClear: _showAll,
          ),
      ],
    );
  }

  Widget _week(
    BuildContext context,
    DateTime day,
    DateTime now,
    double height,
  ) {
    final monday = ScheduleCalendar.weekOf(day);
    final loaded = _on(monday).loaded;
    List<StudentEvent> shown(DateTime day) =>
        _on(day).events.where(filter.matches).toList();
    final empty = [
      for (var i = 0; i < 7; i++) ...shown(monday.add(Duration(days: i))),
    ].isEmpty;
    final error = _errorOn(day);
    final notice = _notice(day, empty: empty);
    if (empty && error != null && _savedOn(day) == null) {
      return _failed(day, error);
    }
    if (!loaded && empty) return const _WeekSkeleton();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null) ...[notice, const SizedBox(height: RidgeSpace.xl)],
        RidgeEntrance(
          child: ScheduleWeekGrid(
            monday: monday,
            now: now,
            selected: travel.day,
            eventsOn: shown,
            height: height,
            holidayOn: (day) => _year?.holidayOn(day)?.name,
            onOpen: open,
            onAdd: _personal == null
                ? null
                : (start, end) => _add(start: start, end: end),
          ),
        ),
      ],
    );
  }

  static Set<String?> _ownIds(List<StudentEvent> events) => {
    for (final event in events)
      if (event is OwnEvent) eventId(event),
  };

  /// What the panel shows: what the student opened, or else what matters next.
  StudentEvent? _focus(DateTime now) {
    final shown = _on(travel.day).events.where(filter.matches).toList();
    final chosen = shown.where((e) => eventId(e) == _chosen).firstOrNull;
    if (chosen != null) return chosen;

    // Changing one day of a weekly entry gives that day an id of its own.
    if (_ownThen.contains(_chosen)) {
      final fresh = _ownIds(shown).difference(_ownThen);
      if (fresh.length == 1) {
        return shown.firstWhere((event) => eventId(event) == fresh.single);
      }
    }

    final agenda = DayAgenda(shown);
    final timed = agenda.timed;
    final instant = now.subtract(const Duration(hours: 2));
    return timed
            .where((e) => (e.end ?? e.start)!.isAfter(instant))
            .firstOrNull ??
        timed.lastOrNull ??
        agenda.allDay.firstOrNull;
  }

  /// Beside the agenda when there is room, otherwise as a sheet.
  void open(StudentEvent event) {
    setState(() {
      _chosen = eventId(event);
      _ownThen = _ownIds(_on(travel.day).events);
    });
    if (_shape != _Shape.split) _openSheet(event);
  }

  Future<void> _openSheet(StudentEvent event) async {
    if (event is OwnEvent) {
      await openPersonalItem(
        context,
        widget.store!,
        event.item.id,
        events: _known,
      );
    } else if (isExam(event)) {
      await showExamDetail(context, event, store: widget.store);
    } else {
      await showEventDetail(
        context,
        event,
        store: widget.store,
        reminders: widget.reminders,
      );
    }
    // Closed, unless the device was turned and it now sits beside the agenda.
    if (mounted && _shape != _Shape.split) setState(() => _chosen = null);
  }

  /// The next thing in the coming week, as far as it has loaded.
  StudentEvent? _nextAfter(DateTime day) {
    for (var i = 1; i <= 7; i++) {
      final (:events, :loaded) = _on(day.add(Duration(days: i)));
      if (events.isNotEmpty) {
        return DayAgenda(events).timed.firstOrNull ?? events.first;
      }
      // Something could be hiding in a day that has not loaded.
      if (!loaded) return null;
    }
    return null;
  }
}

/// Names what is on show, and holds the two ways to change it.
class _Heading extends StatelessWidget {
  const _Heading({
    required this.title,
    required this.label,
    required this.detail,
    required this.filter,
    required this.onToday,
    required this.onFilter,
    required this.onClear,
  });

  final String title;

  /// The full date, for screen readers.
  final String label;

  /// Empty when the day itself says it all.
  final String detail;
  final ScheduleFilter filter;

  /// Null on today, where there is nowhere to return to.
  final VoidCallback? onToday;

  /// Null when there is only one kind of thing to see.
  final VoidCallback? onFilter;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          label: label,
          excludeSemantics: true,
          child: Text(title, style: context.type.heading),
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(detail, style: context.type.meta),
        ],
      ],
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: RidgeSpace.s,
      children: [
        if (onToday != null)
          RidgeButton(
            label: 'Today',
            variant: RidgeButtonStyle.tonal,
            small: true,
            onPressed: onToday,
          ),
        if (onFilter != null)
          RidgeRoundButton(
            icon: PhosphorIconsRegular.funnelSimple,
            label: 'Filter, showing ${filter.label.toLowerCase()}',
            badge: filter != ScheduleFilter.all,
            onTap: onFilter,
          ),
      ],
    );
    // Large text needs the whole line for a word like "Wednesday".
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (large && onToday != null && box.maxWidth < 480) ...[
            name,
            const SizedBox(height: RidgeSpace.s),
            controls,
          ] else
            Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: RidgeSpace.s),
                controls,
              ],
            ),
          if (filter != ScheduleFilter.all)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.s),
              child: RidgeChip(
                'Only ${filter.label.toLowerCase()}',
                selected: true,
                icon: PhosphorIconsBold.x,
                onSelected: onClear,
              ),
            ),
        ],
      ),
    );
  }
}

/// What has to be done by the end of a day. It has no place on the thread.
class _TasksDue extends StatelessWidget {
  const _TasksDue(this.tasks, {required this.onOpen});

  final List<PersonalTask> tasks;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => RidgePress(
    depth: .985,
    onTap: onOpen,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(
            PhosphorIconsRegular.checkSquare,
            size: 20,
            color: context.rc.ink2,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: tasks.length == 1
                    ? tasks.single.title
                    : '${tasks.length} tasks',
                style: context.type.label,
                children: [TextSpan(text: '  due', style: context.type.meta)],
              ),
            ),
          ),
          Icon(
            PhosphorIconsRegular.caretRight,
            size: 16,
            color: context.rc.ink3,
          ),
        ],
      ),
    ),
  );
}

class _FilterChoices extends StatelessWidget {
  const _FilterChoices({required this.choices, required this.value});

  final List<ScheduleFilter> choices;
  final ScheduleFilter value;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final choice in choices)
        Semantics(
          container: true,
          selected: choice == value,
          child: RidgePress(
            haptic: true,
            depth: .985,
            onTap: () => Navigator.pop(context, choice),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  Expanded(child: Text(choice.label, style: context.type.lead)),
                  if (choice == value)
                    Icon(
                      PhosphorIconsBold.check,
                      size: 17,
                      color: context.rc.link,
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// UCT answered, and there is nothing on.
class _FreeDay extends StatelessWidget {
  const _FreeDay({
    required this.filter,
    required this.special,
    required this.onSpecial,
    required this.now,
    required this.visitor,
    required this.sure,
    required this.hidden,
    required this.next,
    required this.onNext,
    required this.onClear,
  });

  final ScheduleFilter filter;

  /// Why nothing is on, when UCT's calendar says so.
  final AcademicDate? special;

  /// Shows it among UCT's published dates, with their source.
  final ValueChanged<AcademicDate> onSpecial;

  /// Campus time.
  final DateTime now;

  /// UCT was not asked, so nothing can be said for it.
  final bool visitor;

  /// Ridge knows that nothing is on, and not only that it found nothing.
  final bool sure;

  /// Events on this day that the filter leaves out.
  final int hidden;
  final StudentEvent? next;
  final ValueChanged<DateTime> onNext;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (filter != ScheduleFilter.all) {
      return RidgeEmpty(
        title: 'No ${filter.label.toLowerCase()} on this day',
        message: hidden == 0
            ? 'Nothing else on this day either.'
            : hidden == 1
            ? 'The filter is hiding 1 other thing.'
            : 'The filter is hiding $hidden other things.',
        action: RidgeButton(
          label: 'Show everything',
          variant: RidgeButtonStyle.tonal,
          onPressed: onClear,
        ),
      );
    }

    final next = this.next;
    final start = next == null ? null : uctTime(next.start!);
    final weekday = start == null ? '' : campusDays[start.weekday - 1];
    final special = this.special;
    // Time off is the reason. "Exams" as a title would look like one is
    // missing.
    final off =
        special?.kind == AcademicKind.holiday ||
        special?.kind == AcademicKind.vacation;
    return RidgeEmpty(
      title: off
          ? special!.name
          : visitor
          ? 'Nothing planned'
          : sure
          ? 'A free day'
          : 'Nothing scheduled',
      message: [
        if (special != null && !special.isOneDay)
          '${off ? 'Until' : '${special.name} until'} '
              '${dateName(special.last, now)}.',
        if (next == null)
          visitor
              ? 'Tap the plus to add classes, shifts or training.'
              : special == null
              ? 'UCT lists no classes, tests or events.'
              : special.isOneDay
              ? 'Public holiday'
              : null
        else if (next.allDay)
          'Next is ${eventTitle(next)} on $weekday.'
        else
          'Next is ${eventTitle(next)} on $weekday at ${hhmm(next.start!)}.',
      ].nonNulls.join(' '),
      action: start == null && special == null
          ? null
          : Wrap(
              alignment: WrapAlignment.center,
              spacing: RidgeSpace.s,
              runSpacing: RidgeSpace.s,
              children: [
                if (start != null)
                  RidgeButton(
                    label: 'Go to $weekday',
                    variant: RidgeButtonStyle.tonal,
                    onPressed: () => onNext(start),
                  ),
                if (special != null)
                  RidgeButton(
                    label: 'Academic dates',
                    variant: RidgeButtonStyle.quiet,
                    onPressed: () => onSpecial(special),
                  ),
              ],
            ),
    );
  }
}

class _DaySkeleton extends StatelessWidget {
  const _DaySkeleton();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Column(
      spacing: RidgeSpace.m,
      children: [
        for (var i = 0; i < 3; i++)
          RidgeCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                SkeletonBlock(width: 44, height: 18),
                SizedBox(width: 22),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 9,
                    children: [
                      SkeletonBlock(width: 128, height: 16),
                      SkeletonBlock(width: 84),
                      SkeletonBlock(width: 140),
                    ],
                  ),
                ),
                SkeletonBlock(width: 36, height: 36, radius: RidgeRadius.tile),
              ],
            ),
          ),
      ],
    ),
  );
}

class _WeekSkeleton extends StatelessWidget {
  const _WeekSkeleton();

  @override
  Widget build(BuildContext context) => RidgeSkeleton(
    child: Padding(
      padding: EdgeInsets.only(left: ScheduleWeekGrid.axisOf(context)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (top, height) in const [
            (20.0, 60.0),
            (140.0, 120.0),
            (0.0, 60.0),
            (90.0, 60.0),
            (180.0, 60.0),
          ])
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(4, top, 4, 0),
                child: SkeletonBlock(height: height, radius: RidgeRadius.tile),
              ),
            ),
          const Spacer(flex: 2),
        ],
      ),
    ),
  );
}
