import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/clubs/club_models.dart';
import 'package:ridge/data/clubs/club_sources.dart';
import 'package:ridge/features/clubs/club_details_page.dart';
import 'package:ridge/features/clubs/club_look.dart';
import 'package:ridge/features/clubs/club_tile.dart';
import 'package:ridge/features/clubs/club_times_card.dart';
import 'package:ridge/features/clubs/clubs_page.dart';
import 'package:ridge/features/search/campus_destinations.dart';

import 'gallery/campus_fixture.dart';
import 'gallery/gallery.dart';
import 'support/campus_info_fixtures.dart' show StoppedClock;
import 'support/clubs_fixtures.dart';

Widget _at(Widget page) =>
    ClockScope(clock: StoppedClock(clubsNow), child: page);

Future<CampusStore> _store(
  WidgetTester tester, {
  Map<String, http.Response Function()> instead = const {},
}) async {
  final store = (await tester.runAsync(() async {
    final store = await campusStore(live: clubsLive(instead: instead));
    await readClubs(store.live);
    return store;
  }))!;
  addTearDown(store.dispose);
  return store;
}

/// The club called [name], with its own page read when there is one.
Future<Club> _club(WidgetTester tester, CampusStore store, String name) async {
  final club = [
    ...store.live.sports.value.valueOrNull!.clubs,
    ...store.live.societies.value.valueOrNull!.societies,
  ].singleWhere((club) => club.name == name);
  if (club.page != null) {
    await tester.runAsync(() => store.live.feed(clubPageSource(club)).open());
  }
  return club;
}

List<String> _tiles(WidgetTester tester) => [
  for (final tile in tester.widgetList<ClubTile>(find.byType(ClubTile)))
    tile.club.name,
];

void main() {
  setUpAll(loadGalleryFonts);

  testWidgets('the list can be filtered, searched and opened', (tester) async {
    final handle = tester.ensureSemantics();
    final store = await _store(tester);
    await pumpGallery(tester, _at(ClubsPage(store: store)));
    expect(_tiles(tester).first, 'Archery');

    await tester.tap(find.bySemanticsLabel('Faith, 3').hitTestable());
    await tester.pumpAndSettle();
    expect(_tiles(tester), [
      'Harbour Church on Campus',
      'Lantern Interfaith Circle',
      'Muslim Student Readers',
    ]);

    await tester.enterText(find.byType(EditableText), 'tennis');
    await tester.pumpAndSettle();
    expect(find.text('Not in this group'), findsOneWidget);
    await tester.tap(find.text('Search all groups'));
    await tester.pumpAndSettle();
    expect(_tiles(tester), ['Tennis', 'Table Tennis']);

    await tester.tap(find.text('Tennis'));
    await tester.pumpAndSettle();
    expect(find.byType(ClubDetailsPage), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a followed club stays at the top of the list', (tester) async {
    final store = await _store(tester);
    final club = await _club(tester, store, 'Yachting');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
    expect(store.followedClubs.ids, [club.id]);

    await tester.pumpWidget(const SizedBox());
    await pumpGallery(tester, _at(ClubsPage(store: store)));
    expect(_tiles(tester).first, 'Yachting');
  });

  testWidgets('while sign-up is closed the page leads to the place UCT names', (
    tester,
  ) async {
    final store = await _store(tester);
    final club = await _club(tester, store, 'Archery');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    expect(find.text('Online subscriptions are closed'), findsOneWidget);
    expect(find.text('Sports Centre on the map'), findsOneWidget);
    expect(find.text('Sign up on PeopleSoft'), findsNothing);
    expect(find.text('R610'), findsOneWidget);
    expect(find.text('PeopleSoft code ARC'), findsOneWidget);
  });

  testWidgets('PeopleSoft is there again once sign-up is open', (tester) async {
    final store = await _store(
      tester,
      instead: {
        '${sportNoticesSource.uri}': () =>
            http.Response(sportNewsPage(closed: false), 200),
      },
    );
    final club = await _club(tester, store, 'Archery');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    expect(find.text('Sign up on PeopleSoft'), findsOneWidget);
    expect(find.text('Sports Centre on the map'), findsNothing);
  });

  testWidgets('a practice goes into the student’s calendar every week', (
    tester,
  ) async {
    final store = await _store(tester);
    final club = await _club(tester, store, 'Archery');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    await tester.tap(
      find.bySemanticsLabel('Add Monday and Wednesday to my calendar'),
    );
    await tester.pumpAndSettle();
    expect(store.personal.entries, isEmpty);
    await tester.tap(find.textContaining(RegExp(r'^Add all \d+$')));
    await tester.pumpAndSettle();

    final entry = store.personal.entries.single;
    expect(entry.title, 'Archery');
    // Tuesday 9 March, so the next one is on Wednesday.
    expect(entry.day, DateTime.utc(2027, 3, 10));
    expect((entry.from, entry.to), (960, 1080));
    expect(entry.place, 'Sports Centre Hall 1');
    expect(entry.repeat!.weekdays, {1, 3});
  });

  testWidgets('old times and other prices say so where they stand', (
    tester,
  ) async {
    final store = await _store(tester);
    await pumpGallery(
      tester,
      _at(
        ClubDetailsPage(
          store: store,
          club: await _club(tester, store, 'Fencing'),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(ClubTimesCard),
        matching: find.text(
          'UCT Sport’s list is from 2024. Ask the club first.',
        ),
      ),
      findsOneWidget,
    );

    await pumpGallery(
      tester,
      _at(
        ClubDetailsPage(
          store: store,
          club: await _club(tester, store, 'Tennis'),
        ),
      ),
    );
    expect(
      find.text(
        'The club’s own page says R2\u00a0000. Ask the club before you pay.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('UCT Sport’s list has other times. Ask the club first.'),
      findsOneWidget,
    );
  });

  testWidgets('many teams start with a few', (tester) async {
    final store = await _store(tester);
    final club = await _club(tester, store, 'Hockey');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    expect(find.text('Fourth team'), findsOneWidget);
    expect(find.text('Beginners'), findsNothing);
    await tester.ensureVisible(find.text('Show all 6'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show all 6'));
    await tester.pumpAndSettle();
    expect(find.text('Beginners'), findsOneWidget);
  });

  testWidgets('old times stay old when the club’s own cannot be read', (
    tester,
  ) async {
    final store = await _store(
      tester,
      instead: {
        '/fencing': () => http.Response(
          '<main><article class="node--view-mode-full"><h2>Overview</h2>'
          '<p>Fencing for everybody.</p><h2>Times</h2>'
          '<p>Tuesday: from 18h00 until late</p></article></main>',
          200,
        ),
      },
    );
    final club = await _club(tester, store, 'Fencing');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    expect(
      find.text(
        'UCT Sport’s list is from 2024. The club gives its own times below.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a visitor writes with the phone’s own mail app', (tester) async {
    final opened = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        opened.add((call.arguments as Map)['url']);
        return true;
      },
    );
    final store = await _store(tester);
    final club = await _club(tester, store, 'UCT Evening Choir');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    // The address is there to read, and once.
    expect(find.textContaining('societies.example'), findsOneWidget);
    await tester.tap(find.text('Write to them'));
    await tester.pumpAndSettle();
    expect(opened, ['mailto:choir@societies.example']);
  });

  testWidgets('a student whose mailbox is not connected does so too', (
    tester,
  ) async {
    final opened = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        opened.add((call.arguments as Map)['url']);
        return true;
      },
    );
    final store = await _store(tester);
    store.studentPortal.authenticated = true;
    final club = await _club(tester, store, 'UCT Evening Choir');
    await pumpGallery(tester, _at(ClubDetailsPage(store: store, club: club)));
    await tester.tap(find.text('Write to them'));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(opened, ['mailto:choir@societies.example']);
  });

  testWidgets('without one of the lists nothing is said to be missing at UCT', (
    tester,
  ) async {
    final store = await _store(
      tester,
      instead: {
        '${societiesSource.uri}': () => throw http.ClientException('offline'),
      },
    );
    await pumpGallery(tester, _at(ClubsPage(store: store, query: 'choir')));
    expect(find.text('UCT lists no club by that name'), findsNothing);
    expect(find.text('Nothing found yet'), findsOneWidget);
    expect(find.text('Couldn’t load societies'), findsOneWidget);
  });

  testWidgets('Ridge’s search leads to the club that was typed', (
    tester,
  ) async {
    final store = await _store(tester);
    List<String> found(String query) => [
      for (final (_, page) in searchDestinations(store, query)) page.title,
    ];
    for (final word in [
      'club',
      'clubs',
      'societies',
      'society',
      'soccer',
      'rugby',
      'choir',
    ]) {
      expect(found(word), contains('Clubs and societies'), reason: word);
    }
    late BuildContext context;
    await pumpGallery(
      tester,
      _at(
        Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox();
          },
        ),
      ),
    );
    final (_, page) = searchDestinations(
      store,
      'rugby',
    ).firstWhere((found) => found.$2.title == 'Clubs and societies');
    page.open(context);
    await tester.pumpAndSettle();
    expect(_tiles(tester), ['Rugby']);
  });

  test('a sign of faith only where the name says it plainly', () {
    Club club(String name, ClubKind kind) =>
        Club(id: name, name: name, group: ClubGroup('Any', kind));
    expect(
      clubGlyph(club('Harbour Church on Campus', ClubKind.faith)),
      PhosphorIconsDuotone.church,
    );
    for (final (name, kind) in const [
      ('Lantern Interfaith Circle', ClubKind.faith),
      ('Fellowship of the Hill', ClubKind.faith),
      ('Lake Region Society', ClubKind.culture),
      ('Radio Free Forum', ClubKind.politics),
    ]) {
      expect(clubGlyph(club(name, kind)), isNull, reason: name);
    }
    expect(clubLetter(club('The UCT Lantern Circle', ClubKind.faith)), 'L');
  });
}
