import '../../core/campus_clock.dart' show campusDays, campusMonths;

/// When something happens, as far as a sentence says it without doubt.
typedef StatusTime = ({DateTime from, DateTime? until, bool wholeDays});

final _date = RegExp(
  '(?:\\b(${campusDays.join('|')}),?\\s+(?:the\\s+)?)?'
  '\\b(\\d{1,2})(?:st|nd|rd|th)?(?:\\s+of)?\\s+(${campusMonths.join('|')})'
  r'\b(?:,?\s+(20\d\d))?',
  caseSensitive: false,
);
final _time = RegExp(
  r'(?<![\d/])(\d{1,2})(?:\s?[:.h]\s?(\d{2}))?\s?([ap])\.?\s?m\b\.?|'
  r'(?<![\d/])(\d{1,2})[:h](\d{2})\b(?![:/])',
  caseSensitive: false,
);

/// Between the two ends of a period.
final _to = RegExp(
  r'^[\s,()]*(?:to|until|till|and|[-–—])[\s,]*(?:the\s+)?(?:on\s+)?'
  '(?:(?:${campusDays.join('|')}),?\\s*)?\$',
  caseSensitive: false,
);

/// The one period that [text] names, or null when it names none, several or
/// one that can be read in two ways. A date without a year is near [posted], and
/// is no date at all when nobody knows when that was.
///
/// "SAP unavailable from 8 January 12:00 to 13 January 08:00", "Sunday, 13th
/// December 2026 ... from 09:00 to 17:00", "overnight (10 p.m. - 1 a.m.)" has
/// no date and gives nothing.
StatusTime? periodIn(String text, DateTime? posted) {
  final dates = <(Match, DateTime)>[];
  for (final match in _date.allMatches(text)) {
    final day = _day(match, posted);
    if (day == null) return null;
    dates.add((match, day));
  }
  if (dates.isEmpty) return null;

  final times = <(Match, Duration)>[];
  for (final match in _time.allMatches(text)) {
    final time = _clock(match);
    if (time == null) return null;
    times.add((match, time));
  }
  bool joined(Match a, Match b) =>
      a.end <= b.start && _to.hasMatch(text.substring(a.end, b.start));

  final days = {for (final (_, day) in dates) day};
  switch ((days.length, times.length)) {
    case (1, 2) when joined(times[0].$1, times[1].$1):
      final from = days.single.add(times[0].$2);
      var until = days.single.add(times[1].$2);
      // "From 18:00 to 0:00".
      if (!until.isAfter(from)) until = until.add(const Duration(days: 1));
      return (from: from, until: until, wholeDays: false);

    case (2, 2) when dates.length == 2:
      // Each day with its own time, in the same order.
      final from = dates[0].$2.add(times[0].$2);
      final until = dates[1].$2.add(times[1].$2);
      final apart =
          (dates[0].$1.start < dates[1].$1.start) ==
              (times[0].$1.start < times[1].$1.start) &&
          times[0].$1.start < dates[1].$1.start + 1 &&
          times[1].$1.start > dates[0].$1.start;
      if (!apart || !until.isAfter(from)) return null;
      return (from: from, until: until, wholeDays: false);

    case (2, 0) when dates.length == 2 && joined(dates[0].$1, dates[1].$1):
      if (!dates[1].$2.isAfter(dates[0].$2)) return null;
      return (from: dates[0].$2, until: dates[1].$2, wholeDays: true);

    case (1, 0) when dates.length == 1:
      // "From 1 July" goes on. "On Saturday 23 March" is that day.
      final before = text.substring(0, dates.single.$1.start);
      final open = RegExp(
        'from\\s+(?:(?:${campusDays.join('|')}),?\\s+)?\$',
        caseSensitive: false,
      ).hasMatch(before);
      return (
        from: days.single,
        until: open ? null : days.single,
        wholeDays: true,
      );

    default:
      return null;
  }
}

DateTime? _day(Match match, DateTime? posted) {
  final weekday = match[1]?.toLowerCase();
  final day = int.parse(match[2]!);
  final name = match[3]!.toLowerCase();
  final month =
      campusMonths.indexWhere((month) => month.toLowerCase() == name) + 1;
  // The day of the week says whether it is the right year.
  DateTime? on(int year) {
    final date = DateTime.utc(year, month, day);
    return date.month == month &&
            date.day == day &&
            (weekday == null ||
                campusDays[date.weekday - 1].toLowerCase() == weekday)
        ? date
        : null;
  }

  if (match[4] case final year?) return on(int.parse(year));
  if (posted == null) return null;
  // UCT writes about what is coming, and now and then about last week.
  final near = [
    for (final year in [posted.year - 1, posted.year, posted.year + 1])
      if (on(year) case final date?)
        if (date.isAfter(posted.subtract(const Duration(days: 45))) &&
            date.isBefore(posted.add(const Duration(days: 300))))
          date,
  ];
  return near.length == 1 ? near.single : null;
}

Duration? _clock(Match match) {
  final half = match[3]?.toLowerCase();
  var hour = int.parse(match[1] ?? match[4]!);
  final minute = int.parse(match[2] ?? match[5] ?? '0');
  if (hour > 24 || minute > 59 || half != null && hour > 12) {
    return null;
  }
  if (half == 'p' && hour < 12) hour += 12;
  if (half == 'a' && hour == 12) hour = 0;
  return Duration(hours: hour, minutes: minute);
}
