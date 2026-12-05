import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/schedule/schedule_calendar.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import '../exams/exam_widgets.dart';
import '../exams/exams_page.dart';
import 'schedule_date_action.dart';
import 'schedule_date_picker.dart';
import 'schedule_timeline.dart';

export 'schedule_timeline.dart';

class SchedulePage extends StatefulWidget {
  const SchedulePage({
    super.key,
    required this.briefing,
    required this.scrollController,
    required this.onSignIn,
    this.store,
    this.examSync,
  });

  final CampusBriefing briefing;
  final CampusStore? store;
  final ExamSync? examSync;
  final ScrollController scrollController;
  final VoidCallback onSignIn;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  DateTime? selected;

  static const _initialWeekPage = 100000;

  final _weekController = PageController(initialPage: _initialWeekPage);
  DateTime? _weekAnchor;
  int _visibleWeekPage = _initialWeekPage;
  late final calendar = ScheduleCalendar(widget.briefing.portal);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) calendar.showWeek(ClockScope.now(context));
    });
  }

  void chooseDay(DateTime day) {
    final normalized = DateTime.utc(day.year, day.month, day.day);
    final anchor = _weekAnchor;
    if (anchor != null) {
      final page =
          _initialWeekPage +
          ScheduleCalendar.weekOf(normalized).difference(anchor).inDays ~/ 7;
      if (page != _visibleWeekPage) {
        _visibleWeekPage = page;
        if (_weekController.hasClients) _weekController.jumpToPage(page);
      }
    }
    setState(() => selected = normalized);
    calendar.showWeek(normalized);
  }

  Future<void> pickDate() async {
    final now = ClockScope.now(context);
    final date = await showScheduleDatePicker(
      context: context,
      initialDate: selected ?? DateTime.utc(now.year, now.month, now.day),
      today: now,
    );
    if (date != null && mounted) chooseDay(date);
  }

  @override
  void dispose() {
    _weekController.dispose();
    calendar.dispose();
    super.dispose();
  }

  String filter = 'All';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.briefing,
      calendar,
      widget.briefing.portal,
      if (widget.examSync != null) widget.examSync!,
    ]),
    builder: (context, _) {
      final c = context.rc;
      final now = ClockScope.now(context);
      final day = selected ?? DateTime.utc(now.year, now.month, now.day);
      final monday = ScheduleCalendar.weekOf(day);
      _weekAnchor ??= monday;
      bool sameDay(DateTime a, DateTime b) =>
          a.year == b.year && a.month == b.month && a.day == b.day;
      List<StudentEvent> eventsOn(DateTime d) =>
          ([...?calendar.feed?.events, ...widget.briefing.portal.examEvents])
              .where((e) => e.start != null && sameDay(uctTime(e.start!), d))
              .toList();
      final hasPublishedExams = widget.briefing.portal.examEvents.isNotEmpty;
      final hasExams =
          hasPublishedExams ||
          (calendar.feed?.events.any(isExamEvent) ?? false);
      final effectiveFilter = filter == 'Exams' && !hasExams ? 'All' : filter;
      void openExams() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ExamsPage(sync: widget.examSync!, store: widget.store),
        ),
      );
      final events =
          eventsOn(day)
              .where(
                (e) => switch (effectiveFilter) {
                  'Classes' =>
                    (e.calendar.toLowerCase().contains('class') ||
                            e.courseCode.isNotEmpty) &&
                        !RegExp(
                          'test|exam|sitting',
                          caseSensitive: false,
                        ).hasMatch('${e.title} ${e.calendar}'),
                  'Exams' => isExamEvent(e),
                  'Tests' =>
                    !isExamEvent(e) &&
                        RegExp(
                          'test|sitting',
                          caseSensitive: false,
                        ).hasMatch('${e.title} ${e.calendar}'),
                  'Events' => e.courseCode.isEmpty,
                  _ => true,
                },
              )
              .toList()
            ..sort((a, b) => a.start!.compareTo(b.start!));
      return RefreshIndicator.noSpinner(
        onRefresh: () async {
          await Future.wait([
            calendar.showWeek(day, force: true),
            if (widget.examSync != null) widget.examSync!.refresh(),
          ]);
        },
        child: CustomScrollView(
          controller: widget.scrollController,
          key: const PageStorageKey('schedule'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: RidgeEntrance(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 16,
                            runSpacing: 12,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  InkWell(
                                    onTap: pickDate,
                                    child: Semantics(
                                      button: true,
                                      label: 'Choose calendar date',
                                      child: Text(
                                        campusMonths[day.month - 1],
                                        style: RidgeType.display(34),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${day.year} · SAST',
                                    style: TextStyle(
                                      color: c.ink2,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                              if (widget.examSync != null &&
                                  (hasPublishedExams ||
                                      widget.briefing.portal.examsUpdated ==
                                          null ||
                                      widget.examSync!.needsInteraction ||
                                      widget.examSync!.error != null))
                                OutlinedButton.icon(
                                  key: const ValueKey('calendar-all-exams'),
                                  onPressed: openExams,
                                  icon: const Icon(
                                    Icons.assignment_outlined,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'All exams',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: c.ink,
                                    backgroundColor: c.surface,
                                    side: BorderSide(color: c.line),
                                    shape: const StadiumBorder(),
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (widget.examSync != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: StaleExamWarning(sync: widget.examSync!),
                          ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Previous week',
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                chooseDay(
                                  day.subtract(const Duration(days: 7)),
                                );
                              },
                              icon: const Icon(
                                PhosphorIconsRegular.caretLeft,
                                size: 16,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${monday.day} ${campusMonths[monday.month - 1]} – ${monday.add(const Duration(days: 6)).day} ${campusMonths[monday.add(const Duration(days: 6)).month - 1]}',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12, color: c.ink2),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next week',
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                chooseDay(day.add(const Duration(days: 7)));
                              },
                              icon: const Icon(
                                PhosphorIconsRegular.caretRight,
                                size: 16,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(
                          height:
                              60 +
                              (MediaQuery.textScalerOf(context).scale(90) - 90),
                          child: PageView.builder(
                            controller: _weekController,
                            onPageChanged: (page) {
                              if (page == _visibleWeekPage) return;
                              final offset = page - _visibleWeekPage;
                              _visibleWeekPage = page;
                              HapticFeedback.selectionClick();
                              chooseDay(day.add(Duration(days: offset * 7)));
                            },
                            itemBuilder: (context, page) {
                              final pageMonday = _weekAnchor!.add(
                                Duration(days: (page - _initialWeekPage) * 7),
                              );
                              return Row(
                                children: List.generate(7, (i) {
                                  final d = pageMonday.add(Duration(days: i));
                                  final on = sameDay(day, d);
                                  final daily = eventsOn(d);
                                  final dayExams = daily
                                      .where(isExamEvent)
                                      .toList();
                                  final examDay = dayExams.isNotEmpty;
                                  final completedExamDay =
                                      examDay &&
                                      dayExams.every(
                                        (event) => isExamComplete(
                                          event,
                                          now.subtract(
                                            const Duration(hours: 2),
                                          ),
                                        ),
                                      );
                                  final examAccent = completedExamDay
                                      ? c.fynbos
                                      : c.amber;
                                  return Expanded(
                                    child: RidgePress(
                                      label:
                                          '${campusDays[d.weekday - 1]}, ${d.day} ${campusMonths[d.month - 1]}${examDay
                                              ? completedExamDay
                                                    ? ', exams completed'
                                                    : ', exam scheduled'
                                              : ''}',
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        chooseDay(d);
                                      },
                                      child: AnimatedContainer(
                                        key: ValueKey(
                                          'calendar-day-${d.year}-${d.month}-${d.day}',
                                        ),
                                        duration: context.reduceMotion
                                            ? Duration.zero
                                            : RidgeMotion.quick,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: on
                                              ? c.primary
                                              : examDay
                                              ? examAccent.withValues(
                                                  alpha: .11,
                                                )
                                              : Colors.transparent,
                                          border: examDay
                                              ? Border.all(
                                                  color: examAccent.withValues(
                                                    alpha: .55,
                                                  ),
                                                )
                                              : null,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Text(
                                              campusDays[i].substring(0, 1),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: on
                                                    ? c.onPrimary
                                                    : c.ink3,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Stack(
                                              clipBehavior: Clip.none,
                                              children: [
                                                Text(
                                                  '${d.day}',
                                                  style: RidgeType.display(
                                                    21,
                                                    color: on
                                                        ? c.onPrimary
                                                        : c.ink,
                                                  ),
                                                ),
                                                if (!examDay &&
                                                    daily.isNotEmpty)
                                                  Positioned(
                                                    right: -8,
                                                    top: 3,
                                                    child: Container(
                                                      width: 5,
                                                      height: 5,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        color: on
                                                            ? c.onPrimary
                                                            : c.course(
                                                                daily
                                                                    .first
                                                                    .courseCode,
                                                              ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              );
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 8),
                          child: CalendarActionLayout(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ScheduleDateAction(
                                  label: 'Go to date',
                                  icon: Icons.calendar_month_outlined,
                                  onPressed: pickDate,
                                ),
                                AnimatedSwitcher(
                                  duration: context.reduceMotion
                                      ? Duration.zero
                                      : RidgeMotion.standard,
                                  switchInCurve: RidgeMotion.enter,
                                  switchOutCurve: RidgeMotion.curve,
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                        opacity: animation,
                                        child: ScaleTransition(
                                          scale: Tween<double>(
                                            begin: .9,
                                            end: 1,
                                          ).animate(animation),
                                          child: child,
                                        ),
                                      ),
                                  child: selected != null && !sameDay(day, now)
                                      ? ScheduleDateAction(
                                          key: const ValueKey('today'),
                                          label: 'Today',
                                          icon: Icons.my_location_rounded,
                                          emphasized: true,
                                          onPressed: () => chooseDay(now),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children:
                                [
                                      'All',
                                      'Classes',
                                      if (hasExams) 'Exams',
                                      'Tests',
                                      'Events',
                                    ]
                                    .map(
                                      (f) => Padding(
                                        padding: const EdgeInsets.only(
                                          right: 8,
                                        ),
                                        child: RidgeChip(
                                          f,
                                          selected: effectiveFilter == f,
                                          onSelected: () =>
                                              setState(() => filter = f),
                                        ),
                                      ),
                                    )
                                    .toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (calendar.loading)
              const SliverToBoxAdapter(child: Center(child: RidgeLoader())),
            if (calendar.error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RidgeNote(calendar.error!),
                      TextButton(
                        onPressed: () => calendar.showWeek(day, force: true),
                        child: const Text('Retry this week'),
                      ),
                    ],
                  ),
                ),
              ),
            if (!widget.briefing.portal.authenticated)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: RidgeCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'A day that’s yours.',
                          style: RidgeType.display(24),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Connect your UCT account to see your classes, tests and events here.',
                          style: TextStyle(color: c.ink2),
                        ),
                        const SizedBox(height: 16),
                        RidgeButton(
                          label: 'Sign in with UCT',
                          onPressed: widget.onSignIn,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (calendar.loading && events.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: RidgeLoadingCards(count: 3),
                ),
              )
            else if (events.isEmpty)
              SliverToBoxAdapter(
                child: RidgeEntrance(
                  key: ValueKey('$day$filter'),
                  child: RidgeEmpty(
                    title: widget.briefing.portal.authenticated
                        ? calendar.error != null
                              ? 'Calendar unavailable'
                              : 'No events on this day'
                        : 'Your day, at a glance.',
                    message: widget.briefing.portal.authenticated
                        ? calendar.error != null
                              ? 'Some calendar information could not be loaded. Retry before relying on this schedule.'
                              : 'UCT returned no events for this date. Choose another day or check your filters.'
                        : 'Your personal schedule will appear here once connected.',
                  ),
                ),
              )
            else
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: ScheduleTimeline(
                    events: events,
                    date: day,
                    now: now,
                    store: widget.store,
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 130)),
          ],
        ),
      );
    },
  );
}

/// Compact timetable rows with a shared time rail and no individual cards.
