import '../freshness.dart';
import '../portal/student_models.dart' show clockTime, uctTime;
import 'shuttle_editions.dart';
import 'shuttle_timetable.dart';

export 'shuttle_timetable.dart' show ShuttleServicePeriod, shuttleDay;

String shuttleStopName(String value) {
  final parts = value.split(' · ');
  final name = switch (parts.first.trim().toUpperCase()) {
    'UC NORTH' => 'Upper Campus North',
    'UC SOUTH' => 'Upper Campus South',
    'FHS' => 'Health Sciences',
    // As in the list of residences in UCT's housing handbook for 2026.
    'GSR' || 'GROOTE SCHUUR RES' => 'Groote Schuur Residence',
    final name =>
      name
          .toLowerCase()
          .split(' ')
          .map(
            (word) => word.isEmpty
                ? word
                : '${word[0].toUpperCase()}${word.substring(1)}',
          )
          .join(' '),
  };
  return [name, ...parts.skip(1)].join(' · ');
}

DateTime shuttleMinute(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day, value.hour, value.minute);

/// Recurring South African holidays, including Sunday observance. One-off
/// declarations can still be selected with the holiday control on the board.
/// https://www.gov.za/about-sa/public-holidays
bool isShuttleHoliday(DateTime day) {
  final year = day.year;
  // Gregorian Easter (Meeus/Jones/Butcher) determines Good Friday/Family Day.
  final a = year % 19, b = year ~/ 100, c = year % 100;
  final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final easter = DateTime.utc(
    year,
    (h + l - 7 * m + 114) ~/ 31,
    (h + l - 7 * m + 114) % 31 + 1,
  );
  final dates = [
    for (final (month, date) in [
      (1, 1),
      (3, 21),
      (4, 27),
      (5, 1),
      (6, 16),
      (8, 9),
      (9, 24),
      (12, 16),
      (12, 25),
      (12, 26),
    ])
      DateTime.utc(year, month, date),
    easter.subtract(const Duration(days: 2)),
    easter.add(const Duration(days: 1)),
  ];
  return dates.any(
    (date) =>
        shuttleDay(day) == date ||
        (date.weekday == DateTime.sunday &&
            shuttleDay(day) == date.add(const Duration(days: 1))),
  );
}

bool timetableRunsOn(String label, DateTime day, {bool? holiday}) {
  final text = label.toLowerCase().replaceAll('–', '-').replaceAll('—', '-');
  if (holiday ?? isShuttleHoliday(day)) {
    return RegExp(r'hol|daily|every day').hasMatch(text);
  }
  if (RegExp(r'daily|every day').hasMatch(text)) return true;

  const days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  final range = RegExp(
    r'(mon|tue|wed|thu|fri|sat|sun)[a-z]*\s*-\s*(mon|tue|wed|thu|fri|sat|sun)',
  ).firstMatch(text);
  if (range != null) {
    final first = days.indexOf(range[1]!);
    final last = days.indexOf(range[2]!);
    final index = day.weekday - 1;
    if (first <= last
        ? index >= first && index <= last
        : index >= first || index <= last) {
      return true;
    }
  }
  return text.contains(days[day.weekday - 1]) ||
      (day.weekday < 6 && text.contains('weekday')) ||
      (day.weekday >= 6 && text.contains('weekend'));
}

class ShuttleDeparture {
  const ShuttleDeparture({
    required this.at,
    required this.table,
    required this.section,
    required this.column,
  });

  final DateTime at;
  final Timetable table;
  final TimetableSection section;
  final int column;

  String get stop => section.stopLabel(column);

  String get time => clockTime(at);

  String get pattern => section.stopColumns
      .map((c) => shuttleStopName(section.stopLabel(c)))
      .join(' → ');
}

/// Every stop that any of the route's timetables lists.
List<String> shuttleBoardingStops(ShuttleRoute route) => {
  for (final edition in [route, ...route.editions])
    for (final table in edition.tabs)
      for (final section in table.sections)
        for (final column in section.stopColumns) section.stopLabel(column),
}.toList();

List<ShuttleDeparture> shuttleDepartures({
  required ShuttleRoute route,
  required String stop,
  required DateTime day,
  bool? holiday,
  String? tableGid,
}) {
  final departures = <ShuttleDeparture>[];
  for (final table in route.on(day).tabs) {
    if (tableGid != null
        ? table.gid != tableGid
        : !timetableRunsOn(table.label, day, holiday: holiday)) {
      continue;
    }
    for (final section in table.sections) {
      for (final column in section.stopColumns) {
        if (section.stopLabel(column) != stop) continue;
        // Deduplicate repeated rows within a pattern, retaining separate trips
        // for distinct directions/patterns and repeated stop columns.
        for (final time in section.departures(column).toSet()) {
          final parts = time.split(':').map(int.parse).toList();
          departures.add(
            ShuttleDeparture(
              at: shuttleDay(day)
                  .add(Duration(hours: parts[0], minutes: parts[1])),
              table: table,
              section: section,
              column: column,
            ),
          );
        }
      }
    }
  }
  return departures..sort((a, b) => a.at.compareTo(b.at));
}

String shuttleFreshness(DateTime? checkedAt, DateTime now) {
  if (checkedAt == null) return 'Not checked with UCT yet';
  // checkedAt is an instant; now is a SAST wall-clock value.
  final at = uctTime(checkedAt);
  return isOld(at, now, GoodFor.today)
      ? 'Last updated ${readWhen(at, now)}'
      : updatedWords(at, now);
}
