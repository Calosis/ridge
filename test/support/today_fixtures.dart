import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/shuttles/jammie_notes.dart' show jammieAdvice;

import 'campus_info_fixtures.dart';

/// Made-up pages for the days that Today is tested on. Dates and hours are like
/// UCT's own at the end of 2026, only to have realistic text.

/// The libraries of a week, from its Monday.
String _libraries(DateTime monday, {required bool vacation}) => libraryFeed([
  for (final (id, name, week, saturday) in [
    (1, 'Main Library', '8am-12am', '9am-5pm'),
    (2, 'Law Library', '8am-10pm', '9am-5pm'),
    (3, 'Health Sciences Library', '8:30am-10pm', '9am-1pm'),
    (4, 'Built Environment Library', '8:30am-5pm', 'closed'),
    (5, 'Music Library', '8:30am-4:30pm', 'closed'),
  ])
    feedPlace(
      id,
      name,
      usual: [
        for (var day = 0; day < 5; day++)
          !vacation
              ? week
              : id == 1
              ? '8:30am-5pm'
              : id == 5
              ? '9am-1pm'
              : '8:30am-4pm',
        vacation ? 'closed' : saturday,
        'closed',
      ],
      special: {
        for (final day in ['25', '26', '28']) '2026-12-$day': 'closed',
        '2026-12-24': id == 5 ? 'closed' : '8:30am-12pm',
      },
      monday: monday,
    ),
]);

String _year() => academicPage([
  monthTable(
    2026,
    9,
    programme: {
      ...dayRun(2026, 9, 14, 30, 'Teaching day', number: 31),
      24: 'Public holiday',
    },
    others: {24: 'Heritage Day'},
  ),
  monthTable(
    2026,
    10,
    programme: {
      ...dayRun(2026, 10, 1, 23, 'Teaching day', number: 43),
      ...dayRun(2026, 10, 26, 30, 'Consolidation day'),
    },
  ),
  monthTable(2026, 11, programme: {...dayRun(2026, 11, 2, 20, 'Exams day')}),
  monthTable(
    2026,
    12,
    programme: {
      for (final day in [16, 25, 26]) day: 'Public holiday',
    },
    others: {
      16: 'Day of Reconciliation',
      25: 'Christmas Day',
      26: 'Day of Goodwill',
    },
  ),
  monthTable(2027, 1, programme: {12: 'DE/SUPP results on system'}),
]);

const _events = <FakeEvent>[
  (
    title: 'Spring concert on the Jameson steps',
    address: 'https://uct.ac.za/events/spring-concert',
    from: '22 October 2026',
    to: '22 October 2026',
    summary: '',
  ),
  (
    title: 'Student film week',
    address: 'https://uct.ac.za/events/student-film-week',
    from: '9 November 2026',
    to: '13 November 2026',
    summary: '',
  ),
  // UCT gives a series as its next date and its very last one.
  (
    title: 'Ethics at lunchtime',
    address: 'https://health.uct.ac.za/events/ethics-at-lunchtime',
    from: '5 January 2027',
    to: '7 December 2027',
    summary: 'Bring a hard case, or listen to one.',
  ),
  (
    title: 'Summer school open evening',
    address: 'https://ebe.uct.ac.za/events/open-evening',
    from: '11 January 2027',
    to: '11 January 2027',
    summary: '',
  ),
];

/// UCT's shuttle page at the end of the year. The times themselves are in files
/// that Ridge cannot read.
const _newJammieTimes = '''
<html><body><p><strong>Please note:</strong></p><ul>
<li>Shuttle passengers need a student card.</li></ul>
<h4>Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</h4>
<p><a href="/sites/default/files/route-1.pdf">Route 1 timetable</a></p>
<h4>Route 9A: Obs Square (21 Dec 2026 – 10 Jan 2027)</h4>
<p><a href="/sites/default/files/route-9a.pdf">Route 9A timetable</a></p>
</body></html>''';

/// What UCT's pages say on the day of [now]. The copies on the phone are from
/// [read] when that is given.
LiveData todayLive(DateTime now, {DateTime? read}) {
  final monday = DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
  http.Response page(String body) =>
      http.Response.bytes(utf8.encode(body), 200);
  return campusInfoLive(
    now: () => (read ?? now).subtract(const Duration(hours: 2)),
    instead: {
      // Before the list, whose address is the beginning of theirs.
      'events/spring-concert': () => page(
        eventPage(
          title: 'Spring concert on the Jameson steps',
          duration: '22 October 2026',
          venue: 'Jameson Plaza, Upper Campus',
          sessions: const [('Thu, 22 Oct 26', '17:30 - 19:00')],
        ),
      ),
      'events/ethics-at-lunchtime': () => page(
        eventPage(
          title: 'Ethics at lunchtime',
          duration: '9 April 2024 - 7 December 2027',
          venue: 'Seminar Room 1, Invented Institute',
          sessions: const [],
          body:
              '<p>Join us on the first Tuesday of every month for a hard case '
              'from the wards.</p>',
        ),
      ),
      if (now.month == 12) '${jammieAdvice.uri}': () => page(_newJammieTimes),
      'events/open-evening': () => page(
        eventPage(
          title: 'Summer school open evening',
          duration: '11 January 2027',
          venue: 'Kramer Building, Middle Campus',
          sessions: const [('Mon, 11 Jan 27', '18:00 - 20:00')],
        ),
      ),
      '${academicDaysSource.uri}': () => page(_year()),
      '${eventsSource.uri}': () => page(eventsPage(_events)),
      '${libraryHoursSource.uri}': () =>
          page(_libraries(monday, vacation: now.month > 11)),
    },
  );
}

/// Nothing answers, and nothing is saved.
LiveData silentLive() => LiveData(
  client: MockClient((_) async => http.Response('', 503)),
  storage: LiveStorage.memory(),
);

/// Two days of weather over Upper Campus, as Open-Meteo sends them. [rain] is
/// the chance of it by hour of the day, in percent.
Map<String, Object?> weatherReply(
  DateTime now, {
  double low = 14,
  double high = 26,
  int code = 1,
  int wind = 18,
  int gusts = 26,
  String sunset = '19:15',
  Map<int, int> rain = const {},
}) {
  String local(DateTime time) => time.toIso8601String().substring(0, 16);
  final day = DateTime.utc(now.year, now.month, now.day);
  final hours = [for (var i = 0; i < 48; i++) day.add(Duration(hours: i))];
  double warmth(int hour) {
    // Coldest at five, warmest at two.
    final up = (hour - 5) % 24;
    final share = up <= 9 ? up / 9 : 1 - (up - 9) / 15;
    return low + (high - low) * (1 - math.cos(math.pi * share)) / 2;
  }

  return {
    'current': {
      'temperature_2m': warmth(now.hour),
      'weather_code': code,
      'time': local(now.subtract(Duration(minutes: now.minute % 15))),
    },
    'hourly': {
      'time': [for (final hour in hours) local(hour)],
      'temperature_2m': [for (final hour in hours) warmth(hour.hour)],
      'precipitation_probability': [
        for (final hour in hours) rain[hour.hour] ?? 3,
      ],
      'weather_code': [
        for (final hour in hours) (rain[hour.hour] ?? 0) >= 50 ? 61 : code,
      ],
      'wind_speed_10m': [
        for (final hour in hours)
          wind + (gusts - wind) * math.sin(math.pi * (hour.hour % 24) / 24),
      ],
    },
    'daily': {
      'sunset': [
        for (var i = 0; i < 2; i++)
          '${local(day.add(Duration(days: i))).substring(0, 11)}$sunset',
      ],
    },
  };
}
