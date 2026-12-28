import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/amathuba/amathuba_exception.dart';
import 'package:ridge/data/portal/student_models.dart' show uctTime;
import 'package:ridge/data/practical/practical_sources.dart';
import 'package:ridge/features/status/status_notice.dart';
import 'package:ridge/features/status/status_page.dart';
import 'package:ridge/features/today/today_alert.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/campus_info_fixtures.dart';
import '../support/status_fixtures.dart';
import 'gallery.dart';

DateTime _at(int hour, int minute) =>
    DateTime.utc(2027, 3, 17, hour - 2, minute);

/// What Ridge asked for this morning anyway.
void _seen({bool amathubaDown = false, bool websiteDown = false}) => seeReach(
  answered: {
    'amathuba.uct.ac.za': _at(8, 12),
    'graph.microsoft.com': _at(10, 2),
    'uct.ombiel.co.uk': _at(10, 18),
    'examtimetable.uct.ac.za': _at(10, 17),
  },
  failed: {if (amathubaDown) 'amathuba.uct.ac.za': _at(10, 18)},
  errorPages: {if (websiteDown) 'icts.uct.ac.za': _at(10, 20)},
);

/// Every state the page can be in, with the pages of ICTS behind it.
final _states = <String, (StatusPages Function(), void Function())>{
  'quiet': (() => StatusPages(news: [quietNews, olderProblem]), _seen),
  'amathuba': (
    () => StatusPages(
      news: [amathubaDown, quietNews, olderProblem],
      articles: {amathubaDown.$1: amathubaArticle},
    ),
    () => _seen(amathubaDown: true),
  ),
  'planned': (
    () => StatusPages(
      news: [
        (
          'PeopleSoft unavailable 19 March from 18:00 to 20:00',
          'Tue, 03/16/2027 - 12:00',
        ),
        quietNews,
        olderProblem,
      ],
    ),
    _seen,
  ),
  'several': (
    () => StatusPages(
      news: [
        (
          'Eduroam connectivity issues on Upper Campus',
          'Wed, 03/17/2027 - 10:02',
        ),
        amathubaDown,
        olderProblem,
      ],
      articles: {amathubaDown.$1: amathubaArticle},
    ),
    () => _seen(amathubaDown: true),
  ),
  'website-down': (
    () => StatusPages()..instead['uct.ac.za'] = websiteDown,
    () => _seen(websiteDown: true),
  ),
  'website-silent': (
    () =>
        StatusPages()
          ..instead['uct.ac.za'] = (() =>
              throw TimeoutException('No answer from icts.uct.ac.za')),
    () => seeReach(
      answered: {'graph.microsoft.com': _at(10, 2)},
      failed: {'icts.uct.ac.za': _at(10, 20)},
    ),
  ),
  'offline': (
    () {
      Future<http.Response> none() =>
          throw const SocketException('Failed host lookup');
      return StatusPages()..instead['icts.uct.ac.za'] = none;
    },
    () {},
  ),
};

final _stores = <String, CampusStore>{};

void _nothing() {}

/// A store that has looked at [pages] at [now], for one test.
Future<CampusStore> _fresh(
  WidgetTester tester,
  StatusPages pages,
  DateTime now,
) async {
  pages.now = () => now;
  final store = CampusStore(
    await SharedPreferences.getInstance(),
    live: pages.live,
    now: () => now,
  );
  addTearDown(store.dispose);
  await tester.runAsync(store.status.look);
  return store;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGalleryFonts();
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    for (final MapEntry(:key, value: (pages, _)) in _states.entries) {
      final store = CampusStore(
        preferences,
        live: pages().live,
        now: () => statusInstant,
      );
      // Large pages are read off the main thread, and a widget test doesn't
      // wait for that.
      await store.live.feed(itServiceDesk).open();
      await store.status.look();
      _stores[key] = store;
    }
  });

  Widget page(String state) => ClockScope(
    clock: StoppedClock(),
    child: StatusPage(store: _stores[state]!),
  );

  for (final MapEntry(key: state, value: (_, see)) in _states.entries) {
    galleryTest('status $state', (tester, brightness, look) async {
      see();
      // Its last attempt has to have failed just now.
      if (state == 'offline') {
        await tester.runAsync(() => _stores[state]!.status.look(now: true));
      }
      await pumpGallery(tester, page(state), brightness: brightness);
      await shoot(tester, 'status-$state-$look');
      if (state != 'amathuba' && state != 'planned') return;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
      await tester.pumpAndSettle();
      await shoot(tester, 'status-$state-more-$look');
    });
  }

  // What stands beside something that couldn't be loaded.
  for (final (name, state) in [
    ('posted', 'amathuba'),
    ('silent', 'quiet'),
    ('unknown', 'website-down'),
  ]) {
    galleryTest('status line $name', (tester, brightness, look) async {
      final status = _stores[state]!.status;
      await pumpGallery(
        tester,
        ClockScope(
          clock: StoppedClock(),
          child: StatusScope(
            status: status,
            onOpen: (_) {},
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.fromLTRB(20, 80, 20, 40),
                children: const [
                  RidgeTrouble(
                    AmathubaException.of(Trouble.noAnswer),
                    what: 'your courses',
                    onRetry: _nothing,
                  ),
                  SizedBox(height: RidgeSpace.l),
                  RidgeCard(
                    child: RidgeTrouble(
                      AmathubaException.of(Trouble.noAnswer),
                      what: 'your courses',
                      onRetry: _nothing,
                      compact: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        brightness: brightness,
      );
      await shoot(tester, 'status-line-$name-$look');
    });
  }

  // On Home and over the notices, while it lasts.
  for (final (name, state, now) in [
    ('down', 'amathuba', statusInstant),
    ('work', 'quiet', DateTime.utc(2027, 3, 27, 9)),
  ]) {
    galleryTest('status elsewhere $name', (tester, brightness, look) async {
      final store = await _fresh(tester, _states[state]!.$1(), now);
      await pumpGallery(
        tester,
        ClockScope(
          clock: StoppedClock(uctTime(now)),
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.fromLTRB(20, 80, 20, 40),
              children: [
                TodayStatus(store: store),
                StatusNotice(store: store),
              ],
            ),
          ),
        ),
        brightness: brightness,
      );
      await shoot(tester, 'status-elsewhere-$name-$look');
    });
  }

  // For the first seconds the board is open and empty.
  galleryTest('status looking', (tester, brightness, look) async {
    _seen();
    final answer = Completer<http.Response>();
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      live: (StatusPages()..instead['uct.ac.za'] = () => answer.future).live,
      now: () => statusInstant,
    );
    addTearDown(store.dispose);
    await tester.runAsync(() async {
      store.status.look().ignore();
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await pumpGallery(
      tester,
      ClockScope(
        clock: StoppedClock(),
        child: StatusPage(store: store),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'status-looking-$look');
    await tester.pump(const Duration(seconds: 9));
    await shoot(tester, 'status-slow-$look');
  });

  // A Sunday on which UCT works on everything, and the lamps are lit.
  galleryTest('status work at night', (tester, brightness, look) async {
    final now = DateTime.utc(2027, 3, 28, 4);
    final pages = StatusPages(
      news: [
        (
          'Eduroam unavailable 28 March from 05:00 to 07:00',
          'Fri, 03/26/2027 - 12:00',
        ),
      ],
    );
    final store = await _fresh(tester, pages, now);
    await pumpGallery(
      tester,
      ClockScope(
        clock: StoppedClock(uctTime(now)),
        child: StatusPage(store: store),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'status-work-$look');
  });

  galleryDeviceTest('status-page', () {
    _seen(amathubaDown: true);
    return page('amathuba');
  });
}
