import '../../data/campus_info/academic_dates.dart';
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/library_hours.dart';
import '../../data/campus_info/published_text.dart';
import '../../data/campus_info/usual_hours.dart';
import '../../data/freshness.dart';
import '../../data/live/live.dart';
import '../../data/portal/student_models.dart' show uctTime;
import 'today_libraries.dart';

/// What the official pages say about today, ready to be drawn.
///
/// Opening hours count only from a copy of the last day. Dates that are set for
/// the whole year count for as long as their source says. Without a good copy
/// the fact is null and its tile is not there: nothing is ever guessed.
class TodayFacts {
  const TodayFacts({
    this.year,
    this.way,
    this.libraries,
    this.gym,
    this.events = const [],
    this.holidays = const [],
    this.quarter,
    this.guide,
  });

  /// [leads] says whether a library is on the campus the student chose.
  factory TodayFacts.of(
    LiveData live,
    DateTime now, {
    bool Function(LibraryPlace library)? leads,
  }) {
    final terms = _lasting(live.terms, now);
    final days = _lasting(live.academicDays, now);
    final year = terms == null && days == null
        ? null
        : AcademicYear(terms: terms ?? const [], days: days);
    return TodayFacts(
      year: year,
      way: year == null ? null : YearWay.of(year, now),
      libraries: switch (_current(live.libraryHours, now)) {
        final hours? => LibrariesToday.of(hours, now, leads: leads),
        null => null,
      },
      gym: switch (_current(live.feed(gymSource), now)) {
        final hours? => GymToday.of(hours, now, year),
        null => null,
      },
      events: _events(live, now),
      holidays: year == null ? const [] : nextHolidays(year, now),
      quarter: year == null ? null : QuarterWeek.at(year, now),
      guide: year == null ? null : guideFor(year, now),
    );
  }

  final AcademicYear? year;
  final YearWay? way;
  final LibrariesToday? libraries;
  final GymToday? gym;

  /// The next two that have not begun on an earlier day, within a month.
  final List<CampusEvent> events;

  /// The next public holiday within three weeks, and those right after it.
  final List<AcademicDate> holidays;
  final QuarterWeek? quarter;
  final GuideHint? guide;
}

/// What is on today is only said from a copy of the last day. Something that
/// is still to come may be told from an older one.
List<CampusEvent> _events(LiveData live, DateTime now) {
  final today = _current(live.events, now) != null;
  final all = _lasting(live.events, now)?.events ?? const <CampusEvent>[];
  return all
      .where((event) {
        final days = daysFrom(now, event.first);
        return !event.isOver(now) && days >= (today ? 0 : 1) && days <= 30;
      })
      .take(2)
      .toList();
}

/// One of the next dates that concern a student.
sealed class ComingDate {
  const ComingDate(this.day, this.title);

  final DateTime day;
  final String title;
}

/// A public holiday, with those that follow it directly.
class ComingHoliday extends ComingDate {
  const ComingHoliday(super.day, super.title, {required this.last});

  final DateTime last;
}

class ComingEvent extends ComingDate {
  ComingEvent(this.event) : super(event.first, event.title);

  final CampusEvent event;
}

/// An exam, or something in the student's own calendar. [source] is what it
/// opens.
class ComingOther extends ComingDate {
  const ComingOther(
    super.day,
    super.title, {
    required this.detail,
    required this.source,
    this.start,
    this.isExam = false,
  });

  final String detail;
  final Object source;

  /// The campus time it begins at. Null for a whole day.
  final DateTime? start;
  final bool isExam;
}

/// The next [most] of [dates]. An event never pushes out what is the student's
/// own, or a holiday.
List<ComingDate> nextDates(Iterable<ComingDate> dates, {int most = 4}) {
  int byDay(ComingDate a, ComingDate b) => a.day.compareTo(b.day);
  final sorted = [...dates]..sort(byDay);
  final kept = sorted.where((date) => date is! ComingEvent).take(most).toList();
  final events = sorted.whereType<ComingEvent>().take(most - kept.length);
  return [...kept, ...events]..sort(byDay);
}

/// For what is only true today.
T? _current<T extends Object>(LiveFeed<T> feed, DateTime now) =>
    switch (feed.value) {
      final LiveCopy<T> copy when copy.isCurrent(now) => copy.value,
      _ => null,
    };

/// For what holds as long as its source says.
T? _lasting<T extends Object>(LiveFeed<T> feed, DateTime now) =>
    switch (feed.value) {
      final LiveCopy<T> copy
          when copy.problem != LiveProblem.changed &&
              !isOld(uctTime(copy.checkedAt), now, copy.goodFor) =>
        copy.value,
      _ => null,
    };

DateTime _day(DateTime time) => DateTime.utc(time.year, time.month, time.day);

/// The days between here and the next big date of the academic year.
class YearWay {
  const YearWay({required this.until, this.first, this.stops = const []});

  static YearWay? of(AcademicYear year, DateTime now) {
    final season = year.seasonOn(now);
    final after = year.after(now).toList();
    const big = {
      AcademicKind.quarter,
      AcademicKind.vacation,
      AcademicKind.registration,
      AcademicKind.exams,
      AcademicKind.supplementary,
    };
    final until = season?.kind == AcademicKind.vacation
        // What a vacation is counted towards, whatever else is in between.
        ? after
                  .where((date) => date.kind == AcademicKind.quarter)
                  .firstOrNull ??
              after.firstOrNull
        : after.where((date) => big.contains(date.kind)).firstOrNull ??
              after.firstOrNull;
    if (until == null) return null;

    final stops = <AcademicDate>[];
    for (final date in after) {
      if (!date.first.isBefore(until.first)) break;
      if (date.kind != AcademicKind.holiday) stops.add(date);
    }
    return YearWay(until: until, first: season?.first, stops: stops);
  }

  /// The first day of the quarter during a vacation, otherwise the next part
  /// of the year.
  final AcademicDate until;

  /// When the part of the year that leads there began.
  final DateTime? first;

  /// What is on the way, such as registration. Public holidays have their own
  /// place on the page.
  final List<AcademicDate> stops;

  int days(DateTime now) => daysFrom(now, until.first);

  /// How much of the way is behind [time], from 0 to 1. Null when nobody knows
  /// where it began.
  double? gone(DateTime time) => switch (first) {
    null => null,
    final first => switch (until.first.difference(first).inMinutes) {
      <= 0 => 1,
      final way => (time.difference(first).inMinutes / way).clamp(0, 1),
    },
  };
}

/// The gym's printed hours for a day like today. They are usual hours: nobody
/// has promised today, so nothing says "open now".
class GymToday {
  const GymToday({required this.time, this.span});

  /// Null unless exactly one printed line is about a day like this one. In a
  /// vacation and on a public holiday the page has to say so itself, and while
  /// UCT's calendar is unknown nobody can tell what kind of day it is.
  static GymToday? of(
    List<UsualHours> hours,
    DateTime now,
    AcademicYear? year,
  ) {
    if (year == null) return null;

    final holiday = year.holidayOn(now) != null;
    final vacation = year.seasonOn(now)?.kind == AcademicKind.vacation;
    // Christmas Day is both, and a page only ever speaks of one of them.
    if (holiday && vacation) return null;
    final word = holiday
        ? 'holiday'
        : vacation
        ? 'vacation'
        : null;
    final today = hours.where(
      (line) => word == null
          ? line.weekdays.contains(now.weekday) &&
                !line.period.toLowerCase().contains('vacation')
          : '${line.period} ${line.days}'.toLowerCase().contains(word),
    );
    if (today.length != 1) return null;

    final time = today.single.time;
    final parts = RegExp(r'^(\S+)\s*(?:to|[-–—])\s*(\S+)$').firstMatch(time);
    return GymToday(
      time: time,
      span: parts == null ? null : hourSpan(parts[1]!, parts[2]!),
    );
  }

  /// As printed.
  final String time;
  final HourSpan? span;

  /// Whether those hours are running at [now].
  bool runs(DateTime now) {
    final minute = now.hour * 60 + now.minute;
    return span != null && minute >= span!.from && minute < span!.to;
  }

  /// "until 20:00". Empty when the page has it in words only.
  String get until => span == null ? '' : 'until ${clock(span!.to)}';
}

/// The next public holiday within three weeks, with those on the days right
/// after it: Christmas Day and the Day of Goodwill are one break.
List<AcademicDate> nextHolidays(AcademicYear year, DateTime now) {
  final today = _day(now);
  final found = <AcademicDate>[];
  for (final date in year.dates) {
    if (date.kind != AcademicKind.holiday || date.first.isBefore(today)) {
      continue;
    }
    if (found.isEmpty) {
      if (daysFrom(now, date.first) > 21) break;
      found.add(date);
    } else if (daysFrom(found.last.last, date.first) == 1) {
      found.add(date);
    } else if (date.first != found.last.first) {
      break;
    }
  }
  return found;
}

/// Where in the quarter this week is.
class QuarterWeek {
  const QuarterWeek({required this.date, required this.week, required this.of});

  static QuarterWeek? at(AcademicYear year, DateTime now) {
    final date = year
        .on(now)
        .where((date) => date.kind == AcademicKind.quarter)
        .firstOrNull;
    if (date == null) return null;

    DateTime monday(DateTime day) =>
        _day(day).subtract(Duration(days: day.weekday - 1));
    final first = monday(date.first);
    int week(DateTime day) => monday(day).difference(first).inDays ~/ 7 + 1;
    return QuarterWeek(date: date, week: week(now), of: week(date.last));
  }

  final AcademicDate date;
  final int week;
  final int of;
}

/// A guide that this part of the year asks for. [topic] is one of Ridge's
/// practical guides, whose content comes from UCT when it is opened.
typedef GuideHint = ({String topic, String why});

/// Only when a date that UCT published supports it.
GuideHint? guideFor(AcademicYear year, DateTime now) {
  int away(AcademicDate date) => daysFrom(now, date.first);
  AcademicDate? near(AcademicKind kind, {int before = 0, int after = 0}) => year
      .dates
      .where(
        (date) =>
            date.kind == kind && away(date) <= before && away(date) >= -after,
      )
      .firstOrNull;

  final started = near(AcademicKind.quarter, after: 14);
  if (started != null && RegExp('^[13]').hasMatch(started.name)) {
    return (topic: 'courses', why: 'New courses have just started');
  }
  final registration = near(AcademicKind.registration, before: 21, after: 14);
  if (registration != null) {
    return (
      topic: 'parking',
      why: away(registration) > 0
          ? academicWords(registration, now)
          : 'Before lectures start',
    );
  }
  final exams = near(AcademicKind.exams, before: 3, after: 28);
  if (exams != null && !now.isAfter(exams.last.add(const Duration(days: 1)))) {
    return (
      topic: 'exams',
      why: away(exams) > 0 ? academicWords(exams, now) : 'If you can’t write',
    );
  }
  if (near(AcademicKind.results, before: 3, after: 14) case final results?) {
    return (
      topic: 'transcript',
      why: away(results) > 0 ? academicWords(results, now) : 'Results are out',
    );
  }
  return null;
}
