import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/portal/student_models.dart' show clockTime;
import 'today_facts.dart';

/// What stands on the poster of a date, and under it.
class ComingWords {
  const ComingWords({
    required this.day,
    required this.wait,
    required this.detail,
    required this.spoken,
    this.start,
  });

  /// [details] are from the event's own page, which knows when and where.
  factory ComingWords.of(
    ComingDate date,
    DateTime now, [
    EventDetails? details,
  ]) {
    final days = daysFrom(now, date.day);
    final weekday = campusDays[date.day.weekday - 1];
    final wait = switch (days) {
      <= 1 || > 6 => '',
      _ => 'in $days days',
    };
    final (start, detail) = switch (date) {
      ComingHoliday(:final last) => (
        null,
        last == date.day
            ? 'Public holiday'
            : 'Public holidays, $weekday to ${campusDays[last.weekday - 1]}',
      ),
      ComingOther(:final start, :final detail) => (start, detail),
      ComingEvent(:final event) => _event(event, now, details),
    };
    final written =
        '$weekday ${date.day.day} ${campusMonths[date.day.month - 1]}';
    return ComingWords(
      day: switch (days) {
        <= 0 => 'Today',
        1 => 'Tomorrow',
        _ => weekday,
      },
      wait: wait,
      detail: _capital(detail),
      start: start,
      spoken: [
        date.title,
        switch (days) {
          <= 0 => 'Today, $written',
          1 => 'Tomorrow, $written',
          _ => wait.isEmpty ? written : '$written, $wait',
        },
        if (detail.isNotEmpty) _capital(detail),
      ].join('. '),
    );
  }

  /// "Today", "Tomorrow", or the weekday.
  final String day;

  /// "in 3 days" within the week, and otherwise nothing.
  final String wait;

  /// "Friday, in 2 days".
  String get when => wait.isEmpty ? day : '$day, $wait';

  /// "18:00 · Kramer Building". Empty when nobody has said more.
  final String detail;

  /// All of it for a screen reader, with the whole date.
  final String spoken;

  /// The published campus time on that day.
  final DateTime? start;

  static (DateTime?, String) _event(
    CampusEvent event,
    DateTime now,
    EventDetails? details,
  ) {
    final next = details == null
        ? event.start
        : [
            for (final session in details.sessions)
              if (session.start case final start? when !start.isBefore(now))
                start,
          ].firstOrNull;
    // The poster has the first day, so a time of another one would mislead.
    final start = next != null && daysFrom(event.first, next) == 0
        ? next
        : null;
    final place = details == null || details.place.isEmpty
        ? event.place
        : details.place;
    return (
      start,
      [
        [
          if (start != null) clockTime(start),
          // How long a series goes on is on its own page.
          if (!event.isOneDay && event.span(details) == EventSpan.lasts)
            'until ${dateName(event.last, now)}',
        ].join(', '),
        place,
      ].where((words) => words.isNotEmpty).join(' · '),
    );
  }

  static String _capital(String words) =>
      words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);
}
