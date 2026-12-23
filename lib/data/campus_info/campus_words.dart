import '../../core/campus_clock.dart' show campusDays, campusMonths;
import '../portal/student_models.dart' show clockTime;
import 'academic_dates.dart';
import 'library_hours.dart';
import 'published_text.dart';

/// How Ridge says campus dates and hours. Every page and every line about them
/// uses these, so that the map and the library page never disagree.

/// "08:30", also for minutes that run past midnight.
String clock(int minutes) =>
    '${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// "Monday 4 January".
String dayName(DateTime day, DateTime now) =>
    '${campusDays[day.weekday - 1]} ${dateName(day, now)}';

/// "4 January", with its year when that could be mistaken.
String dateName(DateTime day, DateTime now) {
  final name = '${day.day} ${campusMonths[day.month - 1]}';
  final near = day.difference(now).inDays.abs() < 180;
  return day.year == now.year || near ? name : '$name ${day.year}';
}

/// Whole days from the campus date of [now] to that of [day].
int daysFrom(DateTime now, DateTime day) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

/// "today", "tomorrow", "on Monday", "on Monday 4 January".
String whenInSentence(DateTime day, DateTime now) =>
    switch (daysFrom(now, day)) {
      0 => 'today',
      1 => 'tomorrow',
      > 1 && < 7 => 'on ${campusDays[day.weekday - 1]}',
      _ => 'on ${dayName(day, now)}',
    };

/// "8 February to 19 March", "21 to 29 August", "24 September".
String rangeWords(DateTime first, DateTime last, DateTime now) {
  if (first == last) return dateName(first, now);

  final end = dateName(last, now);
  return first.month == last.month && first.year == last.year
      ? '${first.day} to $end'
      : '${first.day} ${campusMonths[first.month - 1]} to $end';
}

/// "Monday to Thursday", "Saturday and Sunday", "Friday", for days from 1
/// (Monday) to 7 in their order.
String weekdayWords(List<int> days) {
  if (days.length == 7) return 'Every day';
  final names = [for (final day in days) campusDays[day - 1]];
  if (names.length < 3) return names.join(' and ');
  return days.last - days.first == days.length - 1
      ? '${names.first} to ${names.last}'
      : '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

/// "08:30 to 17:00", "All day and night", "Closed".
String hoursWords(DayHours? hours) => switch (hours) {
  null => 'No hours yet',
  DayHours(:final wording?) => wording,
  DayHours(isAllDay: true) => 'All day and night',
  DayHours(isClosed: true) => 'Closed',
  _ => hours.spans.map(spanWords).join(', '),
};

String spanWords(HourSpan span) =>
    '${clock(span.from)} to ${span.to == 1440 ? 'midnight' : clock(span.to)}';

/// "Open until 17:00", "Closed. Opens tomorrow at 08:30". Only for hours that
/// are current: an old copy says nothing about now.
String statusWords(LibraryStatus status, DateTime now) => switch (status) {
  LibraryOpen() => _openWords(status, now),
  LibraryClosed(:final opens?) => 'Closed. Opens ${openingWords(opens, now)}',
  LibraryClosed() => 'Closed. UCT hasn’t said when it opens',
  LibraryUnknown(:final wording?) => wording,
  LibraryUnknown() => 'No hours from UCT for today',
};

/// "until 22:00", "until midnight", "all night, until 08:00", "day and night".
String untilWords(LibraryOpen status, DateTime now) {
  final LibraryOpen(:until, :closes) = status;
  if (_overADay(until, now)) return 'day and night';

  final midnight = until.hour == 0 && until.minute == 0;
  if (_allNight(until, now)) {
    // Just after midnight, the next one is a whole day away.
    return midnight ? 'all night' : 'all night, until ${clockTime(until)}';
  }
  return 'until ${closes ? '' : 'at least '}'
      '${midnight ? 'midnight' : clockTime(until)}';
}

/// [untilWords] inside a sentence that needs no exact hour: "until midnight",
/// "all night", "day and night".
String untilInSentence(LibraryOpen status, DateTime now) {
  final daytime = now.hour >= 6 && now.hour < 18;
  if (_overADay(status.until, now) && daytime) return 'day and night';
  return _allNight(status.until, now) ? 'all night' : untilWords(status, now);
}

bool _overADay(DateTime until, DateTime now) =>
    until.difference(now) > const Duration(hours: 24);

/// Whether the whole night that [now] is in, or that comes next, is over at
/// [until]. The last three hours of a night are no longer a whole one.
bool _allNight(DateTime until, DateTime now) {
  var dawn = DateTime.utc(now.year, now.month, now.day, 6);
  if (dawn.difference(now) < const Duration(hours: 3)) {
    dawn = dawn.add(const Duration(days: 1));
  }
  return !until.isBefore(dawn);
}

/// "Open until 22:00", "Open day and night". Shorter than [statusWords], for
/// where the days that follow are in sight.
String openUntil(LibraryOpen status, DateTime now) =>
    'Open ${untilWords(status, now)}';

String _openWords(LibraryOpen status, DateTime now) {
  final LibraryOpen(:until, :closes) = status;
  if (!_overADay(until, now)) return openUntil(status, now);

  final midnight = until.hour == 0 && until.minute == 0;
  final least = closes ? '' : 'at least ';
  // Midnight belongs to the night before it.
  final day = midnight ? until.subtract(const Duration(days: 1)) : until;
  final when = daysFrom(now, day) < 7
      ? campusDays[day.weekday - 1]
      : dayName(day, now);
  return 'Open day and night until $least$when at '
      '${midnight ? 'midnight' : clockTime(until)}';
}

/// "at 08:30", "tomorrow at 08:30", "on Monday 4 January at 08:30".
String openingWords(DateTime opens, DateTime now) {
  final when = whenInSentence(opens, now);
  if (opens.hour == 0 && opens.minute == 0) return when;
  return when == 'today'
      ? 'at ${clockTime(opens)}'
      : '$when at ${clockTime(opens)}';
}

/// "Friday 25 to Thursday 31 December", "Until Thursday 31 December", "Sunday
/// 27 December", "Today".
String closureDays(LibraryClosure closure, DateTime now) {
  final LibraryClosure(:first, :last) = closure;
  final end = dayName(last, now);
  if (daysFrom(now, last) == 0) return 'Today';
  if (daysFrom(now, first) <= 0) return 'Until $end';
  if (first == last) return end;
  return first.month == last.month
      ? '${campusDays[first.weekday - 1]} ${first.day} to $end'
      : '${dayName(first, now)} to $end';
}

/// "Closed from Friday 25 to Thursday 31 December".
String closedWords(LibraryClosure closure, DateTime now) {
  final days = closureDays(closure, now);
  return switch (days) {
    'Today' => 'Closed today',
    _ when days.startsWith('Until') => 'Closed until${days.substring(5)}',
    _ when closure.first == closure.last => 'Closed on $days',
    _ => 'Closed from $days',
  };
}

/// "Opens again on Monday 4 January at 08:30." Several [libraries] "open
/// again".
String reopeningWords(
  LibraryClosure closure,
  DateTime now, {
  bool libraries = false,
}) => switch (closure.opens) {
  null => 'UCT hasn’t said when ${libraries ? 'they open' : 'it opens'} again.',
  final opens =>
    '${libraries ? 'Open' : 'Opens'} again ${openingWords(opens, now)}.',
};

/// Both in one line.
String closureWords(LibraryClosure closure, DateTime now) =>
    '${closedWords(closure, now)}. ${reopeningWords(closure, now)}';

/// Without what every one of them is called, and by its subject when it is
/// named after somebody too: "Health Sciences".
String shortLibraryName(String name) {
  final short = name
      .replaceFirst(RegExp(r'^UCT\s+', caseSensitive: false), '')
      .replaceFirst(RegExp(r'\s+Librar(y|ies)$', caseSensitive: false), '')
      .trim();
  if (short.isEmpty) return name;
  return _subject.firstMatch(short)?[0] ?? short;
}

/// [shortLibraryName] for a row of its own, where one word alone reads
/// unfinished: "Law Library", but "Health Sciences".
String libraryRowName(String name) {
  final short = shortLibraryName(name);
  return short.contains(' ') || !name.trim().endsWith('Library')
      ? short
      : '$short Library';
}

/// Words, not facts about UCT: a subject that is not here keeps its full name.
final _subject = RegExp(
  r'\b(?:(?:Health|Marine|Human|Life|Social) Sciences|Child Health|'
  r'Fine Art|Law|Music|Medicine|Education|Engineering|Commerce|Drama)$',
);

/// The hours of a library for a place on the map. `open` is null when nobody
/// has said.
typedef PlaceHours = ({String text, bool? open});

/// Null unless exactly one library certainly is the place called [placeName].
PlaceHours? hoursFor(LibraryHours hours, String placeName, DateTime now) {
  final library = hours.named(placeName);
  if (library == null) return null;

  final status = library.at(now);
  return (
    text: status is LibraryOpen
        ? openUntil(status, now)
        : statusWords(status, now),
    open: switch (status) {
      LibraryOpen() => true,
      LibraryClosed() => false,
      LibraryUnknown() => null,
    },
  );
}

/// "Exams start tomorrow", "Heritage Day on Friday": how [date] begins.
String academicWords(AcademicDate date, DateTime now) {
  final when = whenInSentence(date.first, now);
  return switch (date.kind) {
    AcademicKind.registration => 'Registration starts $when',
    AcademicKind.exams => 'Exams start $when',
    AcademicKind.supplementary => 'Supplementary exams start $when',
    AcademicKind.consolidation => 'Study days start $when',
    AcademicKind.graduation => 'Graduation starts $when',
    AcademicKind.results => 'Results due $when',
    AcademicKind.lecturesEnd => 'Lectures end $when',
    AcademicKind.holiday => '${date.name} $when',
    AcademicKind.quarter ||
    AcademicKind.vacation ||
    AcademicKind.shortTerm => '${date.name} starts $when',
  };
}
