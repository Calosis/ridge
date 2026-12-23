import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' show Element;

import '../live/live_html.dart' show uctPage;
import '../live/live_source.dart';
import 'published_text.dart';

/// What a stretch of the academic year is for a student.
enum AcademicKind {
  quarter,
  vacation,

  /// Summer and Winter Term, which run inside the long vacations.
  shortTerm,
  registration,

  /// The last day of lectures before exams, when a quarter runs on after it.
  lecturesEnd,

  /// Study days between lectures and exams.
  consolidation,
  exams,
  supplementary,
  results,
  graduation,
  holiday,
}

/// One entry of UCT's academic year, from [first] up to and including [last].
/// Both are campus dates.
@immutable
class AcademicDate {
  const AcademicDate({
    required this.kind,
    required this.name,
    required this.first,
    required this.last,
    this.published = '',
  });

  final AcademicKind kind;

  /// "1st quarter" or "Heritage Day" as UCT names it, or Ridge's words for a
  /// run of days such as "Exams day 1" to "Exams day 14".
  final String name;
  final DateTime first;
  final DateTime last;

  /// UCT's own words, when [name] is not.
  final String published;

  int get days => last.difference(first).inDays + 1;
  bool get isOneDay => first == last;

  bool includes(DateTime day) {
    final date = DateTime.utc(day.year, day.month, day.day);
    return !date.isBefore(first) && !date.isAfter(last);
  }

  @override
  bool operator ==(Object other) =>
      other is AcademicDate &&
      other.kind == kind &&
      other.name == name &&
      other.first == first &&
      other.last == last &&
      other.published == published;

  @override
  int get hashCode => Object.hash(kind, name, first, last, published);

  @override
  String toString() => '$name $first - $last';
}

/// What UCT's day-by-day calendar says, and for which months it was read.
@immutable
class AcademicDays {
  const AcademicDays({required this.dates, required this.months});

  final List<AcademicDate> dates;

  /// The first day of each month.
  final Set<DateTime> months;
}

/// The dates from UCT's terms page and from its day-by-day calendar together.
@immutable
class AcademicYear {
  AcademicYear({List<AcademicDate> terms = const [], AcademicDays? days})
    : dates = _together(terms, days?.dates ?? const []),
      _months = days?.months ?? const {};

  /// In order of their first day, longer stretches first.
  final List<AcademicDate> dates;
  final Set<DateTime> _months;

  /// Whether UCT's day-by-day calendar was read for [day]. Without that, an
  /// empty [on] does not mean that the day is an ordinary one.
  bool covers(DateTime day) =>
      _months.contains(DateTime.utc(day.year, day.month));

  /// Whether any month of that calendar was read.
  bool get hasDays => _months.isNotEmpty;

  Iterable<AcademicDate> on(DateTime day) =>
      dates.where((date) => date.includes(day));

  /// The public holiday on [day], if it is one.
  AcademicDate? holidayOn(DateTime day) =>
      on(day).where((date) => date.kind == AcademicKind.holiday).firstOrNull;

  /// What this part of the year is: exams rather than the quarter around them.
  AcademicDate? seasonOn(DateTime day) {
    for (final kind in const [
      AcademicKind.exams,
      AcademicKind.supplementary,
      AcademicKind.consolidation,
      AcademicKind.registration,
      AcademicKind.vacation,
      AcademicKind.quarter,
    ]) {
      final found = on(day).where((date) => date.kind == kind).firstOrNull;
      if (found != null) return found;
    }
    return null;
  }

  /// What begins after [day], soonest first.
  Iterable<AcademicDate> after(DateTime day) {
    final date = DateTime.utc(day.year, day.month, day.day);
    return dates.where((entry) => entry.first.isAfter(date));
  }

  static List<AcademicDate> _together(
    List<AcademicDate> terms,
    List<AcademicDate> days,
  ) {
    final quarters = terms.where((term) => term.kind == AcademicKind.quarter);
    return [
      ...terms,
      ..._betweenQuarters(terms),
      for (final day in days)
        if (switch (day.kind) {
          // The terms page knows the vacations from start to end.
          AcademicKind.vacation => terms.isEmpty,
          // Lectures often end with the quarter, and then the quarter says it.
          AcademicKind.lecturesEnd => !quarters.any(
            (quarter) => quarter.last == day.last,
          ),
          _ => true,
        })
          day,
    ]..sort((a, b) {
      final first = a.first.compareTo(b.first);
      return first != 0 ? first : b.last.compareTo(a.last);
    });
  }

  /// The vacation over the new year. The terms page has no row for it: it is
  /// what lies between the 4th quarter and the 1st one after it.
  static Iterable<AcademicDate> _betweenQuarters(
    List<AcademicDate> terms,
  ) sync* {
    final spans = [
      for (final term in terms)
        if (term.kind == AcademicKind.quarter ||
            term.kind == AcademicKind.vacation)
          term,
    ]..sort((a, b) => a.first.compareTo(b.first));
    for (var i = 1; i < spans.length; i++) {
      final first = spans[i - 1].last.add(const Duration(days: 1));
      final last = spans[i].first.subtract(const Duration(days: 1));
      if (first.isBefore(last) && last.year == first.year + 1) {
        yield AcademicDate(
          kind: AcademicKind.vacation,
          name: 'Vacation',
          first: first,
          last: last,
        );
      }
    }
  }
}

/// Reads the table of quarters and vacations, one column for each year.
List<AcademicDate> parseTerms(LiveReply reply) {
  final dates = <AcademicDate>[];
  for (final table in uctPage(reply.html()).querySelectorAll('table')) {
    var years = const <int?>[];
    for (final row in tableGrid(table)) {
      final cells = [for (final cell in row) oneLine(cell.text)];
      final heading = [
        for (final cell in cells)
          RegExp(r'^20\d\d$').hasMatch(cell) ? int.parse(cell) : null,
      ];
      if (heading.any((year) => year != null)) {
        years = heading;
        continue;
      }
      if (cells.isEmpty || cells.first.isEmpty) continue;

      final name = cells.first.replaceFirst(RegExp(r' 20\d\d$'), '');
      final kind = _termKind(name);
      if (kind == null) continue;
      for (var column = 1; column < cells.length; column++) {
        final year = column < years.length ? years[column] : null;
        final range = dateRange(cells[column], year: year);
        // A year in the cell that contradicts its column is a slip of the pen,
        // and nobody can tell which of the two is right.
        if (range == null || year != null && range.last.year != year) continue;
        dates.add(
          AcademicDate(
            kind: kind,
            name: name,
            first: range.first,
            last: range.last,
          ),
        );
      }
    }
  }
  if (dates.where((date) => date.kind == AcademicKind.quarter).length < 4) {
    throw const FormatException('Fewer than four quarters');
  }
  return dates;
}

AcademicKind? _termKind(String name) {
  final text = name.toLowerCase();
  if (text.contains('vacation')) return AcademicKind.vacation;
  if (text.contains('quarter')) return AcademicKind.quarter;
  if (RegExp(r'(summer|winter) term').hasMatch(text)) {
    return AcademicKind.shortTerm;
  }
  return null;
}

final _monthTitle = RegExp(r'^([A-Za-z]{3,9}) (20\d\d)$');

/// Reads the day-by-day calendar: a table for each month with a row for each
/// day, its weekday and what is on.
///
/// The printed weekday checks the date. A day whose weekday is wrong is left
/// out, and so is a month in which that happens often.
AcademicDays parseAcademicDays(LiveReply reply) {
  final days = <_Day>[];
  for (final table in uctPage(reply.html()).querySelectorAll('table')) {
    final month = _month(tableGrid(table));
    if (month != null) days.addAll(month);
  }
  if (days.isEmpty) throw const FormatException('No month could be read');

  days.sort((a, b) => a.date.compareTo(b.date));
  return AcademicDays(
    dates: _runs(days),
    months: {
      for (final day in days) DateTime.utc(day.date.year, day.date.month),
    },
  );
}

class _Day {
  _Day(this.date);

  final DateTime date;

  /// The programme for students, and for a public holiday what stands next to
  /// it.
  final programme = <String>[];
  final others = <String>[];
}

/// Null when [grid] is not a month, or cannot be trusted.
List<_Day>? _month(List<List<Element>> grid) {
  if (grid.isEmpty || grid.first.isEmpty) return null;

  final title = _monthTitle.firstMatch(oneLine(grid.first.first.text));
  final month = title == null ? null : monthNumber(title[1]!);
  if (month == null) return null;

  final year = int.parse(title![2]!);
  final programme = grid.first.indexWhere(
    (cell) => cell.text.toLowerCase().contains('programme'),
  );
  if (programme < 1) return null;

  final days = <int, _Day>{};
  var wrong = 0;
  _Day? day;
  for (final row in grid.skip(1)) {
    if (row.length <= programme) continue;

    final number = oneLine(row[0].text);
    // An empty first cell carries on with the day above it.
    if (number.isNotEmpty) {
      final date = dayOf(year, month, int.tryParse(number) ?? 0);
      final weekday = weekdayNumber(row[1].text);
      if (date == null || weekday != date.weekday) {
        wrong++;
        day = null;
        continue;
      }
      day = days.putIfAbsent(date.day, () => _Day(date));
    }
    if (day == null) continue;

    void add(List<String> to, Element cell) {
      final lines = <String>[];
      for (final line in textLines(cell)) {
        // "Summer Term results on" and "system" are one entry.
        if (lines.isNotEmpty && RegExp('^[a-z]').hasMatch(line)) {
          lines.last += ' $line';
        } else {
          lines.add(line);
        }
      }
      to.addAll(lines.where((line) => !to.contains(line)));
    }

    add(day.programme, row[programme]);
    for (final cell in row.skip(programme + 1)) {
      if (cell != row[programme]) add(day.others, cell);
    }
  }
  return days.length < 25 || wrong > 3 ? null : days.values.toList();
}

final _teachingDay = RegExp(r'^teaching day (\d+)', caseSensitive: false);

List<AcademicDate> _runs(List<_Day> days) {
  final dates = <AcademicDate>[];
  final open = <AcademicKind, AcademicDate>{};

  // Weekends and holidays do not end a run of days, and longer gaps do.
  void extend(AcademicKind kind, String name, String words, DateTime date) {
    final run = open[kind];
    final goesOn = run != null && date.difference(run.last).inDays <= 5;
    if (run != null && !goesOn) dates.add(run);
    open[kind] = AcademicDate(
      kind: kind,
      name: name,
      first: goesOn ? run.first : date,
      last: date,
      published: goesOn ? run.published : words,
    );
  }

  DateTime? taught;
  for (final day in days) {
    for (final line in day.programme) {
      final text = line.toLowerCase();
      if (_teachingDay.hasMatch(text)) {
        taught = day.date;
      } else if (text.startsWith('public holiday')) {
        dates.add(_holiday(day));
      } else if (text.contains('result')) {
        dates.add(
          AcademicDate(
            kind: AcademicKind.results,
            name: 'Results',
            first: day.date,
            last: day.date,
            published: line,
          ),
        );
      } else if (text.contains('consolidation')) {
        // Lectures are over once the study days begin.
        if (taught != null) {
          dates.add(
            AcademicDate(
              kind: AcademicKind.lecturesEnd,
              name: 'Last day of lectures',
              first: taught,
              last: taught,
            ),
          );
          taught = null;
        }
        final words = _withoutNumber(line);
        extend(AcademicKind.consolidation, 'Study days', words, day.date);
      } else if (RegExp(r'\bsupps?\b|\bde\b').hasMatch(text)) {
        extend(
          AcademicKind.supplementary,
          'Supplementary and deferred exams',
          _withoutNumber(line),
          day.date,
        );
      } else if (RegExp(r'^exams? day').hasMatch(text)) {
        extend(AcademicKind.exams, 'Exams', _withoutNumber(line), day.date);
      } else if (text.contains('registration')) {
        extend(AcademicKind.registration, line, '', day.date);
      } else if (text == 'vacation' || text.endsWith(' break')) {
        extend(AcademicKind.vacation, line, '', day.date);
      }
    }
    if (day.others.any(
      (line) => line.split(RegExp('[;|]')).any((part) {
        return part.trim().toLowerCase() == 'graduation';
      }),
    )) {
      extend(AcademicKind.graduation, 'Graduation', '', day.date);
    }
  }
  return dates..addAll(open.values);
}

AcademicDate _holiday(_Day day) {
  // Its name is in one of the columns beside it, among the day's meetings.
  final name = day.others.where((line) {
    return line.length < 40 &&
        RegExp(
          r"\b(day|friday|fri|holiday|observed)\b",
          caseSensitive: false,
        ).hasMatch(line);
  }).firstOrNull;
  return AcademicDate(
    kind: AcademicKind.holiday,
    name:
        name?.replaceFirst(RegExp(r'\bFri$'), 'Friday').replaceAll("'", '’') ??
        'Public holiday',
    first: day.date,
    last: day.date,
  );
}

String _withoutNumber(String line) =>
    line.replaceFirst(RegExp(r' day( \d+)?$', caseSensitive: false), '');
