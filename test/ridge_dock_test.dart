import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'gallery/gallery.dart';

Future<void> scrollableDock(
  WidgetTester tester, {
  ScrollController? controller,
  Axis axis = Axis.vertical,
  bool reduceMotion = false,
  bool accessibleNavigation = false,
  int index = 0,
  double extent = 3000,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          padding: const EdgeInsets.only(bottom: 34),
          disableAnimations: reduceMotion,
          accessibleNavigation: accessibleNavigation,
        ),
        child: Scaffold(
          body: RidgeDockLayout(
            index: index,
            onSelect: (_) {},
            onSearch: () {},
            child: ListView(
              controller: controller,
              scrollDirection: axis,
              physics: const BouncingScrollPhysics(),
              children: [SizedBox(width: extent, height: extent)],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(loadGalleryFonts);

  testWidgets(
    'five dock destinations fit a narrow phone and preserve shell indexes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var index = 0;
      var search = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.dark),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: RidgeDock(
                  index: index,
                  onSelect: (value) => setState(() => index = value),
                  onSearch: () => search = true,
                ),
              ),
            ),
          ),
        ),
      );
      final labels = ['Home', 'Schedule', 'Amathuba', 'Hub', 'Campus'];
      for (var i = 1; i < labels.length; i++) {
        expect(
          tester.getCenter(find.text(labels[i])).dx,
          greaterThan(tester.getCenter(find.text(labels[i - 1])).dx),
        );
      }
      await tester.tap(find.text('Amathuba'));
      await tester.pumpAndSettle();
      expect(index, 4);
      await tester.tap(find.text('Hub'));
      await tester.pumpAndSettle();
      expect(index, 3);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(index, 0);
      await tester.tap(find.bySemanticsLabel('Search'));
      await tester.pump();
      expect(search, true);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (index, end) in [(0, 'first'), (2, 'last')]) {
    testWidgets('the highlight follows the round corners at the $end tab', (
      tester,
    ) async {
      await scrollableDock(tester, index: index);
      final glass = find.byType(BackdropFilter).first;
      final pill = find.descendant(
        of: find.byType(AnimatedPositioned),
        matching: find.byType(DecoratedBox),
      );
      BorderRadius corners(Finder box) =>
          (tester.widget<DecoratedBox>(box).decoration as BoxDecoration)
                  .borderRadius!
              as BorderRadius;
      final dock = tester.getRect(glass);
      final light = tester.getRect(pill);
      final gap = light.top - dock.top;
      expect(gap, greaterThan(0));
      expect(dock.bottom - light.bottom, moreOrLessEquals(gap));
      expect(
        index == 0 ? light.left - dock.left : dock.right - light.right,
        moreOrLessEquals(gap, epsilon: .01),
      );
      // Corners with one centre keep the gap the same all the way round.
      final outer = corners(
        find.descendant(of: glass, matching: find.byType(DecoratedBox)),
      );
      expect(corners(pill).topLeft.x, outer.topLeft.x - gap);
    });
  }

  testWidgets('scrolling collapses the dock and upward scrolling restores it', (
    tester,
  ) async {
    await scrollableDock(tester);
    final glass = find.byType(BackdropFilter).first;
    final viewport = tester.getRect(find.byType(ListView));
    final expanded = tester.getSize(glass);
    expect(expanded.width, greaterThan(300));
    expect(tester.getSize(find.bySemanticsLabel('Search')).width, 48);

    final gesture = await tester.startGesture(const Offset(195, 400));
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(glass).width, inExclusiveRange(160, expanded.width));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getSize(glass), const Size(160, 48));
    expect(tester.getRect(find.byType(ListView)), viewport);
    expect(find.bySemanticsLabel('Search'), findsNothing);
    expect(find.bySemanticsLabel('Show menu, Home selected'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.getSize(glass), expanded);
    expect(find.bySemanticsLabel('Search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the compact pill restores every destination when tapped', (
    tester,
  ) async {
    await scrollableDock(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Show menu, Home selected'));
    await tester.pumpAndSettle();
    for (final label in ['Home', 'Schedule', 'Amathuba', 'Hub', 'Campus']) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning to the top and changing tabs restore navigation', (
    tester,
  ) async {
    final controller = ScrollController();
    await scrollableDock(tester, controller: controller);
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isTrue);
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);

    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await scrollableDock(tester, controller: controller, index: 4);
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets(
    'a swipe reaching the bottom still collapses through the bounce',
    (tester) async {
      await scrollableDock(tester, extent: 1001);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'horizontal and programmatic scrolling keep navigation expanded',
    (tester) async {
      final controller = ScrollController();
      await scrollableDock(tester, controller: controller);
      controller.jumpTo(200);
      await tester.pumpAndSettle();
      expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();

      await scrollableDock(tester, axis: Axis.horizontal);
      await tester.drag(find.byType(ListView), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion collapses immediately and screen readers keep tabs',
    (tester) async {
      await scrollableDock(tester, reduceMotion: true);
      await tester.drag(find.byType(ListView), const Offset(0, -150));
      await tester.pump();
      expect(
        tester.getSize(find.byType(BackdropFilter).first),
        const Size(160, 48),
      );

      await tester.pumpWidget(const SizedBox());
      await scrollableDock(tester, accessibleNavigation: true);
      await tester.drag(find.byType(ListView), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
      expect(find.bySemanticsLabel('Search'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [
    320.0,
    340.0,
    360.0,
    390.0,
    412.0,
    600.0,
    840.0,
    1280.0,
  ]) {
    testWidgets('every label has air in the highlight, $width wide', (
      tester,
    ) async {
      for (final text in [1.0, 1.3, 2.0]) {
        double? size;
        final places = <double>{};
        for (final MapEntry(key: i, value: tab)
            in RidgeDock.shellDestinations.asMap().entries) {
          await pumpGallery(
            tester,
            Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: RidgeDock(
                  index: tab.index,
                  onSelect: (_) {},
                  onSearch: () {},
                ),
              ),
            ),
            size: Size(width, 700),
            textScale: text,
          );
          final reason = '${tab.label} at $text';
          final pill = tester.getRect(
            find.descendant(
              of: find.byType(AnimatedPositioned),
              matching: find.byType(DecoratedBox),
            ),
          );
          final label = tester.getRect(find.text(tab.label));
          expect(label.left - pill.left, greaterThan(5.5), reason: reason);
          expect(pill.right - label.right, greaterThan(5.5), reason: reason);
          expect(pill.bottom - label.bottom, greaterThan(4), reason: reason);
          // All of one size, and none of them moves when another is chosen.
          expect(label.height, closeTo(size ??= label.height, .01));
          places.add(tester.getCenter(find.text('Hub')).dx.roundToDouble());
          final target = find.ancestor(
            of: find.text(tab.label),
            matching: find.byType(RidgePress),
          );
          expect(tester.getSize(target).width, greaterThanOrEqualTo(44));
          if (i > 0) {
            expect(
              label.left -
                  tester
                      .getRect(
                        find.text(RidgeDock.shellDestinations[i - 1].label),
                      )
                      .right,
              greaterThan(6),
              reason: reason,
            );
          }
        }
        expect(places, hasLength(1));
      }
    });
  }
}
