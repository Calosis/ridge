import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/landscape/campus_landscape_painter.dart';
import 'package:ridge/ui/landscape/landscape_look.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_zoom.dart';
import 'package:transition_lab/transition_lab.dart';

/// Counts how often it is drawn, and wants to be drawn on every frame.
class _Busy extends StatefulWidget {
  const _Busy(this.name, this.drawn);

  final String name;
  final Map<String, int> drawn;

  @override
  State<_Busy> createState() => _BusyState();
}

class _BusyState extends State<_Busy> with SingleTickerProviderStateMixin {
  late final _turning = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turning.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Counter(_turning, () {
      widget.drawn.update(widget.name, (n) => n + 1, ifAbsent: () => 1);
    }),
    child: const SizedBox(height: 100, width: 100),
  );
}

class _Counter extends CustomPainter {
  _Counter(Listenable repaint, this.count) : super(repaint: repaint);

  final VoidCallback count;

  @override
  void paint(Canvas canvas, Size size) => count();

  @override
  bool shouldRepaint(_Counter old) => true;
}

void main() {
  final drawn = <String, int>{};
  setUp(drawn.clear);

  Future<void> show(WidgetTester tester, {bool pulls = true}) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: Column(
            children: [
              _Busy('home', drawn),
              Builder(
                builder: (context) => ZoomSource(
                  tag: 'you',
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      RidgeZoomRoute<void>(
                        tag: 'you',
                        pulls: pulls,
                        builder: (_) => Scaffold(
                          body: ListView(
                            children: [
                              _Busy('page', drawn),
                              const RidgeEntrance(child: Text('Second')),
                              const SizedBox(height: 2000),
                            ],
                          ),
                        ),
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }

  Finder picture() => find.byWidgetPredicate(
    (widget) => widget is RawImage && widget.image != null,
  );

  /// The page at its size on the screen, from the avatar's to the whole of it.
  double width(WidgetTester tester) =>
      tester.getRect(find.byType(ListView)).width;

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 8));
    }
  }

  testWidgets('Neither page is drawn again on the way', (tester) async {
    await show(tester);
    await tester.tap(find.text('Open'));
    await frames(tester, 6);
    expect(picture(), findsOneWidget);
    expect(width(tester), lessThan(400));
    drawn.clear();
    await frames(tester, 40);
    expect(width(tester), lessThan(400), reason: 'still opening');
    expect(drawn, isEmpty);

    await tester.pump(const Duration(milliseconds: 400));
    await frames(tester, 20);
    expect(width(tester), 400);
    expect(picture(), findsNothing);
    drawn.clear();
    await frames(tester, 10);
    expect(drawn['page'], 10, reason: 'alive as soon as it is open');
    expect(drawn['home'], isNull, reason: 'nobody can see it');

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await frames(tester, 4);
    expect(picture(), findsOneWidget);
    drawn.clear();
    await frames(tester, 30);
    expect(drawn, isEmpty);

    await frames(tester, 40);
    expect(find.text('Second'), findsNothing);
    drawn.clear();
    await frames(tester, 10);
    expect(drawn, {'home': 10});
  });

  testWidgets('No frame is empty, on the way there or back', (tester) async {
    await show(tester);
    Future<void> watch(int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 8));
        final layer = tester.binding.renderViews.first.debugLayer!;
        final pixels = await tester.runAsync(() async {
          final image = await (layer as OffsetLayer).toImage(
            Offset.zero & const Size(400, 800),
          );
          final bytes = await image.toByteData();
          image.dispose();
          return bytes!;
        });
        // At the bottom left, where the page arrives last. The shade over what
        // is behind it takes no more than two fifths of its light.
        final red = pixels!.getUint8((790 * 400 + 5) * 4);
        expect(red, greaterThan(120), reason: 'frame $i');
      }
    }

    await tester.tap(find.text('Open'));
    await watch(70);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await watch(60);
    expect(find.text('Second'), findsNothing);
  });

  testWidgets('The page is whole while it opens', (tester) async {
    await show(tester);
    await tester.tap(find.text('Open'));
    await frames(tester, 6);
    final parts = tester.widgetList<Opacity>(
      find.ancestor(
        of: find.text('Second'),
        matching: find.descendant(
          of: find.byType(RidgeEntrance),
          matching: find.byType(Opacity),
        ),
      ),
    );
    expect(parts.single.opacity, 1);
    await tester
        .pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 1),
        )
        .catchError((_) => 0);
  });

  testWidgets('A slow first frame does not skip the beginning', (tester) async {
    await show(tester);
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump();
    // As long as the whole way should take.
    await tester.pump(const Duration(milliseconds: 420));
    expect(width(tester), lessThan(260));
  });

  testWidgets('Pulled down, it shows what is behind it, and closes', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('Open'));
    await frames(tester, 80);
    drawn.clear();

    final finger = await tester.startGesture(const Offset(200, 300));
    for (var i = 0; i < 8; i++) {
      await finger.moveBy(const Offset(0, 6));
      await tester.pump(const Duration(milliseconds: 8));
    }
    expect(drawn['home'], greaterThan(0));

    // Let go too early: it goes back, and covers what is behind it again.
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await frames(tester, 110);
    expect(width(tester), 400);
    drawn.clear();
    await frames(tester, 10);
    expect(drawn['home'], isNull);

    await tester.dragFrom(const Offset(200, 300), const Offset(0, 300));
    await frames(tester, 80);
    expect(find.text('Second'), findsNothing);
  });

  testWidgets('Without pulls it stays where it is', (tester) async {
    await show(tester, pulls: false);
    await tester.tap(find.text('Open'));
    await frames(tester, 80);
    drawn.clear();
    await tester.dragFrom(const Offset(200, 300), const Offset(0, 300));
    await frames(tester, 80);
    expect(find.text('Second'), findsOneWidget);
    expect(drawn['home'], isNull);
  });

  testWidgets('Closed before it was open', (tester) async {
    await show(tester);
    await tester.tap(find.text('Open'));
    await frames(tester, 12);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await frames(tester, 80);
    expect(find.text('Second'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A page that was hidden has the new colours at once', (
    tester,
  ) async {
    final night = ValueNotifier(false);
    addTearDown(night.dispose);
    final colors = <Color?>[];
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: night,
        builder: (context, dark, _) => MaterialApp(
          theme: ridgeTheme(Brightness.light),
          darkTheme: ridgeTheme(Brightness.dark),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  CampusLandscape(
                    date: DateTime.utc(2026, 5, 4, 12),
                    height: 200,
                    child: const SizedBox.shrink(),
                  ),
                  const RidgeCard(child: SizedBox(height: 40, width: 40)),
                  ZoomSource(
                    tag: 'open',
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        RidgeZoomRoute<void>(
                          tag: 'open',
                          builder: (_) => const Scaffold(body: Text('menu')),
                        ),
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Color? card() {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(RidgeCard, skipOffstage: false),
              matching: find.byType(DecoratedBox, skipOffstage: false),
              skipOffstage: false,
            )
            .first,
      );
      return switch (box.decoration) {
        final ShapeDecoration d => d.color,
        final BoxDecoration d => d.color,
        _ => null,
      };
    }

    LandscapeLook look() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint, skipOffstage: false))
        .map((paint) => paint.painter)
        .whereType<SkyPainter>()
        .single
        .scene
        .look;

    colors.add(card());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    night.value = true;
    await tester.pumpAndSettle();
    expect(card(), RidgeColors.night.surface);
    expect(card(), isNot(colors.single));
    expect(look().canvas, RidgeColors.night.canvas);
    expect(look().sky.isDark, isTrue);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    expect(card(), RidgeColors.night.surface);
    await tester.pumpAndSettle();
    expect(find.text('menu'), findsNothing);
  });
}
