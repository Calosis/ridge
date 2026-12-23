import 'dart:async' show Completer;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/notices/notices_bell.dart';
import 'package:ridge/features/notices/notices_card.dart';
import 'package:ridge/features/notices/notices_page.dart';
import 'package:ridge/features/student/alert_notification_settings.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import '../support/notices_fixtures.dart';
import 'gallery.dart';

const _watching = {
  'enabled': true,
  'allowed': true,
  'restricted': false,
  'paused': false,
  'scheduled': true,
  'failing': false,
  'lastSuccess': 1792483200000, // 20 October 2026, 08:00 UTC.
};

/// Requests finish outside the test's own clock.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 60));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
  }
  await tester.pumpAndSettle();
}

Future<NoticesDesk> _show(
  WidgetTester tester,
  Future<NoticesDesk> Function() open,
  Widget Function(NoticesDesk desk) page, {
  Brightness brightness = Brightness.light,
  Size size = phone,
  double textScale = 1,
  EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
}) async {
  final desk = (await tester.runAsync(open))!;
  await tester.runAsync(desk.feed.refresh);
  await pumpGallery(
    tester,
    ClockScope(clock: desk.clock, child: page(desk)),
    brightness: brightness,
    size: size,
    textScale: textScale,
    insets: insets,
    settle: false,
  );
  await _settle(tester);
  return desk;
}

void main() {
  setUpAll(loadGalleryFonts);

  final cases = <String, Future<NoticesDesk> Function()>{
    'new': () => NoticesDesk.open(watch: _watching),
    'visitor': () => NoticesDesk.open(signedIn: false, connected: false),
    'offline': () => NoticesDesk.open(
      signedIn: false,
      connected: false,
      before: (portal, _) => portal.unconfirmed = true,
    ),
    'visitor-empty': () =>
        NoticesDesk.open(signedIn: false, connected: false, jammie: false),
    'silent': () => NoticesDesk.open(
      before: (_, amathuba) => amathuba
        ..updatesFail = true
        ..workFails = true,
    ),
    'all-silent': () => NoticesDesk.open(
      jammie: false,
      before: (portal, amathuba) {
        portal.failing = true;
        amathuba
          ..updatesFail = true
          ..workFails = true;
      },
    ),
    'empty': () => NoticesDesk.open(
      inbox: [],
      connected: false,
      jammie: false,
      watch: {..._watching, 'enabled': false},
    ),
  };
  for (final MapEntry(key: name, value: open) in cases.entries) {
    galleryTest('notices $name', (tester, brightness, look) async {
      await _show(
        tester,
        open,
        (desk) => NoticesPage(store: desk.store),
        brightness: brightness,
      );
      await shoot(tester, 'notices-$name-$look');
      if (name == 'new') {
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -620));
        await tester.pumpAndSettle();
        await shoot(tester, 'notices-new-further-$look');
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -1600),
        );
        await tester.pumpAndSettle();
        await shoot(tester, 'notices-new-end-$look');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  galleryTest('notices loading', (tester, brightness, look) async {
    final hold = Completer<void>();
    // Not awaited: UCT has not answered yet.
    final desk = (await tester.runAsync(
      () => NoticesDesk.open(
        connected: false,
        jammie: false,
        settled: false,
        before: (portal, _) => portal.hold = hold,
      ),
    ))!;
    await pumpGallery(
      tester,
      ClockScope(
        clock: desk.clock,
        child: NoticesPage(store: desk.store),
      ),
      brightness: brightness,
      settle: false,
    );
    await shoot(tester, 'notices-loading-$look');
    hold.complete();
    await _settle(tester);
    expect(find.text('Eduroam maintenance tonight'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  galleryTest('notices marked as read', (tester, brightness, look) async {
    await _show(
      tester,
      () => NoticesDesk.open(watch: _watching),
      (desk) => NoticesPage(store: desk.store),
      brightness: brightness,
    );
    await tester.tap(find.bySemanticsLabel('Mark all as read'));
    await _settle(tester);
    await shoot(tester, 'notices-read-$look');
    await tester.pumpWidget(const SizedBox());
  });

  galleryTest('notices after the session', (tester, brightness, look) async {
    final desk = await _show(
      tester,
      () => NoticesDesk.open(watch: {..._watching, 'paused': true}),
      (desk) => NoticesPage(store: desk.store),
      brightness: brightness,
    );
    desk.portal.sessionEnds();
    await _settle(tester);
    await shoot(tester, 'notices-ended-$look');
    await tester.pumpWidget(const SizedBox());
  });

  galleryTest('an open notice', (tester, brightness, look) async {
    await _show(
      tester,
      () => NoticesDesk.open(watch: _watching),
      (desk) => NoticesPage(store: desk.store, openId: '1'),
      brightness: brightness,
    );
    await shoot(tester, 'notice-uct-$look');
    await tester.pageBack();
    await _settle(tester);
    await tester.scrollUntilVisible(
      find.textContaining('Exam timetable'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.textContaining('Exam timetable'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Exam timetable'));
    await _settle(tester);
    await shoot(tester, 'notice-jammie-$look');
    await tester.pumpWidget(const SizedBox());
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('a long notice on $device', (tester, brightness, look) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _show(
        tester,
        () => NoticesDesk.open(inbox: [longNotice], watch: _watching),
        (desk) => NoticesPage(store: desk.store, openId: 'long'),
        brightness: brightness,
        size: spec.size,
        textScale: spec.text,
        insets: spec.insets,
      );
      await shoot(tester, 'notice-long-$device-$look');
      final page = find.byType(CustomScrollView).last;
      for (var i = 0; i < 9; i++) {
        await tester.drag(page, Offset(0, -spec.size.height * .5));
        await tester.pumpAndSettle();
      }
      await shoot(tester, 'notice-long-end-$device-$look');
      await tester.pumpWidget(const SizedBox());
    });

    galleryTest('notices on $device', (tester, brightness, look) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _show(
        tester,
        () => NoticesDesk.open(watch: _watching),
        (desk) => NoticesPage(store: desk.store),
        brightness: brightness,
        size: spec.size,
        textScale: spec.text,
        insets: spec.insets,
      );
      if (device == 'tablet-side') {
        await tester.tap(
          find.text('Water interruption on Upper Campus on Thursday'),
        );
        await _settle(tester);
      }
      await shoot(tester, 'notices-$device-$look');
      await tester.pumpWidget(const SizedBox());
    });
  }

  galleryTest('the bell and the card', (tester, brightness, look) async {
    final desks = <NoticesDesk>[];
    for (final open in [
      () => NoticesDesk.open(watch: _watching),
      () => NoticesDesk.open(
        connected: false,
        inbox: [
          for (final alert in inboxFixture()) {...alert, 'read': 'Y'},
        ],
      ),
      () => NoticesDesk.open(before: (portal, _) => portal.failing = true),
    ]) {
      final desk = (await tester.runAsync(open))!;
      await tester.runAsync(desk.feed.refresh);
      desks.add(desk);
    }
    await pumpGallery(
      tester,
      ClockScope(
        clock: desks.first.clock,
        child: Builder(
          builder: (context) => Scaffold(
            body: ListView(
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
              children: [
                for (final desk in desks) ...[
                  Row(
                    children: [
                      NoticesBell(store: desk.store, color: context.rc.ink),
                      const SizedBox(width: 8),
                      RidgeRoundButton(
                        icon: PhosphorIconsRegular.shieldCheck,
                        label: 'Another button',
                        glass: true,
                        onTap: () {},
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  NoticesCard(store: desk.store),
                  const SizedBox(height: 28),
                ],
              ],
            ),
          ),
        ),
      ),
      brightness: brightness,
      size: const Size(412, 1100),
    );
    await _settle(tester);
    await shoot(tester, 'notices-card-$look');
    await tester.pumpWidget(const SizedBox());
  });

  galleryTest('the background check', (tester, brightness, look) async {
    final states = <Map<String, Object>>[
      {..._watching, 'enabled': false},
      _watching,
      {..._watching, 'failing': true},
      {..._watching, 'paused': true},
      {..._watching, 'allowed': false},
      {..._watching, 'restricted': true},
    ];
    for (final (index, state) in states.indexed) {
      final desk = (await tester.runAsync(
        () => NoticesDesk.open(watch: state),
      ))!;
      await pumpGallery(
        tester,
        ClockScope(
          clock: desk.clock,
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                AlertNotificationSettings(
                  key: ValueKey(index),
                  portal: desk.portal,
                ),
              ],
            ),
          ),
        ),
        brightness: brightness,
        size: const Size(330, 300),
        insets: EdgeInsets.zero,
      );
      await shoot(tester, 'notices-watch-$index-$look');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
