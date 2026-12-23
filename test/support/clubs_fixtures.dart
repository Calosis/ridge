import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/clubs/club_sources.dart';
import 'package:ridge/data/live/live.dart';

/// Pages built the way UCT builds them. The societies, the people and every
/// address in them are made up.

final clubsNow = DateTime.utc(2027, 3, 9, 13, 20);

String _page(String body, {String menu = ''}) =>
    '<html><body><nav>$menu</nav><main><article class="node node--type-page node--view-mode-full">'
    '$body</article></main></body></html>';

String _table(Iterable<List<String>> rows) =>
    '<table><tbody>${[for (final row in rows) '<tr>${row.map((cell) => '<td>$cell</td>').join()}</tr>'].join()}</tbody></table>';

String _mail(String address) => '<a href="mailto:$address">$address</a>';

typedef FakeSociety = ({String name, String? mail, String? site});

FakeSociety _society(String name, [String? mail, String? site]) =>
    (name: name, mail: mail, site: site);

final fakeSocieties = <String, (String, List<FakeSociety>)>{
  'Academic Societies': (
    'These societies help students at UCT to enjoy their field of study, and '
        'to meet the people who work in it. Most of them hold talks, visits '
        'and evenings with careers in mind.',
    [
      _society('UCT Beekeeping Biological Society', 'bees@societies.example'),
      _society(
        'Bridge Builders of Built Environment',
        'bridge@societies.example',
      ),
      _society('Moot Court Circle', 'moot@societies.example'),
      _society('UCT Number Lovers Mathematics Society'),
    ],
  ),
  'Faith Societies': (
    'Faith societies give students of every belief a place to meet, to learn '
        'and to celebrate.',
    [
      _society('Harbour Church on Campus', 'harbour@societies.example'),
      _society('Lantern Interfaith Circle', 'lantern@societies.example'),
      _society('Muslim Student Readers', 'readers@societies.example'),
    ],
  ),
  'National/cultural Societies': (
    'Students who come from the same country or share a culture keep it alive '
        'together, and show it to everybody else.',
    [
      _society('Highland Students’ Association', 'highland@societies.example'),
      _society('Lake Region Society', 'lake@societies.example'),
    ],
  ),
  'Political Societies': (
    'Societies for students who want to talk about politics or to take part '
        'in it.',
    [_society('Open Table Forum', 'opentable@societies.example')],
  ),
  'Special interest Societies': (
    'Everything else that students like to do together, from singing to '
        'watching the stars.',
    [
      _society('Ballroom Beginners', 'ballroom@societies.example'),
      _society(
        'Board Gamers of the Green Mile',
        'games@societies.example',
        'http://www.facebook.com/greenmilegamers/',
      ),
      _society('UCT Evening Choir', 'choir@societies.example'),
      _society('Fynbos Birding Society', 'birds@societies.example'),
      _society(
        'Southern Suburbs Association of Amateur Film Makers and Photographers '
            '(SSAAFMP) UCT Student Chapter',
        'film@societies.example',
      ),
      _society('Quiet Knitters'),
    ],
  ),
};

String societiesPage([
  Map<String, (String, List<FakeSociety>)>? groups,
]) => _page(
  '<h2>Societies Overview</h2>'
  '<p>Each society is run by students, and any student may be a member.</p>'
  '<p><strong>How to join a society at UCT</strong></p>'
  '<p>Students can become members of societies throughout the academic year. '
  'During O-Week every society has a table on the Plaza.</p>'
  '<p>Students who miss O-Week can go to the Societies Helpdesk on Level 5, '
  'Steve Biko Students’ Union, or write to '
  '<a href="mailto:helpdesk@societies.example">the helpdesk</a>.</p>'
  '<div class="uct-accordion"><h3 class="uct-accordion__title">UCT Active '
  'Societies</h3>'
  '${[
    for (final MapEntry(key: name, value: (about, list)) in (groups ?? fakeSocieties).entries) '<div class="uct-accordion__item"><div class="uct-accordion__question">'
          '$name</div><div class="uct-accordion__content"><p>$about</p>'
          '${_table([
            ['Society &amp; Website', 'Email'],
            for (final society in list) [society.site == null ? society.name : '<a href="${society.site}">${society.name}</a>', society.mail == null ? '&nbsp;' : _mail(society.mail!)],
          ])}</div></div>',
  ].join()}</div>'
  '<div class="uct-accordion"><h3 class="uct-accordion__title">How to start a '
  'society</h3><div class="uct-accordion__item"><div '
  'class="uct-accordion__question">Requirements</div><div '
  'class="uct-accordion__content"><p>A new society needs a constitution, a '
  'committee and 30 members.</p><h2>Submission</h2><p>Send the form to Student '
  'Affairs by 31 March.</p></div></div></div>',
);

String agenciesPage() => _page(
  '<h2>Active Development Agencies</h2>'
  '${_table([
    ['Name', 'Email'],
    ['<a href="https://uct.ac.za/radio">Hill Radio</a>', 'radio@agencies.example'],
    ['Saturday Teachers', 'teachers@agencies.example'],
  ])}',
);

const _pages = {
  'Individual sports': [
    ('Archery', '/archery'),
    ('Chess', '/chess'),
    ('Fencing', '/fencing'),
    ('Mountain &amp; Ski', '/mountain-and-ski-club'),
    ('Swimming', '/swimming'),
    ('Table Tennis', '/table-tennis'),
    ('Tennis', '/tennis'),
    ('Yacht', '/yacht'),
  ],
  'Team sports': [
    ('Basketball', '/basketball'),
    ('Hockey', '/hockey'),
    ('Rugby', '/uct-ikey-tigers-rugby-club'),
    ('Ultimate', '/ultimate'),
  ],
};

/// Synthetic prices.
const _fees = [
  ('Archery', 'ARC', 'R610'),
  ('Basketball', 'BBL', 'R1710.00'),
  ('Basketball Social', 'BBL SOC', 'R810'),
  ('Chess', 'CHS', 'R510'),
  ('Fencing', 'FNC', 'R710'),
  ('Hockey', 'HCK', 'R3 710'),
  ('Judo', 'TBC', 'R760'),
  ('Mountain &amp; Ski', 'MSC', 'R290'),
  ('Rugby', 'RGB', 'R3 310'),
  ('Rugby Women', 'RGB W', 'R3 310'),
  ('Swimming', 'SWI', 'R1 110'),
  ('Table Tennis', 'TTN', 'R560'),
  ('Tennis', 'TNS', 'R1 910'),
  ('Tennis Social', 'TNS SOC', 'R560'),
  ('Ultimate Frisbee', 'ULT', 'R460'),
  ('Yachting', 'YAC', 'R1 410'),
];

String sportsPage() => _page(
  '<h2>Overview</h2><p>UCT has clubs for every level.</p>'
  '${_table([
    ['CLUBS', 'CODE', 'FEE'],
    for (final (name, code, fee) in _fees) [name, code, fee],
  ])}'
  '<p>All external members pay a fee of their own (external members need the '
  'approval of the council).</p>',
  menu:
      '<ul>${[
        for (final MapEntry(key: kind, value: clubs) in _pages.entries) '<li class="menu-item"><a href="#">$kind</a><ul>${[for (final (name, path) in clubs) '<li class="menu-item"><a href="$path">$name</a></li>'].join()}</ul></li>',
      ].join()}</ul>',
);

const _times = [
  ('Archery', 'Monday and Wednesday: 16h00-18h00 - Sports Centre Hall 1'),
  ('Basketball', 'Tuesday and Thursday:17h00-22h00'),
  ('Canoe', 'Tuesday:18H00, Thursday: 16h00 (Club NOT Active in 2024)'),
  ('Chess', 'Tuesday &amp; Thursday: 18h00- 20h00 - Chess Room'),
  ('Fencing', 'Monday and Thursday: 16h00-19h00 - Sports Centre Hall 2'),
  ('Judo', 'Contact Sports Admin'),
  ('Tennis', 'Monday to Thursday: 17h30-19h00'),
  ('Yacht/Sailing', 'Friday: 16h30-19h00, Saturday and Sunday: 09h00-15h00'),
];

String sportTimesPage() => _page(
  _table([
    ['CLUBS', 'PRACTISING TIMES AND VENUES'],
    for (final (name, times) in _times) ...[
      ['&nbsp;', '&nbsp;'],
      [name, times],
    ],
  ]),
);

String coordinatorsPage() => _page(
  _table([
    ['Role/Person', 'Details'],
    [
      '<strong>Thandi Example</strong><br>Sports Coordinator',
      '<p>Areas of Responsibility: Archery, Chess, Fencing, Tennis</p>'
          '<p>Email: ${_mail('thandi@sport.example')}<br>Phone: 021 000 0001'
          '<br>Location: Sports Centre Room 1.01</p>',
    ],
    [
      '<strong>Pieter Voorbeeld</strong><br>Club Administrator',
      '<p>Area of Responsibility: Rugby</p>'
          '<p>Email: ${_mail('pieter@sport.example')}</p>',
    ],
  ]),
);

String sportNewsPage({bool closed = true}) => _page(
  '${closed ? '<article class="media"><div class="field--name-name">Online '
            'subscriptions are closed</div><div '
            'class="field--name-field-caption-long">Caption Online sign-up on '
            'PeopleSoft is closed for this year. Go to the Sports Centre to '
            'join.</div></article>' : ''}'
  '<article class="media"><div class="field--name-name">A win for the first '
  'team</div><div class="field--name-field-caption-long">They played well.'
  '</div></article>',
);

String signUpPage() => _page(
  '<p>You can sign up for a sport club online on PeopleSoft.</p>'
  '<p><strong>Steps to join on PeopleSoft</strong></p>'
  '<p>1. Go to PeopleSoft at <a href="https://studentsonline.uct.ac.za%20/">'
  'https://studentsonline.uct.ac.za</a></p>'
  '<p>2. Log in with your student number and your UCT password.</p>'
  '<p>3. Choose the tile for clubs and societies.</p>'
  '<p>4. Read the conditions and agree to them.</p>'
  '<p>5. Search for the code of the club and choose it.</p>'
  '<p>6. Confirm the fee. It is added to your fee account.</p>',
);

/// A club that has written about everything.
String archeryPage() => _page(
  '<p>Archery is for everybody who likes a quiet hour and a straight line. No '
  'experience is needed: the first term starts with lessons for beginners, and '
  'a coach is there every week.</p>'
  '<p>The club has bows for its members, for the left hand and for the right. '
  'You are welcome to bring your own. We shoot at 18 metres, and at 30 metres '
  'when the hall is ours for the evening.</p>'
  '<img src="/sites/default/files/archery-hall.png" alt="Slide 1">'
  '<h1>Practices:</h1><p>Sports Centre 1</p>'
  '<p>Monday: 4-6pm (Coached)</p><p>Wednesday: 4-6pm (Coached)</p>'
  '<h2>Membership:</h2><p>Students: R610 per year</p>'
  '<h2>Includes:</h2><ul><li>Use of our equipment</li><li>Coached practices'
  '</li><li>Socials</li><li>Competitions inside the club</li></ul>'
  '<p>Visit our <a href="https://www.instagram.com/example_archery/">Instagram '
  'page</a>, or write to ${_mail('archery@uct.ac.za')}</p>'
  '<p>Club Chairperson: A Student<br>Email Address: '
  '${_mail('xmpstu001@myuct.ac.za')}</p>',
);

/// Another price and other times than UCT Sport has.
String tennisPage() => _page(
  '<h2>Overview</h2><p>Tennis for every level, on the courts next to the '
  'dam.</p><h2>Practice times</h2>'
  '<p>Tuesday: 17:30-19:00</p><p>Friday: 15:00-17:00</p>'
  '<h2>Membership</h2><p>The fee for a year is R2 000.</p>',
);

/// A table with a row for each team.
String hockeyPage() => _page(
  '<h2>Overview</h2><p>Hockey for women and for men, from the first team to '
  'those who hold a stick for the first time.</p><h2>Training Times:</h2>'
  '${[
    for (final (team, day, hour) in const [('First team', 'Tuesday', '18h00-19h30'), ('Second team', 'Tuesday', '19h30-21h00'), ('Third team', 'Monday', '18h00-19h30'), ('Fourth team', 'Monday', '19h30-21h00'), ('Fifth team', 'Wednesday', '18h00-19h30'), ('Beginners', 'Wednesday', '19h30-21h00')]) '<p>$team: $day: $hour</p>',
  ].join()}',
);

/// Little more than a sentence.
String chessPage() =>
    _page('<h2>Overview</h2><p>Come and play. Boards are there.</p>');

http.Client clubsClient({
  Map<String, http.Response Function()> instead = const {},
  Uint8List? photo,
}) => MockClient((request) async {
  final address = '${request.url}';
  http.Response page(String html) => http.Response.bytes(
    utf8.encode(html),
    200,
    headers: {'content-type': 'text/html; charset=utf-8'},
  );
  for (final MapEntry(key: end, value: answer) in instead.entries) {
    if (address.endsWith(end)) return answer();
  }
  final sources = {
    '${societiesSource.uri}': societiesPage,
    '${agenciesSource.uri}': agenciesPage,
    '${sportsSource.uri}': sportsPage,
    '${sportTimesSource.uri}': sportTimesPage,
    '${coordinatorsSource.uri}': coordinatorsPage,
    '${sportNoticesSource.uri}': sportNewsPage,
    '${signUpSource.uri}': signUpPage,
    'https://sport.uct.ac.za/archery': archeryPage,
    'https://sport.uct.ac.za/tennis': tennisPage,
    'https://sport.uct.ac.za/chess': chessPage,
    'https://sport.uct.ac.za/hockey': hockeyPage,
  };
  if (sources[address] case final html?) return page(html());
  if (photo != null && address.endsWith('.png')) {
    return http.Response.bytes(
      photo,
      200,
      headers: {'content-type': 'image/png'},
    );
  }
  return http.Response('Not found', 404);
});

LiveData clubsLive({
  Map<String, http.Response Function()> instead = const {},
  Uint8List? photo,
  LiveStorage? storage,
}) => LiveData(
  client: clubsClient(instead: instead, photo: photo),
  storage: storage ?? LiveStorage.memory(),
  now: () => clubsNow.subtract(const Duration(hours: 2)),
);

/// Reads every list, so that a page has them in its first frame.
Future<void> readClubs(LiveData live) async {
  final feeds = <LiveFeed>[
    live.societies,
    live.agencies,
    live.sports,
    live.sportTimes,
    live.sportCoordinators,
    live.sportNotices,
    live.signUp,
  ];
  for (final feed in feeds) {
    await feed.open();
  }
}
