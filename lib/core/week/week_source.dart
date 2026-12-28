import 'package:flutter/foundation.dart';

import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/live/live_data.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/schedule/campus_briefing.dart';
import '../home_widgets/coursework_feed.dart';
import 'week_ahead.dart';

/// Puts a [WeekAhead] together from what Ridge has already loaded. It never
/// asks UCT or Amathuba for anything.
class WeekSource {
  WeekSource({
    required this.briefing,
    required this.personal,
    this.live,
    CourseworkFeed? coursework,
  }) : coursework = coursework ?? CourseworkFeed.instance;

  final CampusBriefing briefing;
  final PersonalCalendar personal;
  final LiveData? live;
  final CourseworkFeed coursework;

  /// Notifies when a week may read otherwise.
  late final Listenable changes = Listenable.merge([
    briefing,
    briefing.portal,
    briefing.classes,
    personal,
    reminded,
  ]);

  /// The same, without what `CalendarReminders` listens to already.
  late final Listenable reminded = Listenable.merge([
    coursework,
    ?live?.academicChanges,
  ]);

  /// The week that starts on [monday], as somebody reads it at the instant [at].
  WeekAhead read(DateTime monday, {required DateTime at}) {
    final from = campusInstant(monday);
    final portal = briefing.portal;
    final account = !personal.isVisitor || portal.authenticated;
    // The briefing has this week and the next. Schedule may have saved more.
    final briefed =
        briefing.eventsUntil?.isAfter(campusInstant(monday)) ?? false;
    final saved = briefed ? null : briefing.classes.week(monday);
    return WeekAhead(
      monday: monday,
      at: at,
      hasAccount: account,
      events: !account
          ? const []
          : briefed
          ? briefing.events
          : saved?.events ?? const [],
      eventsAt: !account
          ? null
          : briefed
          ? briefing.eventsAt
          : saved?.savedAt,
      covers: briefed ? briefing.covers : (_) => saved?.complete ?? false,
      exams: account ? portal.examEvents : const [],
      work: switch (coursework.items) {
        null => null,
        // What is due just between the two weeks is in both.
        final items => {
          for (final item in [...?coursework.later, ...items]) item.id: item,
        }.values,
      },
      workAt: coursework.synced,
      workUntil: coursework.knownUntil,
      hasWork: account && !coursework.ended,
      own: personal.between(from, from.add(const Duration(days: 7))),
      tasks: personal.tasks,
      year: live?.academicYear,
    );
  }

  /// Whether this student has classes, and UCT teaches or examines in the week
  /// of [monday].
  bool isUsual(DateTime monday) {
    final year = live?.academicYear;
    return year != null &&
        !personal.isVisitor &&
        briefing.events.isNotEmpty &&
        [for (var i = 0; i < 5; i++) monday.add(Duration(days: i))].any((day) {
          final kind = year.seasonOn(day)?.kind;
          return kind == AcademicKind.quarter ||
              kind == AcademicKind.exams ||
              kind == AcademicKind.consolidation;
        });
  }
}
