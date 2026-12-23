import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/safety/safety_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_refresh.dart';
import 'package:ridge/ui/results_summary.dart';

void main() {
  test(
    'Cape Town solar times follow the season rather than fixed demo times',
    () {
      final summer = capeTownSun(DateTime.utc(2026, 12, 21));
      final winter = capeTownSun(DateTime.utc(2026, 6, 21));
      expect(summer.rise, inExclusiveRange(5, 6));
      expect(summer.set, inExclusiveRange(19, 20.5));
      expect(winter.rise, inExclusiveRange(7, 8.5));
      expect(winter.set, inExclusiveRange(17, 18.5));
    },
  );
  test(
    'Sky is continuous across midnight and grade bands keep UCT boundaries',
    () {
      final midnight = CampusSky.at(DateTime.utc(2026, 11, 14));
      final previous = CampusSky.at(DateTime.utc(2026, 11, 13, 23, 59));
      expect(midnight.top, previous.top);
      expect(resultBand(75), 'First');
      expect(resultBand(74), 'Upper second');
      expect(resultBand(69), 'Lower second');
      expect(resultBand(59), 'Third');
      expect(resultBand(49), 'Fail');
    },
  );
  testWidgets('Overlapping classes remain separate and open their details', (
    tester,
  ) async {
    final events = [
      for (final n in [0, 1])
        StudentEvent.fromJson({
          'description1': 'Lecture $n',
          'courseCode': 'CSC200${n}S',
          'start': '2026-11-16T09:00:00+02:00',
          'end': '2026-11-16T10:00:00+02:00',
          'locationDescription': 'Snape LT$n',
        }, calendar: 'Classes'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ScheduleTimeline(
              events: events,
              date: DateTime.utc(2026, 11, 16),
              now: DateTime.utc(2026, 11, 16, 9, 30),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final a = tester.getRect(find.text('Lecture 0'));
    final b = tester.getRect(find.text('Lecture 1'));
    expect(a.overlaps(b), isFalse);
    await tester.tap(find.text('Lecture 1'));
    await tester.pumpAndSettle();
    Finder inSheet(String text) =>
        find.descendant(of: find.byType(RidgeSheet), matching: find.text(text));
    expect(inSheet('Lecture 1'), findsOneWidget);
    expect(inSheet('Snape LT1'), findsOneWidget);
    expect(inSheet('09:00'), findsOneWidget);
    expect(inSheet('10:00'), findsOneWidget);
    expect(inSheet('Snape LT0'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Releasing safety hold early cancels progress without opening a call',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.dark),
          home: const SafetyPage(),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Hold to call')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Keep holding'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Hold to call'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Pull to rise refreshes once after the 90 pixel threshold', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RidgeRefresh(
            onRefresh: () async {
              refreshes++;
            },
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              children: const [SizedBox(height: 1000)],
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  });

  testWidgets('pulling back before release cancels an armed refresh', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RidgeRefresh(
            onRefresh: () async => refreshes++,
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              children: const [SizedBox(height: 1000)],
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(400, 300));
    await gesture.moveBy(const Offset(0, 300));
    await tester.pump();
    expect(find.text('Release to refresh'), findsOneWidget);
    expect(refreshes, 0);
    await gesture.moveBy(const Offset(0, -600));
    await tester.pump();
    expect(find.text('Release to refresh'), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(refreshes, 0);
    expect(find.byType(RidgeLoader), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh progress can finish its animation before fading', (
    tester,
  ) async {
    Widget page(
      int percent, {
      required bool refreshing,
      bool reduced = false,
    }) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(
          body: RidgeRefresh(
            onRefresh: () async {},
            refreshing: refreshing,
            progressPercent: percent,
            child: const SizedBox(),
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(65, refreshing: true));
    await tester.pump(RidgeMotion.emphasized);
    expect(find.text('65%'), findsOneWidget);
    await tester.pumpWidget(page(100, refreshing: false));
    await tester.pump(RidgeMotion.emphasized);
    expect(find.text('100%'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsNothing);

    await tester.pumpWidget(page(60, refreshing: true, reduced: true));
    expect(find.text('60%'), findsOneWidget);
    await tester.pumpWidget(page(80, refreshing: true, reduced: true));
    expect(find.text('80%'), findsOneWidget);
    await tester.pumpWidget(page(100, refreshing: false, reduced: true));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsNothing);
  });

  testWidgets(
    'scrolling docks the live mountain and leaves navigation usable',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RidgeRefresh(
              onRefresh: () async {},
              refreshing: true,
              progressPercent: 60,
              child: ListView(
                controller: scroll,
                children: [
                  const SizedBox(height: 48),
                  Center(
                    child: Builder(
                      builder: (context) => TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => Scaffold(
                              appBar: AppBar(),
                              body: const Text('Opened during refresh'),
                            ),
                          ),
                        ),
                        child: const Text('Open details'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1100),
                ],
              ),
            ),
          ),
        ),
      );
      final indicator = find.byKey(const ValueKey('ridge-refresh-indicator'));
      final button = find.text('Open details');
      await tester.pump(RidgeMotion.emphasized);
      final large = tester.getRect(indicator);
      expect(large.overlaps(tester.getRect(button)), isTrue);
      expect(
        tester.widget(find.byKey(const ValueKey('refresh-page-content'))),
        isA<KeyedSubtree>(),
      );
      expect(button.hitTestable(), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -96));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final moving = tester.getRect(indicator);
      expect(moving.center.dx, greaterThan(large.center.dx));
      expect(moving.width, lessThan(large.width));
      await tester.pump(RidgeMotion.emphasized);
      final compact = tester.getRect(indicator);
      expect(compact.center.dx, greaterThan(moving.center.dx));
      expect(compact.width, lessThan(large.width / 2));
      expect(compact.height, lessThan(large.height / 2));
      expect(find.text('60%'), findsOneWidget);
      expect(find.byType(RidgeLoader), findsOneWidget);

      scroll.jumpTo(0);
      await tester.pump();
      expect(tester.getRect(indicator), compact);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Opened during refresh'), findsOneWidget);
    },
  );

  testWidgets('an inline mountain scales down without shifting its list slot', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const [
              SizedBox(height: 150),
              Center(child: RidgeLoader()),
              SizedBox(height: 1000),
            ],
          ),
        ),
      ),
    );
    final mountain = find.byType(RidgeLoader);
    final scale = find.descendant(
      of: mountain,
      matching: find.byType(AnimatedScale),
    );
    final initialSize = tester.getSize(mountain);
    expect(tester.widget<AnimatedScale>(scale).scale, 1);
    await tester.drag(find.byType(ListView), const Offset(0, -70));
    await tester.pump(RidgeMotion.emphasized);
    expect(tester.widget<AnimatedScale>(scale).scale, .45);
    expect(tester.getSize(mountain), initialSize);
  });
}
