import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/start/start_task.dart';
import 'package:ridge/data/start/start_who.dart';
import 'package:ridge/features/hub/hub_services.dart';
import 'package:ridge/features/profile/sign_out.dart';
import 'package:ridge/features/search/campus_destinations.dart';
import 'package:ridge/features/start/start_now.dart';
import 'package:ridge/features/start/start_page.dart';
import 'package:ridge/features/start/start_tile.dart';
import 'package:ridge/ui/landscape/start/start_climb.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts, pumpGallery;
import 'support/campus_info_fixtures.dart' show StoppedClock;
import 'support/spoken.dart';
import 'support/start_fixtures.dart';

Future<CampusStore> _store(
  WidgetTester tester, {
  StartWho? who,
  Set<StartTask> done = const {},
  Map<OfficialPage, String>? pages,
  bool offline = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final live = startLive(pages: pages, offline: offline);
  final store = CampusStore(preferences, live: live);
  addTearDown(store.dispose);
  await tester.runAsync(() => readStart(live, who ?? scienceFirstYear));
  if (who != null) await store.startList.setWho(2027, who);
  for (final task in done) {
    await store.startList.tick(2027, task, done: true);
  }
  return store;
}

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  DateTime? at,
  bool still = false,
}) async {
  if (still) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  await pumpGallery(
    tester,
    child,
    size: const Size(412, 2000),
    // Over the pages, as in the app, so that a sheet has the same time.
    builder: (_, page) =>
        ClockScope(clock: StoppedClock(at ?? startNow), child: page!),
  );
}

Widget _tile(CampusStore store) => Scaffold(
  body: Align(
    alignment: Alignment.topCenter,
    child: StartTile(store: store),
  ),
);

/// Where the bag is, in things done.
double _bag(WidgetTester tester) => tester
    .widget<TweenAnimationBuilder<double>>(
      find.descendant(
        of: find.byType(StartClimb),
        matching: find.byType(TweenAnimationBuilder<double>),
      ),
    )
    .tween
    .end!;

void main() {
  setUpAll(loadGalleryFonts);

  testWidgets('a student says who they are and gets a list', (tester) async {
    final store = await _store(tester);
    await _show(tester, StartPage(store: store));
    await tester.tap(find.text('Make my list'));
    await tester.pumpAndSettle();
    expect(store.startList.who(2027), isNull, reason: 'nothing chosen yet');

    await tester.tap(find.text('I’m new'));
    await tester.tap(find.text('Science'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make my list'));
    await tester.pumpAndSettle();
    expect(store.startList.who(2027), scienceFirstYear);
    expect(find.text('0 of 8 done'), findsOneWidget);
    expect(find.text('Thursday 4 February'), findsOneWidget);
  });

  testWidgets('ticking moves the bag, the next thing and the count', (
    tester,
  ) async {
    final store = await _store(tester, who: scienceFirstYear);
    await _show(tester, StartPage(store: store));
    expect(_bag(tester), 0);
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(store.startList.done(2027), {StartTask.account});
    expect(_bag(tester), 1);
    expect(find.text('1 of 8 done'), findsOneWidget);
    expect(find.text('Behind you'), findsOneWidget);

    // And back again.
    await tester.tap(find.bySemanticsLabel('Set up your UCT account, done'));
    await tester.pumpAndSettle();
    expect(store.startList.done(2027), isEmpty);
    expect(find.text('Behind you'), findsNothing);
  });

  testWidgets('nothing moves with reduced motion', (tester) async {
    final store = await _store(tester, who: scienceFirstYear);
    await _show(tester, StartPage(store: store), still: true);
    await store.startList.tick(2027, StartTask.account, done: true);
    await tester.pump();
    // Flutter hurries what is left of them, so that nobody sees it.
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_bag(tester), 1);
  });

  testWidgets('a day that depends on the student is given as a range', (
    tester,
  ) async {
    final store = await _store(tester, who: commerceReturning);
    await _show(
      tester,
      StartPage(store: store),
      at: DateTime.utc(2027, 1, 12, 9),
    );
    expect(find.text('11 January to 5 February'), findsOneWidget);
    expect(find.text('Get your student card'), findsNothing);
    expect(find.text('Find your way to campus'), findsNothing);
  });

  testWidgets('last year’s pages are said to be old', (tester) async {
    final store = await _store(
      tester,
      who: scienceFirstYear,
      pages: oldStartPages(),
    );
    await _show(tester, StartPage(store: store));
    expect(find.text('No dates for 2027 yet'), findsOneWidget);
    expect(find.text('Not out for 2027 yet'), findsOneWidget);
    expect(find.textContaining('2026'), findsNothing);
  });

  testWidgets('without a connection it says so once and still works', (
    tester,
  ) async {
    final store = await _store(tester, who: scienceFirstYear, offline: true);
    await _show(tester, StartPage(store: store));
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Couldn’t look up the dates'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(store.startList.done(2027), {StartTask.account});
  });

  testWidgets('what is not for them leaves the count, and can come back', (
    tester,
  ) async {
    final store = await _store(tester, who: commerceReturning);
    await _show(tester, StartPage(store: store));
    expect(find.text('0 of 4 done'), findsOneWidget);
    await tester.tap(find.text('Get a parking disc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This isn’t for me'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 3 done'), findsOneWidget);
    expect(find.text('Not for you'), findsOneWidget);

    await tester.tap(find.text('Get a parking disc'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Put it back on my list'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 4 done'), findsOneWidget);
  });

  testWidgets('off Home it says where it is, and comes back', (tester) async {
    final store = await _store(tester, who: scienceFirstYear);
    await _show(tester, StartPage(store: store));
    await tester.tap(find.text('Take it off Home'));
    await tester.pumpAndSettle();
    expect(StartNow.of(store, startNow).onHome, isFalse);
    expect(
      find.text('It’s off Home. You find it in the Hub and in search.'),
      findsWidgets,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(StartNow.of(store, startNow).onHome, isTrue);
  });

  testWidgets('a screen reader hears each line and its tick', (tester) async {
    final semantics = tester.ensureSemantics();
    final store = await _store(tester, who: scienceFirstYear);
    await _show(tester, StartPage(store: store));
    final words = [for (final stop in spoken(tester)) stop.words];
    expect(words, contains('Register. Thursday 4 February'));
    expect(words, contains('First year · Science. Change'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Register, done')),
      isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
    );
    semantics.dispose();
  });

  group('on Home', () {
    testWidgets('it says what is next and how far one is', (tester) async {
      final store = await _store(
        tester,
        who: scienceFirstYear,
        done: {StartTask.account, StartTask.fees, StartTask.arrive},
      );
      await _show(tester, _tile(store));
      expect(find.text('Next: go to orientation'), findsOneWidget);
      expect(find.text('From Monday 25 January'), findsOneWidget);
      expect(
        find.text('Start of the year · 3\u00A0of\u00A08\u00A0done'),
        findsOneWidget,
      );
      await tester.tap(find.text('Next: go to orientation'));
      await tester.pumpAndSettle();
      expect(find.byType(StartPage), findsOneWidget);
    });

    testWidgets('it invites who has no list yet', (tester) async {
      await _show(tester, _tile(await _store(tester)));
      expect(find.text('What to do before lectures'), findsOneWidget);
    });

    testWidgets('it leaves by itself', (tester) async {
      final store = await _store(tester, who: scienceFirstYear);
      bool shows(DateTime day) => StartNow.of(store, day).onHome;
      expect(shows(DateTime.utc(2026, 11, 20, 9)), isFalse);
      expect(shows(startNow), isTrue);
      expect(shows(DateTime.utc(2027, 2, 15, 9)), isTrue);
      expect(shows(DateTime.utc(2027, 2, 23, 9)), isFalse);

      for (final task in StartTask.values) {
        await store.startList.tick(2027, task, done: true);
      }
      expect(shows(startNow), isFalse);
    });
  });

  testWidgets('search finds it by many names while it is of use', (
    tester,
  ) async {
    final store = await _store(tester);
    List<String> found(String query, DateTime now) => [
      for (final (_, page) in searchDestinations(store, query, now: now))
        page.title,
    ];
    for (final query in ['registration', 'orientation', 'o-week', 'fresher']) {
      expect(found(query, startNow), contains('Start of the year'));
    }
    expect(
      found('registration', DateTime.utc(2027, 5, 3)),
      isNot(contains('Start of the year')),
    );
    expect(hubServices.map((service) => service.id), contains('start'));
  });

  testWidgets('signing out offers to delete the list', (tester) async {
    final store = await _store(tester, who: scienceFirstYear);
    final data = addedDataOf(store)
        .singleWhere((data) => data.delete == store.startList.delete);
    expect(await data.find(null), ['list for the start of the year']);
  });
}
