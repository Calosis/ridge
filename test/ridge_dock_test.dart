import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/theme/ridge_theme.dart';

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
      final labels = ['Today', 'Schedule', 'Amathuba', 'Hub', 'Campus'];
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
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(index, 0);
      await tester.tap(find.bySemanticsLabel('Search'));
      await tester.pump();
      expect(search, true);
      expect(tester.takeException(), isNull);
    },
  );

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
    expect(
      find.bySemanticsLabel('Show navigation, Today selected'),
      findsOneWidget,
    );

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
    await tester.tap(find.bySemanticsLabel('Show navigation, Today selected'));
    await tester.pumpAndSettle();
    for (final label in ['Today', 'Schedule', 'Amathuba', 'Hub', 'Campus']) {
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
}
