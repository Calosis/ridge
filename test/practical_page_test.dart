import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/practical/parking_area_notes.dart';
import 'package:ridge/features/practical/parking_page.dart';
import 'package:ridge/features/practical/practical_page.dart';
import 'package:ridge/features/practical/practical_topics.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/campus_fixture.dart';
import 'gallery/gallery.dart';
import 'support/practical_fixtures.dart';
import 'support/spoken.dart';

void main() {
  setUpAll(loadGalleryFonts);

  late List<Uri> asked;
  setUp(() => asked = []);

  Future<CampusStore> show(
    WidgetTester tester,
    Widget Function(CampusStore store) page, {
    Map<OfficialPage, String>? pages,
  }) async {
    final store = await campusStore(
      live: practicalLive(asked: asked, pages: pages),
    );
    final clock = CampusClock()..value = practicalNow;
    addTearDown(() {
      clock.dispose();
      store.dispose();
    });
    await pumpGallery(
      tester,
      ClockScope(clock: clock, child: page(store)),
      // Tall enough that nothing has to be scrolled to.
      size: const Size(412, 4000),
    );
    return store;
  }

  Widget Function(CampusStore) topic(String id) =>
      (store) => practicalTopicPage(store, practicalTopic(id)!);

  testWidgets('the list asks UCT for nothing until a guide is opened', (
    tester,
  ) async {
    await show(tester, (store) => PracticalPage(store: store));
    expect(asked, isEmpty);
    for (final topic in practicalTopics) {
      expect(find.text(topic.title), findsOneWidget);
    }
    await tester.tap(find.text('Get to campus'));
    await tester.pumpAndSettle();
    expect(asked, [OfficialPage.transport.uri]);
    expect(find.text('Carpooling'), findsOneWidget);
  });

  testWidgets('every guide shows what it names, with its source and age', (
    tester,
  ) async {
    for (final topic in practicalTopics) {
      await show(tester, (store) => practicalTopicPage(store, topic));
      expect(tester.takeException(), isNull, reason: topic.id);
      // Once for each office behind it, at the end.
      expect(
        find.textContaining(', updated 10:20'),
        findsNWidgets(
          {
            for (final part in topic.parts)
              if (!topic.choose || part.officeOnly || part == topic.parts.first)
                part.source.page.publisher,
            if (topic.parts.isEmpty) 'parking',
          }.length,
        ),
        reason: topic.id,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the door names guides that exist', (tester) async {
    final titles = practicalTopics.map((topic) => topic.title);
    expect(titles, containsAll(practicalDoorTopics));
    expect(practicalTopics.map((topic) => topic.id).toSet(), hasLength(14));
    for (final id in practicalTopics.expand((topic) => topic.also)) {
      expect(practicalTopic(id), isNotNull, reason: id);
    }
  });

  testWidgets('one kind of device is asked for at a time', (tester) async {
    await show(tester, topic('wifi'));
    expect(asked, [OfficialPage.wifiAndroid.uri]);
    await tester.tap(find.text('Laptop'));
    await tester.pumpAndSettle();
    expect(asked, [OfficialPage.wifiAndroid.uri, OfficialPage.wifiLaptop.uri]);
  });

  testWidgets('steps are followed one by one, and any can be gone back to', (
    tester,
  ) async {
    await show(tester, topic('wifi'));
    Finder at(int step) =>
        find.bySemanticsLabel('Step $step of 4, this is where you are');

    expect(at(1), findsOneWidget);
    await tester.tap(find.text('Next step'));
    await tester.pumpAndSettle();
    expect(at(2), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Step 1 of 4, done')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Step 4 of 4, go to it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All done'));
    await tester.pumpAndSettle();
    expect(find.text('Next step'), findsNothing);

    await tester.tap(find.text('Start again'));
    await tester.pumpAndSettle();
    expect(at(1), findsOneWidget);
  });

  testWidgets('the password guide asks what happened before it explains', (
    tester,
  ) async {
    await show(tester, topic('password'));
    expect(find.text('Reset a forgotten password'), findsNothing);
    await tester.tap(find.text('You have forgotten your password.'));
    await tester.pumpAndSettle();
    expect(find.text('Reset a forgotten password'), findsOneWidget);
    expect(find.text('You want to change your password.'), findsNothing);

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('You want to change your password.'), findsOneWidget);
    expect(find.text('Reset a forgotten password'), findsNothing);
  });

  testWidgets('a replacement card shows its price where there is one', (
    tester,
  ) async {
    await show(tester, topic('card'));
    expect(find.text('R145'), findsOneWidget);
    expect(find.text('Free'), findsNWidgets(2));
    expect(find.text('021 555 0199'), findsOneWidget);
    expect(find.text('Student card'), findsNothing);
  });

  testWidgets('a number to call is not read as part of the text beside it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, topic('card'));
    expectApart(tester, buttons: ['Call\n021 555 0199']);
    semantics.dispose();
  });

  testWidgets('proof of registration comes with the office and its hours', (
    tester,
  ) async {
    await show(tester, topic('registered'));
    expect(find.text('What does the office do?'), findsNothing);
    expect(find.text('Student Records Office'), findsOneWidget);
    expect(find.text('Thursdays'), findsOneWidget);
    expect(find.text('09:45 to 16:15'), findsOneWidget);
  });

  testWidgets('bank details are left to UCT’s own page', (tester) async {
    await show(tester, topic('fees'));
    expect(find.textContaining('888'), findsNothing);
    expect(find.text('Get the bank details from UCT'), findsOneWidget);
    expect(find.text('Open UCT’s page'), findsOneWidget);
    // From the page of the office, which is not one of the choices.
    expect(find.textContaining('Weekdays 09:15 to 15:15'), findsOneWidget);
    expect(find.text('Fees Office'), findsOneWidget);
    expect(find.textContaining(', updated 10:20'), findsOneWidget);
  });

  testWidgets('what has to be typed is shown exactly and leads nowhere', (
    tester,
  ) async {
    await show(
      tester,
      topic('wifi'),
      pages: {
        OfficialPage.wifiAndroid: uctTemplate(
          '<h4>Step 1: Set up your eduroam connection</h4><ol>'
          '<li>Log in with username@wf.example.ac.za and your UCT network '
          'password.</li><li>Join the network eduroam.</li></ol><p>That is all there is to '
          'it, on every campus and in every residence of the university.</p>',
        ),
      },
    );
    final facts = tester.widget<RidgeFacts>(find.byType(RidgeFacts)).facts;
    expect(
      {for (final fact in facts) fact.label: fact.value},
      {
        'Network': 'eduroam',
        'Password': 'UCT network password',
        'Username': 'username@wf.example.ac.za',
      },
    );
    // An address to type is not an address to write to.
    expect(facts.every((fact) => fact.onTap == null), isTrue);
  });

  testWidgets('the number of another office is not given as the answer', (
    tester,
  ) async {
    await show(tester, topic('courses'));
    for (final facts in tester.widgetList<RidgeFacts>(
      find.byType(RidgeFacts),
    )) {
      expect(facts.facts.map((fact) => fact.label), isNot(contains('Call')));
    }
  });

  testWidgets('the rest of a guide opens where it stands', (tester) async {
    await show(tester, topic('transport'));
    expect(find.textContaining('City buses stop'), findsOneWidget);
    expect(find.textContaining('The car needs a disc.'), findsNothing);
    await tester.tap(find.text('Carpooling'));
    await tester.pumpAndSettle();
    expect(find.textContaining('The car needs a disc.'), findsOneWidget);
  });

  testWidgets('parking shows each kind of driver their own discs', (
    tester,
  ) async {
    await show(tester, (store) => ParkingGuidePage(store: store));
    expect(find.text('Blue parking disc'), findsOneWidget);
    expect(find.text('Yellow parking disc'), findsNothing);
    expect(
      find.text('First-year students may not park a car on the grounds.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('doesn’t say what a disc costs'),
      findsOneWidget,
    );

    await tester.tap(find.text('Staff'));
    await tester.pumpAndSettle();
    expect(find.text('Blue parking disc'), findsNothing);
    expect(find.text('Yellow parking disc'), findsOneWidget);
    expect(find.textContaining('First-year students'), findsNothing);
    expect(find.text('Parking areas on the map'), findsOneWidget);

    // Nobody has a use for the rules of somebody else.
    expect(find.text('Traffic rules for staff'), findsOneWidget);
    await tester.tap(find.text('Visitors'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Traffic rules for'), findsNothing);
  });

  testWidgets('parking without a list of discs shows UCT’s text', (
    tester,
  ) async {
    await show(
      tester,
      (store) => ParkingGuidePage(store: store),
      pages: {
        OfficialPage.parking: parkingPage(
          discs: '<h3>Parking discs</h3><p>Discs are now sold online only.</p>',
        ),
      },
    );
    expect(find.text('Discs are now sold online only.'), findsOneWidget);
    expect(find.text('Students'), findsNothing);
  });

  testWidgets('a page that cannot be read says so and leads to UCT', (
    tester,
  ) async {
    await show(
      tester,
      (store) => ParkingGuidePage(store: store),
      pages: {OfficialPage.parking: uctTemplate('')},
    );
    expect(find.text('Couldn’t load parking rules'), findsOneWidget);
    expect(find.text('Open the official page'), findsOneWidget);
    expect(find.text('Blue parking disc'), findsNothing);
  });

  testWidgets('a guide whose source is down still offers a way on', (
    tester,
  ) async {
    await show(tester, topic('food'), pages: const {});
    expect(find.text('Couldn’t load these instructions'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('an area on the map speaks only when UCT names it', (
    tester,
  ) async {
    Widget notes(CampusStore store, String place) => Scaffold(
      body: ParkingAreaNotes(store: store, place: place),
    );
    await show(tester, (store) => notes(store, 'North Stop Parking'));
    expect(asked, isEmpty);

    await show(tester, (store) => notes(store, 'Parking P88'));
    expect(find.textContaining('P88 carpool parking lot'), findsOneWidget);
    expect(find.textContaining('updated 10:20'), findsOneWidget);
  });
}
