import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/components/ridge_page.dart';
import 'package:ridge/ui/components/ridge_reading.dart';

/// Where a [RidgeHeaderScene] is told that the words end.
class _Clear extends StatelessWidget {
  const _Clear(this.height);

  final double height;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  const title =
      'Field trip to the Cape Flats: where the bus leaves and what to bring';

  Future<void> show(
    WidgetTester tester, {
    required Size size,
    double text = 1,
    bool scene = true,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 36);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Builder(
          builder: (context) => RidgePage(
            key: ValueKey((size, text, scene)),
            title: title,
            longTitle: true,
            paint: context.rc.coursePaint('EGS2015S'),
            header: const RidgeByline(
              name: 'Society and Space',
              detail: 'Tuesday 20 October, 08:45',
            ),
            scene: !scene
                ? null
                : RidgeHeaderScene(
                    height: 90,
                    builder: (context, clear) => _Clear(clear),
                  ),
            children: const [SizedBox(height: 2000)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double header(WidgetTester tester) => tester
      .renderObject<RenderSliver>(find.byType(SliverPersistentHeader))
      .geometry!
      .paintExtent;

  for (final (name, size, text) in const [
    ('a phone', Size(412, 892), 1.0),
    ('a small phone with large text', Size(320, 640), 1.5),
    ('very large text', Size(360, 780), 2.0),
    ('a tablet', Size(800, 1280), 1.0),
  ]) {
    testWidgets('on $name the words end before the picture begins', (
      tester,
    ) async {
      await show(tester, size: size, text: text);
      final box = tester.getRect(find.byType(_Clear));
      final clear = tester.widget<_Clear>(find.byType(_Clear)).height;
      expect(box.topLeft, Offset.zero);
      expect(box.width, size.width);
      expect(box.height, closeTo(clear + 90, .01));
      for (final words in [
        find.text(title).first,
        find.text('Tuesday 20 October, 08:45'),
      ]) {
        expect(tester.getRect(words).bottom, lessThanOrEqualTo(clear));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('it folds into the same bar as a header without one', (
    tester,
  ) async {
    const size = Size(412, 892);
    Future<double> folded({required bool scene}) async {
      await show(tester, size: size, scene: scene);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      return header(tester);
    }

    expect(await folded(scene: true), await folded(scene: false));
    await folded(scene: true);
    // Out of the way, under the bar.
    expect(
      tester.getRect(find.byType(_Clear, skipOffstage: false)).bottom,
      lessThanOrEqualTo(36 + 56),
    );
    expect(find.text(title).last, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone on its side has no room for it', (tester) async {
    const size = Size(892, 412);
    await show(tester, size: size, scene: false);
    final before = header(tester);
    await show(tester, size: size);
    expect(find.byType(_Clear), findsNothing);
    expect(header(tester), before);
  });
}
