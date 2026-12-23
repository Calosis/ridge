import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/practical/practical_page.dart';
import 'package:ridge/features/practical/practical_topics.dart';

import '../support/practical_fixtures.dart';
import 'campus_fixture.dart';
import 'gallery.dart';

void main() {
  setUpAll(loadGalleryFonts);

  late CampusStore store;
  late CampusClock clock;

  setUp(() async {
    store = await campusStore(live: practicalLive());
    clock = CampusClock()..value = practicalNow;
  });
  tearDown(() {
    clock.dispose();
    store.dispose();
  });

  Widget page(Widget child) => ClockScope(clock: clock, child: child);
  Widget topic(String id) =>
      page(practicalTopicPage(store, practicalTopic(id)!));

  Future<void> down(WidgetTester tester, double by) async {
    await tester.drag(find.byType(CustomScrollView).last, Offset(0, -by));
    await tester.pumpAndSettle();
  }

  galleryDeviceTest(
    'practical-list',
    () => page(PracticalPage(store: store)),
    visit: (tester, device) async {
      if (!device.startsWith('tablet')) return;
      await tester.tap(find.text('Get to campus'));
      await tester.pumpAndSettle();
    },
  );
  galleryDeviceTest('practical-parking', () => topic('parking'));
  galleryDeviceTest(
    'practical-wifi',
    () => topic('wifi'),
    visit: (tester, _) async {
      await tester.scrollUntilVisible(
        find.text('Next step'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Next step'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next step'));
      await tester.pumpAndSettle();
    },
  );
  galleryDeviceTest('practical-card', () => topic('card'));

  for (final PracticalTopic(:id) in practicalTopics) {
    galleryTest('$id on a phone', (tester, brightness, look) async {
      await pumpGallery(tester, topic(id), brightness: brightness);
      await shoot(tester, 'practical-$id-top-$look');
      await down(tester, 620);
      await shoot(tester, 'practical-$id-more-$look');
      await down(tester, 5000);
      await shoot(tester, 'practical-$id-end-$look');
    });
  }

  galleryTest('without a copy', (tester, brightness, look) async {
    final whole = store;
    addTearDown(whole.dispose);
    store = await campusStore(
      live: practicalLive(pages: {OfficialPage.parking: uctTemplate('')}),
    );
    await pumpGallery(tester, topic('parking'), brightness: brightness);
    await shoot(tester, 'practical-parking-unreadable-$look');
    await pumpGallery(tester, topic('food'), brightness: brightness);
    await shoot(tester, 'practical-food-down-$look');
  });
}
