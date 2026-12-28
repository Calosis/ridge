import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../core/course_names.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_words.dart' show dayName;
import '../../data/campus_info/year_way.dart';
import '../../data/freshness.dart';
import '../../data/personal/personal_models.dart' show campusInstant;
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/schedule/student_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import '../campus/campus_explorer.dart';
import '../campus_info/academic_dates_page.dart';
import '../campus/live_campus_page.dart';
import '../exams/day/exam_day_card.dart';
import '../exams/exam_widgets.dart';
import '../exams/exams_page.dart';
import '../personal/personal_look.dart';
import '../personal/personal_sheets.dart';
import 'tiles/tile_frame.dart';
import 'today_plan.dart';
import 'today_thread.dart';
import 'today_way.dart';

/// What is in the student's day now. [now] is campus time.
TodayPlan todayPlan(CampusStore store, CampusBriefing briefing, DateTime now) {
  final midnight = campusInstant(DateTime.utc(now.year, now.month, now.day));
  return TodayPlan(
    // Without an answer from UCT, those that were saved.
    events: briefing.events,
    exams: store.studentPortal.examEvents,
    // As far as the timetable from UCT reaches.
    own: store.personal.between(
      midnight,
      midnight.add(const Duration(days: 14)),
    ),
    nameOf: CourseNames.instance.nameOf,
    now: now,
  );
}

/// The two halves of a day. The pins stand between them on a phone.
enum TodayPart {
  /// The answer to "what is next?": the class that is on or coming up, an exam
  /// that is close, or how long until there is something.
  lead,

  /// The shape of the rest of the day, and what is worth knowing about it.
  rest,
}

/// One half of the day.
///
/// A visitor only gets what they added themselves, and otherwise how far the
/// academic year is.
class TodayDay extends StatelessWidget {
  const TodayDay({
    super.key,
    required this.part,
    required this.store,
    required this.briefing,
    required this.plan,
    required this.way,
    required this.vacation,
    required this.onOpen,
    required this.onDay,
    required this.onRetry,
    this.apart = false,
  });

  final TodayPart part;
  final CampusStore store;
  final CampusBriefing briefing;
  final TodayPlan plan;

  /// Where the academic year leads. Null while UCT's calendar is unknown.
  final YearWay? way;
  final bool vacation;
  final ValueChanged<TodayItem> onOpen;

  /// Opens the whole day.
  final VoidCallback onDay;
  final VoidCallback onRetry;

  /// Whether the rest of the day stands away from what is above it, as a group
  /// of its own.
  final bool apart;

  @override
  Widget build(BuildContext context) {
    final portal = store.studentPortal;
    final waiting =
        !briefing.covers(plan.today) &&
        switch (portal.session) {
          StudentSession.active =>
            briefing.updatedAt == null && briefing.loading,
          // UCT has not answered yet for a student who was signed in.
          StudentSession.unconfirmed => !portal.offline,
          _ => false,
        };
    final (state, child) =
        waiting &&
            plan.examDay == null &&
            plan.closeExam == null &&
            plan.ahead.isEmpty
        ? (
            'loading',
            part == TodayPart.lead
                ? const TodayDayLoading()
                : const SizedBox.shrink(),
          )
        : (
            // A new class or a new state cross-fades. A tick of the clock
            // only updates what is already there.
            [
              plan.examDay?.lead.start,
              plan.closeExam?.start,
              plan.ahead.firstOrNull?.start,
              plan.ahead.firstOrNull?.title,
              plan.ahead.isEmpty ? plan.next?.start : null,
            ].join('|'),
            _content(context, waiting: waiting),
          );
    final day = KeyedSubtree(key: ValueKey(state), child: child);
    if (context.reduceMotion) return day;

    return RidgeResize(
      duration: RidgeMotion.emphasized,
      curve: RidgeMotion.enter,
      clipBehavior: Clip.none,
      child: AnimatedSwitcher(
        duration: RidgeMotion.emphasized,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [
            for (final old in previous)
              Positioned(top: 0, left: 0, right: 0, child: old),
            ?current,
          ],
        ),
        child: day,
      ),
    );
  }

  /// What to know about the classes above it: that some or all of them are
  /// missing, or when they were last read.
  Widget? _note(DateTime now) {
    final portal = store.studentPortal;
    final at = briefing.eventsAt;
    if (portal.offline) {
      return at == null
          ? RidgeCard(
              padding: EdgeInsets.zero,
              child: RidgeTrouble(
                Trouble.offline,
                what: 'your classes',
                onRetry: portal.restore,
                compact: true,
              ),
            )
          : RidgeUpdated(
              at,
              goodFor: StudentTimetable.goodFor,
              onRetry: portal.restore,
            );
    }
    final error = portal.authenticated ? briefing.error ?? '' : '';
    if (error.isEmpty) return null;
    if (at == null) {
      return RidgeCard(
        padding: EdgeInsets.zero,
        child: RidgeTrouble(
          briefing.trouble ?? Trouble.noAnswer,
          what: 'your classes',
          onRetry: onRetry,
          compact: true,
        ),
      );
    }
    return isOld(at, campusInstant(now), StudentTimetable.goodFor)
        ? RidgeUpdated(at, goodFor: StudentTimetable.goodFor, onRetry: onRetry)
        : RidgeNote(error, action: 'Try again', onAction: onRetry);
  }

  Widget _content(BuildContext context, {required bool waiting}) {
    final session = store.studentPortal.session;
    final student =
        session == StudentSession.active ||
        session == StudentSession.unconfirmed;
    // Whether everything on today is here. For a visitor that is what they
    // added themselves.
    final known =
        session == StudentSession.visitor || briefing.covers(plan.today);
    final note = _note(plan.now);
    final exam = plan.closeExam;
    final examDay = plan.examDay;
    final examFirst = plan.examFirst;
    final ahead = plan.ahead;
    void exams() =>
        ridgePush(context, ExamsPage(sync: store.examSync, store: store));
    // Nothing more today, or it is not known whether there is.
    final free =
        ahead.isEmpty &&
        student &&
        !examFirst &&
        (known || note == null && !waiting);
    final next = ahead.isEmpty ? _next(plan) : null;
    // Nothing for as far as the timetable goes.
    final quiet =
        free && known && plan.next == null && briefing.covers(_lastDay(plan));
    final visitor =
        !student &&
        ahead.isEmpty &&
        next == null &&
        exam == null &&
        examDay == null;
    final farExam = exam == null
        ? plan.exams.where((exam) => plan.daysTo(exam) <= 60).firstOrNull
        : null;

    Widget cards(TodayPart part) {
      final examCard = examDay != null
          ? ExamDayCard(day: examDay, store: store)
          : exam == null
          ? null
          : ExamCard(
              event: exam,
              store: store,
              note: examNote(store.examSync, exam, plan.now),
              roomy: true,
            );
      final day = [
        if (ahead.isNotEmpty)
          _card(context, ahead.first, plan)
        else if (quiet || visitor)
          ?_way(context, exam: farExam, onExam: exams, quiet: quiet)
        else ...[
          if (free && !known)
            RidgeNote(
              'Your classes haven’t loaded yet.',
              action: 'Try again',
              onAction: onRetry,
            )
          else if (free)
            Semantics(
              header: true,
              child: Text(_freeTitle(plan), style: context.type.heading),
            ),
          if (next != null) ...[
            if (free) const SizedBox(height: RidgeSpace.m),
            _card(context, next, plan, eyebrow: _dayOf(next, plan)),
          ],
        ],
      ];
      // One of them leads. The other follows in the rest of the day.
      final (
        first,
        second,
      ) = examDay != null && !examDay.isToday && ahead.isNotEmpty
          // What is left of the evening before stays right under the exam.
          ? (
              [?examCard, const SizedBox(height: TileFrame.between), ...day],
              const <Widget>[],
            )
          : examFirst || day.isEmpty
          ? ([?examCard], day)
          : (day, [?examCard]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: part == TodayPart.lead
            ? [...first, if (first.isEmpty) ?note]
            : second,
      );
    }

    if (part == TodayPart.lead) return cards(TodayPart.lead);

    final alone =
        ahead.isEmpty && next == null && exam == null && !quiet && !free;
    final second = cards(TodayPart.rest) as Column;
    final nextKnown =
        next != null && briefing.covers(next.day) && plan.nextDay.length > 1;
    final line = [
      if (second.children.isNotEmpty) second,
      if (ahead.length > 1)
        TodayThread(
          title: 'Later today',
          most: context.window.compact ? 3 : null,
          onMore: onDay,
          items: ahead,
          onOpen: onOpen,
          onNew: () => _add(context, plan),
          onAdd: known
              ? (start, end) => _add(context, plan, start: start, end: end)
              : null,
        )
      else if (nextKnown)
        TodayThread(
          title: plan.nextIsTomorrow
              ? 'Later tomorrow'
              : 'Later on ${campusDays[next.day.weekday - 1]}',
          most: context.window.compact ? 3 : null,
          onMore: onDay,
          items: plan.nextDay,
          today: false,
          onOpen: onOpen,
          onNew: () => _add(context, plan, day: next.day),
          onAdd: (start, end) =>
              _add(context, plan, day: next.day, start: start, end: end),
        ),
      if (plan.allDay.isNotEmpty)
        RidgeGroup(
          inset: TileFrame.inside,
          children: [
            for (final item in plan.allDay)
              RidgeRow(
                title: item.title,
                subtitle: 'All day',
                onTap: () => onOpen(item),
              ),
          ],
        ),
      if (!alone) ?note,
      // A day without a card of its own still takes something.
      if (ahead.length < 2 && !nextKnown)
        TileButton(
          icon: PhosphorIconsBold.plus,
          label: addOwnLabel,
          onTap: () => _add(context, plan),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A button alone is no group.
        if (apart && line.first is! TileButton)
          const SizedBox(height: TileFrame.apart - TileFrame.between),
        for (final (i, part) in line.indexed) ...[
          if (i > 0) const SizedBox(height: TileFrame.between),
          part,
        ],
      ],
    );
  }

  /// A day with nothing on it: how long until there is.
  Widget? _way(
    BuildContext context, {
    required StudentEvent? exam,
    required VoidCallback onExam,
    required bool quiet,
  }) {
    final now = plan.now;
    if (exam != null) {
      final start = uctTime(exam.start!);
      return TodayWay(
        days: plan.daysTo(exam),
        words: 'until your ${examName(exam)} exam',
        detail: '${dayName(start, now)} at ${clockTime(start)}',
        // Nobody knows where the way to an exam began, so it begins today.
        gone: 0,
        goal: 'Exam',
        onTap: onExam,
      );
    }
    final way = this.way;
    if (way == null) {
      return quiet
          ? TodayWay(
              words: _freeTitle(plan),
              detail: 'Nothing on your timetable this week or next.',
              onTap: () => ridgePush(context, AcademicDatesPage(store: store)),
            )
          : null;
    }
    final until = way.until;
    return TodayWay(
      days: way.days(now),
      words: wayWords(until),
      detail: [
        dayName(until.first, now),
        if (quiet && !vacation) 'Nothing on your timetable this week or next',
      ].join('\n'),
      gone: way.gone(now),
      stops: [
        for (final stop in way.stops)
          if (way.gone(stop.first) case final at?)
            (at: at, label: stop.name, date: wayDate(stop.first)),
      ],
      goal: until.kind == AcademicKind.quarter ? 'Lectures' : until.name,
      onTap: () =>
          ridgePush(context, AcademicDatesPage(store: store, day: until.first)),
    );
  }

  /// The Sunday of next week, where the timetable ends.
  static DateTime _lastDay(TodayPlan plan) =>
      plan.today.add(Duration(days: 14 - plan.today.weekday));

  static String _freeTitle(TodayPlan plan) =>
      plan.done > 0 ? 'That’s it for today.' : 'No classes today.';

  /// What comes first after today. Null when something before it may be
  /// missing.
  TodayItem? _next(TodayPlan plan) {
    final next = plan.next;
    return next == null || !plan.nextIsTomorrow && !briefing.covers(next.day)
        ? null
        : next;
  }

  static String _dayOf(TodayItem item, TodayPlan plan) {
    final weekday = campusDays[item.day.weekday - 1];
    final day = switch (campusDaysBetween(plan.now, item.day)) {
      1 => 'Tomorrow',
      < 7 => weekday,
      _ => '$weekday ${item.day.day} ${campusMonths[item.day.month - 1]}',
    };
    final count = plan.nextDay.length;
    return count > 1 ? '$day, first of $count' : day;
  }

  void _add(
    BuildContext context,
    TodayPlan plan, {
    DateTime? day,
    DateTime? start,
    DateTime? end,
  }) => addToDay(
    context,
    store,
    briefing,
    day ?? plan.today,
    start: start,
    end: end,
  );

  Widget _card(
    BuildContext context,
    TodayItem item,
    TodayPlan plan, {
    String? eyebrow,
  }) {
    final own = switch (item) {
      final TodayOwn own => own,
      _ => null,
    };
    return RidgeClassCard(
      title: item.title,
      detail: own == null
          ? item.detail
          : [?item.detail, 'added by you'].join(' · '),
      start: item.start,
      end: item.publishedEnd,
      now: plan.now,
      paint: own == null
          ? context.rc.coursePaint(item.courseCode)
          : personalPaint(context, own.entry),
      venue: item.venue,
      venueFallback: own == null ? 'No venue listed' : null,
      roomy: true,
      mark: own != null
          ? RidgeGlyph(
              personalIcon(own.entry.kind),
              color: personalPaint(context, own.entry).tone,
              size: 40,
            )
          : item.courseCode.isEmpty
          ? null
          : RidgeCourseMark(item.courseCode),
      eyebrow: eyebrow,
      onTap: () => onOpen(item),
      onVenue: () => _venue(context, item.venue),
    );
  }

  void _venue(BuildContext context, String venue) {
    final place = CampusExplorer(store.content).matchVenue(venue);
    ridgePush(
      context,
      LiveCampusPage(
        store: store,
        initialPosition: place?.id,
        initialSearch: place == null ? venue : null,
      ),
    );
  }
}

/// Asks for something of the student's own on [day].
void addToDay(
  BuildContext context,
  CampusStore store,
  CampusBriefing briefing,
  DateTime day, {
  DateTime? start,
  DateTime? end,
}) => unawaited(
  addPersonalItem(
    context,
    store,
    start: start,
    end: end,
    day: day,
    // UCT's entries, or null for a day that has not loaded.
    events: (day) => briefing.covers(day)
        ? [
            for (final event in briefing.events)
              if (event.start case final start?)
                if (campusDaysBetween(day, uctTime(start)) == 0) event,
          ]
        : null,
  ),
);

/// The shape of a class card and the line that will run down from it.
class TodayDayLoading extends StatelessWidget implements RidgeStandIn {
  const TodayDayLoading({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgeSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 146,
            clipBehavior: Clip.antiAlias,
            decoration: ShapeDecoration(
              color: c.surface,
              shape: ridgeShape(RidgeRadius.card),
            ),
            child: const Padding(
              padding: EdgeInsets.all(TileFrame.inside),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBlock(width: 84),
                  SizedBox(height: 12),
                  SkeletonBlock(width: 220, height: 20),
                  SizedBox(height: 10),
                  SkeletonBlock(width: 120),
                  Spacer(),
                  SkeletonBlock(width: 150, height: 14),
                ],
              ),
            ),
          ),
          const SizedBox(height: TileFrame.between),
          Container(
            padding: const EdgeInsets.all(TileFrame.inside),
            decoration: ShapeDecoration(
              color: c.surface,
              shape: ridgeShape(RidgeRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBlock(width: 72, height: 12),
                for (final width in [130.0, 96.0])
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: Row(
                      children: [
                        const SkeletonBlock(width: 52, height: 30),
                        const SizedBox(width: RidgeSpace.l),
                        SkeletonBlock(width: width, height: 14),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
