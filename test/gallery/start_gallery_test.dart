import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/start/start_list.dart';
import 'package:ridge/data/start/start_task.dart';
import 'package:ridge/data/start/start_who.dart';
import 'package:ridge/features/start/start_page.dart';
import 'package:ridge/features/start/start_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart' show StoppedClock;
import '../support/start_fixtures.dart';
import 'gallery.dart';

/// One made-up student and what UCT's pages say for them.
typedef _Case = ({
  StartWho? who,
  Set<StartTask> done,
  Set<StartTask> skipped,
  Map<OfficialPage, String>? pages,
  bool offline,
  DateTime at,
});

_Case _case({
  StartWho? who = scienceFirstYear,
  Set<StartTask> done = const {},
  Set<StartTask> skipped = const {},
  Map<OfficialPage, String>? pages,
  bool offline = false,
  DateTime? at,
}) => (
  who: who,
  done: done,
  skipped: skipped,
  pages: pages,
  offline: offline,
  at: at ?? startNow,
);

final _cases = <String, _Case>{
  'setup': _case(who: null),
  'first-year': _case(),
  'returning': _case(
    who: commerceReturning,
    done: {StartTask.fees},
    at: DateTime.utc(2027, 1, 12, 9, 30),
  ),
  'nothing-yet': _case(pages: oldStartPages(), done: {StartTask.account}),
  'half': _case(
    done: {
      StartTask.account,
      StartTask.fees,
      StartTask.arrive,
      StartTask.orientation,
    },
    at: DateTime.utc(2027, 2, 3, 15, 10),
  ),
  'all-done': _case(
    done: StartTask.values.toSet(),
    at: DateTime.utc(2027, 2, 5, 17),
  ),
  'offline': _case(offline: true),
};

/// The store has read its pages before the first frame. Large ones are read off
/// the main thread, and a widget test does not wait for that.
Future<CampusStore> _open(WidgetTester tester, _Case student) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final live = startLive(
    pages: student.pages,
    offline: student.offline,
    now: student.at,
  );
  final store = CampusStore(preferences, live: live);
  addTearDown(store.dispose);
  final year = startYear(student.at);
  await tester.runAsync(() => readStart(live, student.who ?? scienceFirstYear));
  if (student.who case final who?) {
    await store.startList.setWho(year, who);
    for (final task in student.done) {
      await store.startList.tick(year, task, done: true);
    }
    for (final task in student.skipped) {
      await store.startList.skip(year, task, skipped: true);
    }
  }
  return store;
}

/// Over the pages, as in the app, so that a sheet has the same time.
TransitionBuilder _at(DateTime now) =>
    (_, page) => ClockScope(clock: StoppedClock(now), child: page!);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGalleryFonts();
  });

  for (final MapEntry(key: name, value: student) in _cases.entries) {
    galleryTest('start of the year: $name', (tester, brightness, look) async {
      final store = await _open(tester, student);
      await pumpGallery(
        tester,
        StartPage(store: store),
        builder: _at(student.at),
        brightness: brightness,
        size: const Size(412, 1900),
      );
      expect(
        find.text(switch (name) {
          'setup' => 'Make my list',
          'all-done' => 'That’s everything',
          _ => 'After that',
        }),
        findsOneWidget,
      );
      await shoot(tester, 'start-$name-$look');
    });
  }

  // Everything behind a line of the list.
  final steps = <(String, _Case, String)>[
    ('account', _cases['first-year']!, 'Set up your UCT account'),
    ('fees', _cases['first-year']!, 'Plan your first payment'),
    ('orientation', _cases['first-year']!, 'Go to orientation'),
    ('register', _cases['first-year']!, 'Register'),
    ('register-back', _cases['returning']!, 'Register'),
    ('register-not-yet', _cases['nothing-yet']!, 'Register'),
    ('card', _cases['first-year']!, 'Get your student card'),
    ('wifi', _cases['first-year']!, 'Get on the Wi-Fi'),
    ('parking', _cases['returning']!, 'Get a parking disc'),
    ('offline', _cases['offline']!, 'Register'),
  ];
  for (final (name, student, title) in steps) {
    galleryTest('a step: $name', (tester, brightness, look) async {
      final store = await _open(tester, student);
      await pumpGallery(
        tester,
        StartPage(store: store),
        builder: _at(student.at),
        brightness: brightness,
        size: Size(412, name == 'offline' ? 1900 : 1500),
      );
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text('I’ve done this'), findsOneWidget);
      await shoot(tester, 'step-$name-$look');
    });
  }

  for (final name in ['setup', 'first-year', 'half']) {
    final student = _cases[name]!;
    for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
      galleryTest('$name on $device', (tester, brightness, look) async {
        // Whoever sets large text may well have turned off motion too.
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final store = await _open(tester, student);
        await pumpGallery(
          tester,
          StartPage(store: store),
          builder: _at(student.at),
          brightness: brightness,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
        );
        await shoot(tester, 'on-$device-$name-$look');
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
        await tester.pumpAndSettle();
        await shoot(tester, 'on-$device-$name-lower-$look');
      });
    }
  }

  // The tile on Home, one under the other in every state it has.
  for (final (name, text) in [('', 1.0), ('-large-text', 2.0)]) {
    galleryTest('on Home$name', (tester, brightness, look) async {
      final stores = [
        for (final state in [
          'setup',
          'first-year',
          'half',
          'returning',
          'nothing-yet',
          'offline',
        ])
          (_cases[state]!.at, await _open(tester, _cases[state]!)),
      ];
      await pumpGallery(
        tester,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final (at, store) in stores) ...[
                ClockScope(
                  clock: StoppedClock(at),
                  child: StartTile(store: store),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
        brightness: brightness,
        size: Size(412, 760 * (text > 1 ? 2.6 : 1)),
        textScale: text,
      );
      await shoot(tester, 'tile$name-$look');
    });
  }
}
