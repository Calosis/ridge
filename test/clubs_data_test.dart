import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/clubs/club_directory.dart';
import 'package:ridge/data/clubs/club_lists.dart';
import 'package:ridge/data/clubs/club_models.dart';
import 'package:ridge/data/clubs/club_page.dart';
import 'package:ridge/data/clubs/club_sources.dart';
import 'package:ridge/data/clubs/followed_clubs.dart';
import 'package:ridge/data/clubs/practice_times.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/clubs_fixtures.dart';

LiveReply _reply(String html, Uri address) =>
    LiveReply.text(html, address: '$address');

SocietyDirectory _societies([String? html]) =>
    parseSocieties(_reply(html ?? societiesPage(), societiesSource.uri));
SportDirectory _sports([String? html]) =>
    parseSports(_reply(html ?? sportsPage(), sportsSource.uri));
List<ListedTimes> _times() =>
    parsePracticeTimes(_reply(sportTimesPage(), sportTimesSource.uri));
ClubPage _club(String html) =>
    parseClubPage(_reply(html, Uri.parse('https://sport.uct.ac.za/example')));

ClubDirectory _directory() => ClubDirectory(
  sports: _sports(),
  societies: _societies(),
  agencies: parseAgencies(_reply(agenciesPage(), agenciesSource.uri)),
);

/// "Beginners 1,3 960-1080 Hall 1 (coached)", one per line.
List<String> _said(PracticeTimes times) => [
  for (final p in times.practices)
    [
      if (p.who.isNotEmpty) p.who,
      p.weekdays.join(','),
      '${p.hours.from}-${p.hours.to}',
      if (p.place.isNotEmpty) p.place,
      if (p.note.isNotEmpty) '(${p.note})',
    ].join(' '),
];

void main() {
  group('practice times', () {
    test('are read the way clubs write them', () {
      for (final (lines, wanted) in const [
        (
          ['Monday and Wednesday: 16h00-18h00 - Sports Centre Hall 1'],
          ['1,3 960-1080 Sports Centre Hall 1'],
        ),
        (['Monday - Thursday: 17h30-19h00'], ['1,2,3,4 1050-1140']),
        (['Tuesday:17h00-19h00'], ['2 1020-1140']),
        (['Friday: 5-7pm'], ['5 1020-1140']),
        (['Venue: Hall 3', 'Monday: 18:00 – 20:30'], ['1 1080-1230 Hall 3']),
      ]) {
        final times = readPractices(lines);
        expect(_said(times), wanted, reason: '$lines');
        expect(times.whole, isTrue, reason: '$lines');
      }
    });

    test('are left alone when they could mean something else', () {
      for (final line in const [
        'Tuesday: 18h00',
        'Monday: 9h00-22h00',
        'Tuesday: first team, Wednesday: everybody',
      ]) {
        final times = readPractices([line]);
        expect(times.practices, isEmpty, reason: line);
        expect(times.whole, isFalse, reason: line);
      }
    });
  });

  group('the lists', () {
    test('societies keep their group, address and website', () {
      final directory = _societies();
      expect(
        [for (final group in directory.groups) (group.name, group.kind)],
        const [
          ('Academic', ClubKind.academic),
          ('Faith', ClubKind.faith),
          ('National/cultural', ClubKind.culture),
          ('Political', ClubKind.politics),
          ('Special interest', ClubKind.interest),
        ],
      );
      expect(directory.groups.first.about, startsWith('These societies help'));

      Club named(String name) =>
          directory.societies.singleWhere((club) => club.name == name);
      final games = named('Board Gamers of the Green Mile');
      expect(games.email, 'games@societies.example');
      expect('${games.site}', 'https://www.facebook.com/greenmilegamers/');
      expect(named('Quiet Knitters').email, isNull);
      expect(named('Quiet Knitters').fees, isEmpty);
      expect(
        directory.joining.map((part) => part.text).join(),
        contains('Societies Helpdesk'),
      );
      expect(
        directory.starting.map((part) => part.text).join(),
        contains('31 March'),
      );
    });

    test('a page without the tables is an error and not an empty list', () {
      const shell =
          '<main><article class="node--view-mode-full"><p>Moved.</p>'
          '</article></main>';
      expect(() => _societies(shell), throwsFormatException);
      expect(() => _sports(shell), throwsFormatException);
      expect(
        () => parseAgencies(_reply(shell, agenciesSource.uri)),
        throwsFormatException,
      );
      expect(
        () => parsePracticeTimes(_reply(shell, sportTimesSource.uri)),
        throwsFormatException,
      );
      expect(
        () => parseCoordinators(_reply(shell, coordinatorsSource.uri)),
        throwsFormatException,
      );
    });

    test('ways to join one sport are one club with its own page', () {
      final clubs = {for (final club in _sports().clubs) club.name: club};
      expect(clubs.keys, isNot(contains('Tennis Social')));
      expect(
        [
          for (final fee in clubs['Tennis']!.fees)
            (fee.name, fee.code, fee.amount),
        ],
        const [
          ('Tennis', 'TNS', 'R1\u00a0910'),
          ('Tennis Social', 'TNS SOC', 'R560'),
        ],
      );
      expect('${clubs['Tennis']!.page}', 'https://sport.uct.ac.za/tennis');
      expect(clubs['Tennis']!.setting, 'Individual sports');
      expect(clubs['Yachting']!.page?.path, '/yacht');
      expect(clubs['Ultimate Frisbee']!.page?.path, '/ultimate');
      expect(clubs['Rugby']!.page?.path, '/uct-ikey-tigers-rugby-club');
      // On the list and without a page. The code is still to be decided.
      expect(clubs['Judo']!.page, isNull);
      expect(clubs['Judo']!.fees.single.code, '');
    });

    test('coordinators, the notice and the way to PeopleSoft', () {
      final people = parseCoordinators(
        _reply(coordinatorsPage(), coordinatorsSource.uri),
      );
      final archery = _sports().clubs.first;
      final person = coordinatorOf(archery, people)!;
      expect(person.name, 'Thandi Example');
      expect(person.role, 'Sports Coordinator');
      expect('${person.email}', 'mailto:thandi@sport.example');
      expect(person.office, 'Sports Centre Room 1.01');

      final closed = parseSportNotices(
        _reply(sportNewsPage(), sportNoticesSource.uri),
      );
      expect(closed.single.closed, isTrue);
      expect(closed.single.text, startsWith('Online sign-up'));
      expect(
        parseSportNotices(
          _reply(sportNewsPage(closed: false), sportNoticesSource.uri),
        ),
        isEmpty,
      );

      final steps = parseSignUp(_reply(signUpPage(), signUpSource.uri));
      expect('${steps.address}', 'https://studentsonline.uct.ac.za');
    });
  });

  group('a club’s own page', () {
    test('gives its text, times, address, links and price', () {
      final page = _club(archeryPage());
      expect(_said(page.times), [
        // The hall stands on a line of its own there. It comes from the table.
        '1 960-1080 (Coached)',
        '3 960-1080 (Coached)',
      ]);
      expect(page.contacts.first.link.path, 'archery@uct.ac.za');
      expect(page.contacts.last.label, 'Club chairperson');
      expect(page.links.single.host, 'www.instagram.com');
      expect(page.photos.single.path, endsWith('archery-hall.png'));
      expect(page.amounts, [61000]);
      expect([
        for (final part in page.sections) part.heading,
      ], containsAll(['Practices', 'Membership', 'Includes']));
    });

    test('an empty one is an error', () {
      expect(
        () => _club(
          '<main><article class="node--view-mode-full"><p>Soon</p></article>'
          '</main>',
        ),
        throwsFormatException,
      );
    });
  });

  group('who is right about the times', () {
    final clubs = {for (final club in _sports().clubs) club.name: club};
    ClubTimes times(String name, [ClubPage? page]) =>
        ClubTimes.of(page: page, listed: listedTimesOf(clubs[name]!, _times()));

    test('the club itself, and equal practices are one line', () {
      final archery = times('Archery', _club(archeryPage()));
      expect(archery.fromClub, isTrue);
      expect(archery.differ, isFalse);
      expect(archery.practices.single.weekdays, [1, 3]);
      expect(archery.practices.single.place, 'Sports Centre Hall 1');

      final tennis = times('Tennis', _club(tennisPage()));
      expect(tennis.differ, isTrue);
      expect(tennis.practices.map((p) => p.weekdays), [
        [2],
        [5],
      ]);
    });

    test('UCT Sport’s table when the club says nothing', () {
      final chess = times('Chess', _club(chessPage()));
      expect(chess.fromClub, isFalse);
      expect(chess.practices.single.hours, (from: 1080, to: 1200));
      expect(times('Judo').practices, isEmpty);
      expect(times('Judo').listed, isEmpty);
      expect(yearOfTimes(_times()), 2024);
      expect(yearOfTimes(const []), isNull);
    });

    test('another price is named, an agreeing one is not', () {
      expect(otherPrices(clubs['Archery']!, _club(archeryPage())), isNull);
      expect(otherPrices(clubs['Tennis']!, _club(tennisPage())), [200000]);
      expect(otherPrices(clubs['Judo']!, null), isNull);
    });
  });

  group('the directory', () {
    final directory = _directory();
    List<String> find(String query, {ClubGroup? group}) => [
      for (final club in directory.find(query, group: group)) club.name,
    ];

    test('has everybody from A to Z, without counting "UCT"', () {
      expect(directory.clubs, hasLength(31));
      expect(directory.groups.first.kind, ClubKind.sport);
      expect(directory.groups.last.kind, ClubKind.agency);
      final names = [for (final club in directory.clubs) sortName(club)];
      expect(names, [...names]..sort());
    });

    test('finds by name, code, address and other words for it', () {
      expect(find('tennis'), ['Tennis', 'Table Tennis']);
      expect(find('ULT'), ['Ultimate Frisbee']);
      expect(find('sailing'), ['Yachting']);
      expect(find('hiking'), ['Mountain & Ski']);
      expect(find('evening choir'), ['UCT Evening Choir']);
      expect(find('dance'), isEmpty);
      expect(find('singing'), ['UCT Evening Choir']);
      expect(find('ssaafmp'), hasLength(1));
      expect(find('religion'), hasLength(3));
      expect(find('zebra'), isEmpty);
    });

    test('keeps to the chosen group', () {
      final faith = directory.groups.singleWhere(
        (group) => group.kind == ClubKind.faith,
      );
      expect(find('', group: faith), hasLength(directory.count(faith)));
      expect(find('tennis', group: faith), isEmpty);
    });
  });

  test('prices are written as in South Africa', () {
    expect(amountsIn('R1 500,00 or R3750.00, R600'), [150000, 375000, 60000]);
    expect(randWords(150000), 'R1\u00a0500');
    expect(randWords(60050), 'R600.50');
  });

  test('every club’s page and picture has a place of its own', () {
    final clubs = [
      for (final club in _sports().clubs)
        if (club.page != null) club,
    ];
    expect({
      for (final club in clubs) clubPageSource(club).id,
    }, hasLength(clubs.length));
    for (final source in clubSources) {
      expect(source.uri.scheme, 'https');
      expect(source.uri.host, endsWith('uct.ac.za'));
    }
  });

  test('only a real picture is one', () {
    ClubPicture read(List<int> bytes) => parseClubPicture(
      LiveReply(
        bytes: Uint8List.fromList(bytes),
        address: Uri.parse('https://sport.uct.ac.za/a.png'),
        checkedAt: clubsNow,
      ),
    );
    expect(
      read([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0]).bytes,
      isNotEmpty,
    );
    expect(() => read('<html>'.codeUnits), throwsFormatException);
  });

  group('followed clubs', () {
    late SharedPreferences preferences;
    late StudentPortal portal;
    late PersonalCalendar personal;

    Future<FollowedClubs> open(Map<String, Object> saved) async {
      SharedPreferences.setMockInitialValues(saved);
      preferences = await SharedPreferences.getInstance();
      portal = StudentPortal(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      );
      personal = PersonalCalendar(preferences, portal);
      final followed = FollowedClubs(preferences, personal);
      addTearDown(() {
        followed.dispose();
        personal.dispose();
        portal.dispose();
      });
      return followed;
    }

    test('stay apart for each account', () async {
      final another = PersonalCalendar.spaceOf('example student');
      final followed = await open({
        FollowedClubs.keyOf(another): ['society.example'],
      });
      expect(followed.ids, isEmpty);
      await followed.set('sport.chess', followed: true);
      await followed.set('sport.tennis', followed: true);
      expect(followed.ids, ['sport.chess', 'sport.tennis']);
      await followed.set('sport.chess', followed: false);

      expect(await followed.find(), ['followed clubs']);
      expect(await followed.find('example student'), ['followed clubs']);
      await followed.delete('example student');
      expect(await followed.find('example student'), isEmpty);
      expect(followed.ids, ['sport.tennis']);
      await followed.delete();
      expect(followed.ids, isEmpty);
      expect(await followed.find(), isEmpty);
    });

    test('change with whoever uses Ridge', () async {
      final followed = await open({
        'personal.space': 'example',
        FollowedClubs.keyOf('example'): ['society.example'],
        FollowedClubs.keyOf(PersonalCalendar.visitor): ['sport.chess'],
      });
      expect(followed.ids, ['society.example']);
      personal.signedOut();
      expect(followed.ids, ['sport.chess']);
    });
  });
}
