import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/campus_info/campus_today.dart';
import 'package:ridge/data/live/live_data.dart';
import 'package:ridge/data/live/live_storage.dart';
import 'package:ridge/features/campus_info/campus_info_page.dart';
import 'package:ridge/features/hub/hub_page.dart';
import 'package:ridge/features/hub/hub_services.dart';
import 'package:ridge/features/services/service_navigation.dart';
import 'package:ridge/features/practical/practical_page.dart';
import 'package:ridge/features/student_card/student_card_page.dart';
import 'package:ridge/features/study/study_planner_page.dart';
import 'package:ridge/features/today/pins/pin_face.dart';
import 'package:ridge/features/today/pins/today_shelf.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart';
import 'gallery.dart';

/// The names UCT publishes, with invented IDs where Ridge does not rely on one.
const _catalogue = [
  ('34909', 'UCT Libraries', ''),
  ('34911', 'UCT email', ''),
  ('50688', 'Careers Service', 'https://example.test/careers'),
  ('71064', 'Amathuba', ''),
  ('79608', 'FAQ: Student Financial Aid', ''),
  ('900001', 'Career Guide', 'https://example.test/guide'),
  ('3601', 'UCT Radio', 'https://example.test/radio'),
  ('71130', 'Clubs', 'https://example.test/clubs'),
  ('900002', 'Societies', 'https://example.test/societies'),
  ('82666', 'UCT Writing Centre', ''),
  ('900003', 'UCT Chatbot', 'https://wa.me/27000000000'),
  ('76762', 'Quick polls', ''),
  ('25830', 'OIC Case Reporting', ''),
  ('59214', 'Resource Booker', 'https://example.test/book'),
  ('4119', 'UCT news', ''),
  ('79981', 'Course Results', ''),
  ('900004', 'PG Events', 'https://example.test/pg'),
  ('900005', 'Phepha Apha-eFHS', 'https://example.test/phepha'),
  ('900006', 'Student Card', ''),
  ('71132', 'Fee Account', ''),
  ('3817', 'Timetables', ''),
  ('900007', 'Student Wellness', ''),
  ('3609', 'Welcome', ''),
];

Future<CampusStore> hubStore({
  List<String>? pins,
  bool catalogue = true,
  bool visitor = false,
  void Function(Uri)? onRequest,
  LiveData? live,
}) async {
  SharedPreferences.setMockInitialValues({
    'hubPins': ?pins,
    // A student whose session is not open right now.
    if (!visitor) 'personal.space': 'example',
  });
  final offline = MockClient((request) async {
    onRequest?.call(request.url);
    return http.Response('', 503);
  });
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    client: offline,
    portal: StudentPortal(client: offline, cookieReader: () async => ''),
    live: live ?? LiveData(client: offline, storage: LiveStorage.memory()),
  );
  if (catalogue) {
    store.content
      ..features = [
        for (final (id, title, action) in _catalogue)
          UctFeature.fromJson({
            'code': id,
            'desc': title,
            'menuRefCode': 'TILE',
            'action': action,
            if (id == '4119')
              'feeds': [
                {'desc': 'News', 'url': 'https://example.test/feed'},
              ],
          }),
      ]
      ..guides = {
        for (final id in ['82666', '25830', '900006', '900007', '3609'])
          id: [
            GuideItem.fromJson({'itemNo': '1', 'desc': 'Guide'}, menuId: id),
          ],
      };
  }
  return store;
}

Widget hub(CampusStore store, [ScrollController? controller]) => Scaffold(
  body: HubPage(
    store: store,
    scrollController: controller ?? ScrollController(),
    onShuttle: () {},
    onSafety: () {},
  ),
);

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('hub', (tester, brightness, look) async {
    final store = await hubStore();
    final scroll = ScrollController();
    await pumpGallery(tester, hub(store, scroll), brightness: brightness);
    await shoot(tester, 'hub-top-$look');
    scroll.jumpTo(430);
    await tester.pumpAndSettle();
    await shoot(tester, 'hub-middle-$look');
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await shoot(tester, 'hub-end-$look');
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  galleryTest('hub pinning', (tester, brightness, look) async {
    final store = await hubStore();
    await pumpGallery(tester, hub(store), brightness: brightness);
    await tester.longPress(find.text('Exams'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shoot(tester, 'hub-pinned-$look');
    expect(find.text('Pinned to Home'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Pin services to Home'));
    await tester.pumpAndSettle();
    await shoot(tester, 'hub-pin-sheet-$look');
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  galleryTest('hub without a catalogue', (tester, brightness, look) async {
    final store = await hubStore(catalogue: false);
    await pumpGallery(tester, hub(store), brightness: brightness);
    await shoot(tester, 'hub-empty-$look');
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  group('on every screen', () {
    late CampusStore store;
    setUp(() async => store = await hubStore());

    galleryDeviceTest('hub', () => hub(store));
    group('for a visitor', () {
      setUp(() async => store = await hubStore(visitor: true));
      galleryDeviceTest('hub-visitor', () => hub(store));
    });
    testWidgets('only a visitor is told what needs UCT', (tester) async {
      final student = await hubStore();
      await pumpGallery(tester, hub(student));
      expect(find.text('UCT sign-in'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      student.dispose();

      final visitor = await hubStore(visitor: true);
      await pumpGallery(tester, hub(visitor));
      // Exams, Course results, Fee account, Quick polls and Student card.
      expect(find.text('UCT sign-in', skipOffstage: false), findsNWidgets(5));
      await tester.pumpWidget(const SizedBox());
      visitor.dispose();
      debugDisableShadows = true;
    });

    testWidgets('How do I opens for a visitor and holds New to UCT', (
      tester,
    ) async {
      final visitor = await hubStore(
        visitor: true,
        pins: ['welcome', 'Jammie'],
      );
      await pumpGallery(tester, hub(visitor));
      // No row. The pin that was saved is on Today and still leads there.
      expect(find.text('New to UCT', skipOffstage: false), findsNothing);
      expect(
        [
          for (final pin in TodayShelf.of(visitor).pins)
            PinFaces(visitor, campusInfoNow).of(pin)?.title,
        ],
        ['New to UCT', 'Jammie'],
      );
      await tester.ensureVisible(find.text('How do I'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('How do I'));
      await tester.pumpAndSettle();
      expect(find.byType(PracticalPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      visitor.dispose();
      debugDisableShadows = true;
    });

    testWidgets('UCT is asked about today only when the Hub is looked at', (
      tester,
    ) async {
      final asked = <Uri>[];
      final fresh = await hubStore(onRequest: asked.add);
      Widget tab({required bool selected}) =>
          TickerMode(enabled: selected, child: hub(fresh));
      await pumpGallery(tester, tab(selected: false));
      expect(asked, isEmpty);

      await pumpGallery(tester, tab(selected: true));
      expect(asked, isNotEmpty);
      // Nothing came back, so the door says what is behind it and no more.
      expect(find.text('Library hours, events and dates'), findsOneWidget);
      await tester.tap(find.text('What’s on'));
      await tester.pumpAndSettle();
      expect(find.byType(CampusInfoPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      fresh.dispose();
      debugDisableShadows = true;
    });

    testWidgets('What’s on says what is true today', (tester) async {
      final live = campusInfoLive();
      await tester.runAsync(() => readCampusInfo(live));
      final line = live.campusLine(campusInfoNow)!.text;
      final today = await hubStore(live: live);
      final clock = StoppedClock(campusInfoNow);
      await pumpGallery(tester, ClockScope(clock: clock, child: hub(today)));
      expect(find.text(line), findsOneWidget);
      expect(find.text('Library hours, events and dates'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      today.dispose();
      clock.dispose();
      debugDisableShadows = true;
    });

    testWidgets('one Student card, and it opens the card', (tester) async {
      await pumpGallery(tester, hub(store));
      final row = find.text('Student card', skipOffstage: false);
      expect(row, findsOneWidget);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(StudentCardPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      debugDisableShadows = true;
    });

    testWidgets('the study planner opens for a visitor', (tester) async {
      final visitor = await hubStore(visitor: true);
      await pumpGallery(tester, hub(visitor));
      await tester.ensureVisible(find.text('Study planner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study planner'));
      await tester.pumpAndSettle();
      expect(find.byType(StudyPlannerPage), findsOneWidget);
      expect(find.text('Sign in with UCT'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      visitor.dispose();
      debugDisableShadows = true;
    });

    test(
      'an empty catalogue leaves every service with an official page',
      () async {
        final empty = await hubStore(visitor: true, catalogue: false);
        expect(
          [
            for (final service in hubServices)
              if (!service.available(empty.content)) service.id,
          ],
          ['polls', 'chatbot', 'welcome'],
        );
        empty.dispose();
      },
    );

    test('a pin for Clubs or for Societies still leads there', () async {
      for (final (pins, now) in const [
        (['Mail', 'clubs'], ['Mail', 'clubs']),
        (['societies', 'Mail'], ['clubs', 'Mail']),
        (['Mail', 'societies', 'fees', 'clubs'], ['Mail', 'clubs', 'fees']),
      ]) {
        final saved = await hubStore(pins: pins);
        expect(
          [for (final pin in TodayShelf.of(saved).pins) pin.id],
          // They had it as a tile on Home.
          [...now, 'card'],
        );
        final service = hubService(saved.content, 'clubs')!;
        expect(service.screen, HubScreen.clubs);
        expect(service.external(saved.content), isFalse);
        saved.dispose();
      }
    });

    test('UCT’s two entries for clubs and societies are one', () async {
      final store = await hubStore();
      final both = [
        for (final feature in store.content.features)
          if (isClubsFeature(feature)) feature,
      ];
      expect([for (final f in both) f.title], ['Clubs', 'Societies']);
      expect(
        both.any((feature) => featureLeaves(store.content, feature)),
        isFalse,
      );
      expect([
        for (final service in otherServices(store.content)) service.title,
      ], isNot(anyOf(contains('Clubs'), contains('Societies'))));
      store.dispose();
    });

    testWidgets('every service can be pinned to Home', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpGallery(tester, hub(store));
      final shelf = TodayShelf.of(store);
      const exams = TodayPin.page('exams');
      expect(shelf.contains(exams), isFalse);

      // Holding it, and the way back.
      await tester.longPress(find.text('Exams'));
      await tester.pumpAndSettle();
      expect(shelf.pins.last, exams);
      expect(find.byType(HubPage), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(shelf.contains(exams), isFalse);
      expect(shelf.isOwn, isFalse);

      // A screen reader hears that it can.
      for (final service in hubServices) {
        if (service.group == null || !service.listed) continue;
        if (!service.available(store.content)) continue;
        final name = find.text(service.title, skipOffstage: false);
        await tester.ensureVisible(name);
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(name),
          isSemantics(
            customActions: [
              CustomSemanticsAction(
                label: shelf.contains(TodayPin.page(service.id))
                    ? 'Remove from Home'
                    : 'Pin to Home',
              ),
            ],
          ),
          reason: service.title,
        );
      }
      handle.dispose();
      await tester.pumpWidget(const SizedBox());
      debugDisableShadows = true;
    });

    tearDown(() => store.dispose());
  });
}
