import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/campus_info/uct_files.dart';
import 'package:ridge/data/live/live.dart';

/// Made-up pages and feeds with the structure of the ones Ridge reads for
/// campus information. Libraries, events and people are invented. Some term
/// dates, room numbers and hours are like UCT's own at the end of 2026, only to
/// have realistic text. Nothing in Ridge may rely on them.

/// A Wednesday in term. What the clocks at UCT show.
final campusInfoNow = DateTime.utc(2027, 3, 17, 10, 20);

/// A campus clock that stands still at [value], without a timer.
class StoppedClock extends ValueNotifier<DateTime>
    with WidgetsBindingObserver
    implements CampusClock {
  StoppedClock([DateTime? now]) : super(now ?? campusInfoNow);

  @override
  void tick() {}
}

LiveReply reply(
  String text, {
  String address = 'https://uct.ac.za/page',
  DateTime? checkedAt,
}) => LiveReply.text(
  text,
  address: address,
  checkedAt:
      checkedAt ?? campusInfoNow.subtract(const Duration(hours: 2, minutes: 5)),
);

// Library hours.

/// "8am-10pm", "8am-12pm,1pm-5pm", "closed", "24", "" for a day nobody has
/// filled in, or words.
Map<String, Object?> feedDay(DateTime date, String hours) {
  final span = RegExp(r'^\S+-\S+$').hasMatch(hours)
      ? [for (final span in hours.split(',')) span.split('-')]
      : null;
  return {
    'date': date.toIso8601String().substring(0, 10),
    'times': {
      'status': switch (hours) {
        '' => 'not-set',
        'closed' => 'closed',
        '24' => '24hours',
        _ when span != null => 'open',
        _ => 'ByApp',
      },
      if (span != null)
        'hours': [
          for (final [from, to] in span) {'from': from, 'to': to},
        ],
      'currently_open': false,
    },
    'rendered': switch (hours) {
      '' => '',
      'closed' => 'Closed',
      '24' => '24 Hours',
      _ when span != null => [
        for (final [from, to] in span) '$from - $to',
      ].join(', '),
      _ => hours,
    },
  };
}

const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];

/// One library or space. [usual] is its week from Monday to Sunday, and
/// [special] what is different on some dates, such as '2027-03-25'.
Map<String, Object?> feedPlace(
  int id,
  String name, {
  int? parent,
  required List<String> usual,
  Map<String, String> special = const {},
  int weeks = 4,
  DateTime? monday,
}) {
  final start = monday ?? DateTime.utc(2027, 3, 15);
  return {
    'lid': id,
    'name': name,
    'category': parent == null ? 'library' : 'department',
    'url': parent == null ? 'https://lib.uct.ac.za/invented/$id' : '',
    'parent_lid': ?parent,
    'weeks': [
      for (var week = 0; week < weeks; week++)
        {
          for (var day = 0; day < 7; day++)
            _weekdays[day]: () {
              final date = start.add(Duration(days: week * 7 + day));
              final key = date.toIso8601String().substring(0, 10);
              return feedDay(date, special[key] ?? usual[day]);
            }(),
        },
    ],
  };
}

const _easter = {
  '2027-03-25': '8:30am-12:30pm',
  '2027-03-26': 'closed',
  '2027-03-27': 'closed',
  '2027-03-28': 'closed',
  '2027-03-29': 'closed',
};

String libraryFeed([List<Map<String, Object?>>? places]) =>
    jsonEncode({'locations': places ?? libraryPlaces()});

List<Map<String, Object?>> libraryPlaces() => [
  feedPlace(
    1,
    'Main Library',
    usual: [
      for (var i = 0; i < 4; i++) '8am-12am',
      '8am-10pm',
      '9am-5pm',
      'closed',
    ],
    special: _easter,
  ),
  feedPlace(
    11,
    'Night Study Hall',
    parent: 1,
    usual: List.filled(7, '24'),
    special: _easter,
  ),
  feedPlace(
    12,
    'Research Commons',
    parent: 1,
    usual: [
      for (var i = 0; i < 4; i++) '8am-6pm',
      '8am-4pm',
      'closed',
      'closed',
    ],
    special: _easter,
  ),
  feedPlace(
    2,
    'Law Library',
    usual: [for (var i = 0; i < 5; i++) '8am-10pm', '9am-5pm', 'closed'],
    special: _easter,
  ),
  feedPlace(
    21,
    'Law Night Room',
    parent: 2,
    usual: List.filled(7, '5pm-8am'),
    special: _easter,
  ),
  feedPlace(
    3,
    'Mthatha Building Health Sciences Library',
    usual: [
      for (var i = 0; i < 4; i++) '8:30am-10pm',
      '8:30am-5pm',
      '9am-1pm',
      'closed',
    ],
    special: _easter,
  ),
  feedPlace(
    4,
    'Built Environment Library',
    usual: [for (var i = 0; i < 5; i++) '8:30am-5pm', 'closed', 'closed'],
    special: {
      ..._easter,
      for (var day = 30; day < 32; day++) '2027-03-$day': '',
      for (var day = 1; day < 12; day++)
        '2027-04-${day.toString().padLeft(2, '0')}': '',
    },
  ),
  feedPlace(
    5,
    'Music Library',
    usual: [for (var i = 0; i < 5; i++) '8:30am-4:30pm', 'closed', 'closed'],
    special: _easter,
  ),
  feedPlace(
    6,
    'Herbarium Library',
    usual: [for (var i = 0; i < 5; i++) '10am-12pm', 'closed', 'closed'],
    special: {..._easter, '2027-03-17': 'By appointment'},
  ),
  {
    ...feedPlace(9, 'Virtual Library', usual: List.filled(7, '24')),
    'desc': '<p>Help by e-mail.</p>',
  },
];

// Other moments, for the page of the libraries.

/// The evening of the last day but one before the libraries close for the year.
final vacationEvening = DateTime.utc(2026, 12, 23, 22, 32);

/// Eight invented libraries that keep almost the same hours, then close until
/// the end of December. What follows is not filled in.
List<Map<String, Object?>> vacationPlaces() {
  final names = {
    1: 'Main Library',
    2: 'Fynbos Herbarium Library',
    3: 'Nomvula Dube Law Library',
    4: 'Built Environment Library',
    5: 'Thandi Mokoena Health Sciences Library',
    6: 'Garden Hall Library',
    7: 'Institute of Child Health Library',
    8: 'Lwazi Khumalo Music Library',
  };
  return [
    for (final MapEntry(key: id, value: name) in names.entries)
      feedPlace(
        id,
        name,
        usual: [
          for (var i = 0; i < 5; i++) id == 2 ? '10am-12pm' : '8:30am-5pm',
          'closed',
          'closed',
        ],
        special: {
          for (var day = 25; day < 32; day++) '2026-12-$day': 'closed',
          for (var day = 1; day < 18; day++)
            '2027-01-${day.toString().padLeft(2, '0')}': '',
        },
        monday: DateTime.utc(2026, 12, 21),
      ),
  ];
}

/// Late on the last evening of the year on which rooms inside the libraries stay
/// open: "24 hours" today, and only the morning tomorrow.
final roomsEvening = DateTime.utc(2026, 12, 23, 23, 8);

/// The libraries of [vacationPlaces] with rooms inside three of them.
List<Map<String, Object?>> roomsEveningPlaces() {
  final closing = {
    '2026-12-24': '8:30am-12:30pm',
    for (var day = 25; day < 32; day++) '2026-12-$day': 'closed',
    for (var day = 1; day < 18; day++)
      '2027-01-${day.toString().padLeft(2, '0')}': '',
  };
  Map<String, Object?> place(int id, String name, String day, [int? parent]) =>
      feedPlace(
        id,
        name,
        parent: parent,
        usual: List.filled(7, day),
        special: closing,
        monday: DateTime.utc(2026, 12, 21),
      );
  return [
    place(1, 'Main Library', '8:30am-5pm'),
    place(11, 'Acacia Commons', '24', 1),
    place(12, 'Government Papers', '8:30am-5pm', 1),
    place(13, 'Protea Learning Lounge', '8am-6pm', 1),
    place(14, 'Yellowwood Study Area', '24', 1),
    place(2, 'Fynbos Herbarium Library', '10am-12pm'),
    place(3, 'Nomvula Dube Law Library', '8:30am-5pm'),
    place(31, 'Law 24/7 Study Room', '24', 3),
    place(4, 'Built Environment Library', '8:30am-5pm'),
    place(5, 'Thandi Mokoena Health Sciences Library', '8:30am-5pm'),
    place(51, 'Clinic Junction', '8:30am-10pm', 5),
    place(6, 'Garden Hall Library', '8:30am-5pm'),
    place(7, 'Institute of Child Health Library', '9am-3pm'),
    place(8, 'Lwazi Khumalo Music Library', '8:30am-4:30pm'),
  ];
}

/// An afternoon before exams: every library closes at another hour, one after
/// midnight, one has a break, one is over, and one says nothing.
final examAfternoon = DateTime.utc(2027, 5, 13, 14, 10);

List<Map<String, Object?>> examPlaces() {
  final monday = DateTime.utc(2027, 5, 10);
  List<String> week(String day, [String sat = 'closed', String? sun]) => [
    for (var i = 0; i < 5; i++) day,
    sat,
    sun ?? 'closed',
  ];
  return [
    feedPlace(
      1,
      'Main Library',
      usual: week('8am-2am', '9am-10pm', '10am-6pm'),
      monday: monday,
    ),
    feedPlace(
      11,
      'Night Study Hall',
      parent: 1,
      usual: List.filled(7, '24'),
      monday: monday,
    ),
    feedPlace(
      12,
      'Research Commons',
      parent: 1,
      usual: week('8am-6pm'),
      monday: monday,
    ),
    feedPlace(
      2,
      'Nomvula Dube Law Library',
      usual: week('8am-10pm', '9am-5pm'),
      monday: monday,
    ),
    feedPlace(
      3,
      'Thandi Mokoena Health Sciences Library',
      usual: week('8am-10pm', '9am-1pm'),
      monday: monday,
    ),
    feedPlace(
      4,
      'Built Environment Library',
      usual: week('8:30am-5pm'),
      monday: monday,
    ),
    feedPlace(
      5,
      'Lwazi Khumalo Music Library',
      usual: week('8:30am-12:30pm,1:30pm-5pm', '9am-12pm'),
      monday: monday,
    ),
    feedPlace(
      6,
      'Fynbos Herbarium Library',
      usual: week('10am-12pm'),
      monday: monday,
    ),
    feedPlace(
      7,
      'Institute of Child Health Library',
      usual: List.filled(7, ''),
      monday: monday,
    ),
  ];
}

// Pages of uct.ac.za.

/// [body] as the main content of a page, with menus and a form around it that
/// must never be read.
String uctHtml(String body, {String title = 'Page'}) =>
    '''
<!DOCTYPE html><html><head><title>$title</title></head><body>
<nav><a href="/calendar/terms">Terms</a></nav>
<main role="main"><div class="region region-content">
<div id="block-blip-uct-mainpagecontent">$body</div></div></main>
<footer>Updated 1 January 2001</footer></body></html>''';

String _article(String body) =>
    '<article class="node node--type-page node--view-mode-full full">'
    '<div class="node__content">$body</div></article>';

const _terms = [
  ['1st&nbsp;quarter', '16 February to 27 March', '8 February to 19 March'],
  ['1st&nbsp;vacation', '28 March to 6 April', '20 March to 29 March'],
  ['2nd quarter', '7 April to 15 June', '30 March to 7 June'],
  ['Mid-year vacation', '16 June to 26 July', '8 June to 11 July'],
  ['3rd quarter', '27 July to 4&nbsp;September', '12 July to 20 August'],
  ['Mid-term vacation', '5 September to 13 September', '21 to 29 August'],
  ['4th quarter', '14 September to 18 December', '30 August to 17 December'],
  [
    'Summer Term 2026',
    '23 November to 18 December',
    '8 November to 6 December',
  ],
];

String termsPage([List<List<String>> rows = _terms]) => uctHtml(
  _article(
    '<p>The terms.</p><!-- <table><tr><td></td><td>2016</td></tr>'
    '<tr><td>1st quarter</td><td>1 March to 2 April 2016</td></tr></table> -->'
    '<table><tbody>'
    '<tr><td>&nbsp;</td><td><strong>2026</strong></td>'
    '<td><strong>2027</strong></td></tr>'
    '${[for (final row in rows) '<tr><td><strong>${row[0]}</strong></td><td>${row[1]} 2026</td><td>${row[2]} 2027</td></tr>'].join()}'
    '</tbody></table><p>Updated: 8 May 2026</p>',
  ),
);

/// A month of the day-by-day calendar. [programme] has the lines for students
/// and [others] what stands in the next column. [slips] prints the wrong
/// weekday for those days.
String monthTable(
  int year,
  int month, {
  Map<int, String> programme = const {},
  Map<int, String> others = const {},
  Set<int> slips = const {},
}) {
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  final rows = StringBuffer();
  for (
    var date = DateTime.utc(year, month);
    date.month == month;
    date = date.add(const Duration(days: 1))
  ) {
    final printed =
        _weekdays[(date.weekday - 1 + (slips.contains(date.day) ? 1 : 0)) % 7];
    final lines = (programme[date.day] ?? '&nbsp;').split('|');
    final span = lines.length > 1 ? ' rowspan="${lines.length}"' : '';
    rows.write(
      '<tr><td$span><p>${date.day}</p></td>'
      '<td$span><p>${printed.substring(0, 3)}</p></td>'
      '<td><p>${lines.first}</p></td>'
      '<td$span><p>${others[date.day] ?? '&nbsp;'}</p></td></tr>',
    );
    for (final line in lines.skip(1)) {
      rows.write('<tr><td><p>$line</p></td></tr>');
    }
  }
  return '<table class="table"><tbody>'
      '<tr><td colspan="2"><p>${months[month - 1]} $year&nbsp;</p></td>'
      '<td><p>Academic Programme</p></td><td><p>Meetings</p></td></tr>'
      '$rows</tbody></table>';
}

/// Numbered days from [from] to [to], weekends left out.
Map<int, String> dayRun(
  int year,
  int month,
  int from,
  int to,
  String words, {
  int number = 1,
}) {
  final days = <int, String>{};
  for (var day = from; day <= to; day++) {
    if (DateTime.utc(year, month, day).weekday > 5) continue;
    days[day] = '$words ${number++}';
  }
  return days;
}

String academicPage([List<String>? months]) => uctHtml(
  _article(
    '<h2>Overview</h2><table><tr><td>January</td><td>5 days</td></tr></table>'
    '<h2>Calendar</h2>${(months ?? academicMonths()).join()}',
  ),
);

List<String> academicMonths() => [
  monthTable(
    2027,
    3,
    programme: {
      ...dayRun(2027, 3, 1, 19, 'Teaching day', number: 16),
      for (final day in [23, 24, 25]) day: 'Mid-semester break',
      for (final day in [21, 22, 26, 29]) day: 'Public holiday',
      ...dayRun(2027, 3, 30, 31, 'Teaching day', number: 31),
    },
    others: {
      21: 'Human Rights Day',
      22: 'Graduation',
      23: 'Graduation; Meeting Free Week',
      24: 'Graduation; Meeting Free Week',
      26: 'Good Fri',
      29: 'Family Day',
    },
  ),
  monthTable(
    2027,
    4,
    programme: {
      ...dayRun(2027, 4, 1, 26, 'Teaching day', number: 33),
      27: 'Public holiday',
      ...dayRun(2027, 4, 28, 30, 'Teaching day', number: 51),
    },
    others: {27: 'Freedom Day'},
  ),
  monthTable(
    2027,
    5,
    programme: {
      1: 'Public holiday',
      ...dayRun(2027, 5, 3, 11, 'Teaching day', number: 54),
      ...dayRun(2027, 5, 12, 18, 'Consolidation day'),
      ...dayRun(2027, 5, 19, 31, 'Exams day'),
    },
    others: {1: "Workers' Day", 19: 'Board 14:00'},
  ),
  monthTable(
    2027,
    6,
    programme: {
      ...dayRun(2027, 6, 1, 7, 'Exams day', number: 10),
      8: 'Marking|Vacation starts',
      16: 'Public holiday',
      18: 'All results on</p><p>system',
      ...{
        for (final day in [28, 29, 30]) day: 'Supps &amp; DE (F courses)',
      },
    },
    others: {16: 'Youth Day'},
  ),
  monthTable(
    2027,
    7,
    programme: {
      9: 'SUPP &amp;DE Results on system',
      ...dayRun(2027, 7, 12, 30, 'Teaching day'),
    },
  ),
  monthTable(
    2027,
    8,
    programme: {
      ...dayRun(2027, 8, 2, 20, 'Teaching day', number: 16),
      9: 'Public holiday',
      for (final day in [23, 24, 25, 26, 27]) day: 'Vacation',
      30: 'Teaching day 30',
      31: 'Teaching day 31',
    },
    others: {9: "National Women's Day"},
  ),
  monthTable(
    2027,
    9,
    programme: {
      ...dayRun(2027, 9, 1, 30, 'Teaching day', number: 32),
      24: 'Public holiday',
    },
    others: {24: 'Heritage Day'},
  ),
  // In the second semester UCT writes the same things in other words.
  monthTable(
    2027,
    10,
    programme: {
      ...dayRun(2027, 10, 1, 12, 'Teaching day', number: 53),
      for (final day in [13, 14, 15, 18, 19]) day: 'Consolidation',
      ...dayRun(2027, 10, 20, 31, 'Exam day'),
    },
    others: {20: 'PC09 USRC 15:30'},
  ),
  monthTable(
    2027,
    11,
    programme: {
      ...dayRun(2027, 11, 1, 8, 'Exam day', number: 9),
      for (final day in [9, 10, 11, 12, 15, 16, 17, 18]) day: 'Marking',
      19: 'Results on system',
      for (final day in [22, 23, 24, 25, 26]) day: 'DE &amp; Supp exams day',
    },
  ),
  monthTable(
    2027,
    12,
    programme: {
      3: 'DE/SUPP results on system',
      16: 'Public holiday',
      17: 'Release of Final results',
    },
    others: {16: 'Day of Reconciliation'},
  ),
];

/// The summer before them, as UCT has it: public holidays, supplementary exams,
/// results and registration.
List<String> summerMonths() => [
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
  monthTable(
    2027,
    1,
    programme: {
      1: 'Public holiday',
      for (final day in [11, 12, 13, 14, 15]) day: 'Supps &amp; DE',
      22: 'ALL Supp/DE results on system',
      for (final day in [25, 26, 27, 28, 29])
        day: 'Orientation &amp; registration',
    },
    others: {1: "New Year's Day"},
  ),
  monthTable(
    2027,
    2,
    programme: {
      for (final day in [1, 2, 3, 4, 5]) day: 'Orientation &amp; registration',
      ...dayRun(2027, 2, 8, 28, 'Teaching day'),
    },
  ),
];

/// Both years, from the middle of the summer vacation on.
http.Response summerCalendar() => http.Response.bytes(
  utf8.encode(academicPage([...summerMonths(), ...academicMonths()])),
  200,
);

// Events.

const eventKinds = {
  501: 'Seminars, talks and public lectures',
  536: 'Short courses  and workshops',
  1038: 'Arts, culture  and sport',
};

typedef FakeEvent = ({
  String title,
  String address,
  String from,
  String to,
  String summary,
});

const fakeEvents = <FakeEvent>[
  (
    title: 'Botany&rsquo;s open greenhouse',
    address: 'https://science.uct.ac.za/events/open-greenhouse',
    from: '17 March 2027',
    to: '17 March 2027',
    summary: 'Walk through the collection with the people who look after it.',
  ),
  (
    title: 'Who owns the city at night? A public lecture on light and safety',
    address: 'https://ebe.uct.ac.za/events/city-at-night',
    from: '23 March 2027',
    to: '23 March 2027',
    summary: 'Prof Nomalanga Dube on forty years of street lighting.',
  ),
  (
    title: 'Contracts for engineers',
    address: 'https://ebe.uct.ac.za/events/contracts-for-engineers',
    from: '5 April 2027',
    to: '9 April 2027',
    summary: 'A five-day short course.',
  ),
  (
    title: 'Student film week',
    address: '/events/student-film-week',
    from: '12 April 2027',
    to: '16 April 2027',
    summary: 'Five evenings of short films made on campus this year.',
  ),
  (
    title: 'First Aid, level 1',
    address: 'https://health.uct.ac.za/events/first-aid-1',
    from: '19 April 2027',
    to: '26 November 2027',
    summary: '',
  ),
];

String eventsPage([List<FakeEvent> events = fakeEvents, String after = '']) =>
    uctHtml('''
<div class="view view-uct-events-upcoming"><div class="view-filters">
<form><select name="by-event-type"><option value="All">- Any -</option>
${[for (final MapEntry(:key, :value) in eventKinds.entries) '<option value="$key">$value</option>'].join()}
</select></form></div><div class="view-content">
${[for (final event in events) _teaser(event)].join()}
</div>$after</div>''');

String _teaser(FakeEvent event) =>
    '''
<div class="views-row"><article about="${event.address}" class="node node--type-event node--view-mode-teaser">
<div class="node__media"><a href="${event.address}"><img src="/sites/default/files/styles/thumb/public/invented.png?h=1"></a></div>
<div class="node__content"><h3 class="node__title"><a href="${event.address}"><span>${event.title}</span></a></h3>
<div class="preview-only"><div class="date--start">${event.from}</div><div class="date--end">(Ends ${event.to})</div></div>
<div class="field field--name-body">${event.summary}</div></div></article></div>''';

const _lecture = '''
<p>For forty years, Cape Town has decided street by street who walks home in the light. Prof Nomalanga Dube reads the city&rsquo;s own maps to show how those decisions were made.</p>
<h3>After the lecture</h3><p>There is tea in the foyer, and students can put questions to the panel:</p>
<ul><li>Dr Imraan Petersen, urban design</li><li>Lerato Maseko, transport planning</li></ul>''';

/// As long as the pages of camps and courses are, with bold lines for headings.
const longEventBody = '''
<p>Build a small bridge in two weeks, and find out why it falls down. No experience is needed, and every team works with a tutor from the department.</p>
<p>The workshop is for students who like to make things. You bring an idea, and over two weeks you draw it, build it at a scale of one to twenty and load it until it breaks. On the last day everybody meets on the plaza to see the others&rsquo; work.</p>
<p><strong>Dates</strong></p>
<ul><li><strong>Building weeks:</strong> Monday 5 to Friday 9 April 2027, every day from nine</li><li><strong>The big test:</strong> Friday 16 April 2027, on the plaza</li></ul>
<p><strong>What you get</strong></p>
<ul><li>All materials and tools</li><li>A tutor for every five students</li><li>A finished model to take home</li></ul>
<p><strong>Who can apply</strong></p>
<ul><li>Students registered at UCT in 2027</li><li>Students of any faculty, also without a course in design</li></ul>
<p><strong>How to apply</strong><br>Complete the <a href="https://forms.example.org/bridges">application form</a> by Friday 26 March 2027. You will be asked for your faculty and for a sketch.</p>
<p><strong>Selection</strong><br>The organisers choose thirty students, from as many faculties as they can. Everybody hears from them.</p>
''';

String eventPage({
  String title =
      'Who owns the city at night? A public lecture on light and safety',
  String duration = '23 March 2027',
  String venue = 'Lecture Theatre 2, Kerneels Building, Upper Campus',
  List<(String, String)> sessions = const [('Tue, 23 Mar 27', '17:30 - 19:00')],
  String practical = '<p>Free, and open to everyone. Doors open at <strong>17:00</strong>.</p>',
  String body = _lecture,
  String picture = '',
}) =>
    '''
<!DOCTYPE html><html><body>
<article class="node node--type-event node--view-mode-hero hero"><h1 class="node__title"><span>$title</span></h1>${picture.isEmpty ? '' : '<div class="node__media"><img src="$picture"></div>'}</article>
<main role="main"><div class="region-content">
<article class="node node--type-event node--view-mode-full full"><div class="node__content">
<section class="node__aside"><span class="event--duration--total-duration">$duration</span>
<div class="field field--name-field-venue-ref">$venue</div>
<div class="event-dates-content"><p class="event-times-label">Times</p>
${[for (final (day, time) in sessions) '<div class="date-grouping"><p class="event-day">$day</p><p class="event-time">$time</p></div>'].join()}
</div>
<div class="field field--name-field-info">$practical</div>
<div class="field field--name-field-url"><a href="https://forms.example.org/city">Reserve a seat</a></div>
<div class="field field--name-field-contact-info"><p>Email <a href="mailto:events@example.org">the events office</a></p></div>
</section>
<section class="node__main"><div class="field field--name-body">
$body</div></section>
<aside class="node__aside--last"><div class="views-element-container"><article class="node node--type-event node--view-mode-teaser">
<div class="field field--name-body">Another event altogether</div></article></div></aside>
</div></article></div></main></body></html>''';

String libraryCalendar([String? events]) => [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  events ??
      [
        calendarEntry(
          title: r'Finding sources\, fast',
          from: '20270317T110000Z',
          to: '20270317T120000Z',
          place: r'Training Room\, Main Library',
          text:
              r'Bring a question from your own course. \n\nNo booking needed.',
          category: 'Library basics > first years',
        ),
        calendarEntry(
          title: 'Referencing without tears',
          from: '20270406T120000Z',
          to: '20270406T130000Z',
          category: 'Library basics',
        ),
      ].join('\r\n'),
  'END:VCALENDAR',
  '',
].join('\r\n');

String calendarEntry({
  required String title,
  required String from,
  String? to,
  String place = '',
  String text = '',
  String category = '',
}) => [
  'BEGIN:VEVENT',
  'DTSTART:$from',
  if (to != null) 'DTEND:$to',
  'SUMMARY:$title',
  // A long line is folded in the feed, in the middle of a word.
  if (text.length > 30)
    'DESCRIPTION:${text.substring(0, 25)}\r\n ${text.substring(25)}'
  else
    'DESCRIPTION:$text',
  if (place.isNotEmpty) 'LOCATION:$place',
  'ORGANIZER;CN="A: B":MAILTO:library@example.org',
  if (category.isNotEmpty) 'CATEGORIES:$category',
  'URL:https://uct.ac.za.libcal.com/event/${title.hashCode.abs()}',
  'END:VEVENT',
].join('\r\n');

// Usual hours.

String wellnessPage([String? rows]) => uctHtml(
  _article(
    '<p>The service has rooms on several campuses.</p>'
    '<p><strong>Please note:</strong> You need a booking before you come. '
    'See our page <a href="/dsa/appointments">Appointments</a>.</p>'
    '<p><strong>Walk-in services</strong> are for students with urgent '
    'symptoms; no booking required.</p>'
    '<table><thead><tr><th>Campus</th><th>Service Point</th>'
    '<th>Opening Hours</th><th>Location</th><th>Directions</th></tr></thead>'
    '<tbody>${rows ?? '''
<tr><td>Lower Campus</td><td>Rosebank House (main service point)<p><em>Walk-in services and emergencies</em></p></td><td>Mon–Fri, 08h30–16h30</td><td>12 Invented Road, Rosebank</td><td><a href="https://maps.example.org/1">Google Maps</a></td></tr>
<tr><td rowspan="3">Upper Campus</td><td>Science Building</td><td>Mon–Fri, 08h30–16h30</td><td>Room 5.1, Library Road</td><td><a href="https://maps.example.org/2">Google Maps</a></td></tr>
<tr><td>Students&rsquo; Union<br>Walk-in services</td><td>Mon–Tue, 08h30–16h30</td><td>Level 6, Room 6.24</td><td><a href="javascript:alert(1)">Google Maps</a></td></tr>
<tr><td>Sports Clinic<br>Temporarily closed</td><td>Mon–Fri, 08h30–17h00</td><td>Room 5.07</td><td></td></tr>'''}</tbody></table>',
  ),
);

String gymPage([
  String hours =
      'Mondays to Fridays &ndash; 06:00 to 20:00<br>'
      'Weekends and public holidays &ndash; 09:00 to 13:00',
]) => uctHtml(
  _article(
    '<p>The gym is on lower campus.</p><p>$hours</p>'
    '<p>Membership costs R900.</p>',
  ),
);

String labsPage() => uctHtml(
  _article(
    '''
<table><tr><td>Lab</td><td>Who can use it?</td><td>Lab location</td></tr>
<tr><td><a href="/science-labs">Science labs</a></td><td>All students</td><td>Ground floor, Computing Building</td></tr>
<tr><td rowspan="2"><a href="/res-labs">Residence labs</a></td><td>The Rosebank Learning Centre is open to all UCT students.</td><td>Rosebank Learning Centre</td></tr>
<tr><td>Residents only</td><td>Kopano<br>Baobab</td></tr>
<tr><td>Labs without a page</td><td>Nobody</td><td>Nowhere</td></tr></table>''',
  ),
);

String labPage() => uctHtml(
  _article(
    '''
<table><tr><td>Lab</td><td>Who can use it?</td><td>Number of PCs</td><td>Location of lab</td></tr>
<tr><td colspan="4">Open labs</td></tr>
<tr><td>Lab A</td><td rowspan="2">Open to all, but mainly used by Computer Science</td><td>88</td><td rowspan="2">Room 1.06, Computing Building</td></tr>
<tr><td>Lab B</td><td>32</td></tr></table>
<table><tr><td>Lab</td><td>Term time</td><td>Times</td><td>Vacations</td><td>Times</td></tr>
<tr><td rowspan="2">Lab A<br>Lab B</td><td>Monday - Thursday</td><td>08h30 - 21h30</td><td rowspan="2" colspan="2">Closed in the June and December vacations.</td></tr>
<tr><td>Friday - Sunday</td><td>10h00 - 00h00</td></tr>
<tr><td colspan="5">NOTE: Hours may change.</td></tr></table>
<table><tr><td>Lab</td><td>Lab A</td><td>Lab B</td></tr><tr><td>Python</td><td>x</td><td></td></tr></table>''',
  ),
);

/// Labs that each have a building and users of their own, and more than one
/// week of hours, as the longest real pages do.
String mixedLabsPage() => uctHtml(
  _article(
    '''
<table><tr><td>Lab</td><td>Who can use it?</td><td>Number of PCs</td><td>Location of lab</td></tr>
<tr><td>Rosebank</td><td>All UCT students, and lecturers for teaching</td><td>79</td><td>Rosebank Learning Centre</td></tr>
<tr><td>Kopano</td><td>Residents of Kopano</td><td>32</td><td>Kopano</td></tr>
<tr><td>Baobab</td><td>Residents of Baobab</td><td>40</td><td>Baobab</td></tr>
<tr><td>Red and Red Extension Labs</td><td>Primarily used for Engineering teaching classes</td><td>81 (25)</td><td>5th Floor, Invented Building</td></tr></table>
<table><tr><td>Lab</td><td>Term time</td><td>Times</td><td>Vacations</td><td>Times</td></tr>
<tr><td rowspan="2">Rosebank</td><td>Monday - Thursday</td><td>10h00 - 00h00</td><td>Monday - Friday</td><td>10h00 - 16h30</td></tr>
<tr><td>Friday - Sunday</td><td>10h00 - 22h00</td><td>Saturday - Sunday</td><td>Closed</td></tr>
<tr><td>Kopano<br>Baobab</td><td>Monday - Sunday</td><td>Labs are open 24 hours</td><td>Weekends and public holidays</td><td>Closed</td></tr></table>''',
  ),
);

/// Maps under bold names, with small pictures and Google Maps beside them.
String mapsPage() => uctHtml(
  _article(
    [
      for (final (name, file) in [
        ('North Campus', 'north.jpg'),
        ('Hill &amp; Valley Campuses', 'hill.jpg'),
        ('Residence map', 'residences.gif'),
        ('All campuses', 'all.jpg'),
      ])
        '''
<div><p><strong>$name</strong> – <a href="/sites/maps/$file">view full size</a></p>
<p><a href="/sites/maps/$file"><img alt="$name map" src="/small/$file"></a></p>
<p>Google map: <a href="https://maps.google.com/maps?q=1">$name</a></p></div>''',
    ].join(),
  ),
);

/// Handbooks in all the ways the page writes them down.
String handbooksPage() => uctHtml(
  _article('''
<h3>General handbooks</h3>
<p><strong>Student Housing (SH)</strong></p>
<ul><li><a href="/media/11">General Housing Information</a> (Handbook&nbsp;1, 2026)</li>
<li><a href="/media/12">General Housing Information</a> (Handbook&nbsp;1, 2027)</li></ul>
<p><a href="/sites/files/rules.pdf"><strong>General Rules and Policies</strong></a> (Handbook&nbsp;3, 2026)</p>
<h3>Faculty handbooks</h3>
<p><strong>Sample Studies</strong> – 2027</p>
<ul><li><a href="https://uct.ac.za/students/media/21">Undergraduate </a>(Handbook&nbsp;6a, 2027)</li>
<li><a href="https://uct.ac.za/students/media/22">Postgraduate</a> (Handbook&nbsp;6b, 2027)</li></ul>
<p><a href="https://uct.ac.za/students/media/23"><strong>Example Science</strong></a> – (Handbook&nbsp;11, 2027)</p>
<h3>Older handbooks</h3>
<p>Ask the <a href="/archive">archive</a>, or see <a href="https://example.com/old.pdf">another site</a>.</p>
<p>Updated: 26 January 2026</p>'''),
);

/// Answers every campus information source from the pages above. An entry in
/// [instead] replaces the reply of the address that contains its key.
http.Client campusInfoClient({
  Map<String, http.Response Function()> instead = const {},
}) {
  http.Response answer(String body) =>
      http.Response.bytes(utf8.encode(body), 200);
  return MockClient((request) async {
    final address = '${request.url}';
    for (final MapEntry(:key, :value) in instead.entries) {
      if (address.contains(key)) return value();
    }
    if (address == '${libraryHoursSource.uri}') return answer(libraryFeed());
    if (address == '${libraryEventsSource.uri}') {
      return answer(libraryCalendar());
    }
    if (address.endsWith('?by-event-type=536')) {
      return answer(eventsPage([fakeEvents[2], fakeEvents[4]]));
    }
    if (address.contains('?by-event-type=')) return answer(eventsPage([]));
    if (address == '${eventsSource.uri}') return answer(eventsPage());
    if (address == '${termsSource.uri}') return answer(termsPage());
    if (address == '${academicDaysSource.uri}') return answer(academicPage());
    if (address == '${servicePointsSource.uri}') return answer(wellnessPage());
    if (address == '${gymSource.uri}') return answer(gymPage());
    if (address == '${labsSource.uri}') return answer(labsPage());
    if (address == '${campusMapsSource.uri}') return answer(mapsPage());
    if (address == '${handbooksSource.uri}') return answer(handbooksPage());
    if (address.contains('res-labs')) return answer(mixedLabsPage());
    if (address.contains('-labs')) return answer(labPage());
    if (address.contains('/events/')) return answer(eventPage());
    return http.Response('', 404);
  });
}

LiveData campusInfoLive({
  Map<String, http.Response Function()> instead = const {},
  LiveStorage? storage,
  DateTime Function()? now,
}) => LiveData(
  client: campusInfoClient(instead: instead),
  storage: storage ?? LiveStorage.memory(),
  now: now ?? () => campusInfoNow.subtract(const Duration(hours: 2)),
);

/// Reads everything before the first page is shown. Large pages are read off
/// the main thread, and a widget test does not wait for that.
///
/// Without [libraryEvents] it is ten seconds faster: Ridge leaves that long
/// between two requests to the libraries.
Future<void> readCampusInfo(LiveData live, {bool libraryEvents = true}) =>
    Future.wait([
      live.libraryHours.open(),
      if (libraryEvents) live.libraryEvents.open(),
      live.events.open(),
      live.openAcademicYear(),
      live.feed(servicePointsSource).open(),
      live.feed(gymSource).open(),
      live.feed(labsSource).open(),
      live.feed(campusMapsSource).open(),
      live.feed(handbooksSource).open(),
    ]);
