import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/today/tiles/tile_frame.dart';
import 'package:ridge/features/today/tiles/tile_hours.dart';
import 'package:ridge/features/today/tiles/tile_jammie.dart';
import 'package:ridge/features/today/today_jammie.dart';
import 'package:ridge/features/today/today_libraries.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/jammie_scene.dart';
import 'package:ridge/ui/landscape/library_scene.dart';
import 'package:ridge/ui/landscape/scene_light.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/shuttle_vacation.dart';

final _light = SceneLight.at(DateTime.utc(2026, 10, 20, 11), Brightness.light);

const _coming = JammieToday(
  scene: JammieStopState.coming,
  name: 'Jammie from Tugwell',
  title: 'to Upper Campus South',
  time: '13:20',
  when: 'in 12 min',
  detail: 'Route 1 · then 13:35 and 13:50',
  minutes: 12,
);

const _open = LibrariesToday(
  title: 'Main Library',
  detail: 'Open until midnight',
  isOpen: true,
  others: [
    (time: '22:00', names: ['Law', 'Health Sciences', 'Built Environment']),
    (time: '17:00', names: ['Music']),
  ],
);

Widget _jammieTile([JammieToday jammie = _coming, VoidCallback? onTap]) =>
    JammieTile(jammie: jammie, light: _light, onTap: onTap ?? () {});

Widget _libraryTile([LibrariesToday libraries = _open, VoidCallback? onTap]) =>
    OpenNowTile(
      libraries: libraries,
      gym: null,
      light: _light,
      books: const [Colors.red, Colors.blue],
      onLibraries: onTap ?? () {},
      onGym: () {},
    );

Future<void> _show(
  WidgetTester tester,
  Widget tile, {
  double width = 384,
  double text = 1,
  double above = 0,
  bool still = false,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Or the one before it fades over.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(brightness),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 900),
          textScaler: TextScaler.linear(text),
          disableAnimations: still,
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: above),
                tile,
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

T _painter<T extends CustomPainter>(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<T>()
    .last;

/// Where the bus of [_coming] ends up.
double _end(WidgetTester tester) => JammieRoad.front(
  12,
  tester
      .getSize(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is JammieRoadPainter,
        ),
      )
      .width,
);

void main() {
  group('The Jammie in words', () {
    /// One route from Tugwell, with [times] on the days that [label] says.
    ShuttleRoute route(
      List<String> times, {
      String label = 'Mon - Sun',
      String notice = '14 - 20 DECEMBER 2026',
      String to = 'UC SOUTH',
    }) => ShuttleRoute(
      id: '1$to',
      number: '1',
      name: 'Claremont',
      notice: notice,
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      checkedAt: DateTime.utc(2026, 12, 14, 6),
      tabs: [
        Timetable(
          label: label,
          gid: '0',
          rows: [
            ['TUGWELL', to],
            for (final time in times) [time, '23:00'],
          ],
        ),
      ],
    );

    Future<JammieToday?> at(
      DateTime now, {
      List<ShuttleRoute>? routes,
      String stop = 'TUGWELL',
      bool sync = false,
      bool vacation = false,
    }) async {
      final store = await VacationStore.open(
        VacationUct(),
        now: () => now.subtract(const Duration(hours: 2)),
        sheets: routes,
        saved: {
          if (stop.isNotEmpty) 'jammieStops': [stop],
        },
      );
      addTearDown(store.dispose);
      if (sync) await store.syncShuttles();
      return JammieToday.of(store, now, vacation: vacation);
    }

    final times = [
      route(['07:30', '13:20', '13:35', '13:50']),
    ];
    DateTime clock(int hour, int minute, [int day = 17]) =>
        DateTime.utc(2026, 12, day, hour, minute);

    test('the next one, and how long that still is', () async {
      final next = (await at(clock(13, 8), routes: times))!;
      expect(next.scene, JammieStopState.coming);
      expect(next.name, 'Jammie from Tugwell');
      expect((next.time, next.when), ('13:20', 'in 12 min'));
      expect(next.minutes, 12);
      expect(next.detail, 'Route 1 · then 13:35 and 13:50');
    });

    test('one that is due is now, and then it is the next', () async {
      final due = (await at(clock(13, 20), routes: times))!;
      expect((due.time, due.when, due.minutes), ('13:20', 'now', 0));
      final next = (await at(clock(13, 21), routes: times))!;
      expect((next.time, next.when), ('13:35', 'in 14 min'));
      final last = (await at(clock(13, 40), routes: times))!;
      expect(last.detail, 'Route 1 · the last one today');
    });

    test('after the last one the road is empty', () async {
      final gone = (await at(clock(20, 0), routes: times))!;
      expect(gone.scene, JammieStopState.empty);
      expect(gone.minutes, isNull);
      expect((gone.time, gone.when), ('07:30', 'tomorrow'));
      expect(gone.detail, contains('today’s last one has gone'));
    });

    test('a bus only moves for a published time', () async {
      // Not on a day without service, nor when the dates are over.
      final days = [
        route(['07:30', '13:20'], label: 'Mon - Fri'),
      ];
      for (final now in [clock(12, 0, 19), clock(12, 0, 22)]) {
        final none = (await at(now, routes: days))!;
        expect(none.scene, JammieStopState.parked, reason: '$now');
        expect(none.minutes, isNull, reason: '$now');
      }
    });

    test('without a stop it asks for one', () async {
      final ask = (await at(clock(12, 0), routes: times, stop: ''))!;
      expect(ask.scene, JammieStopState.stops);
      expect(ask.title, 'Where do you get on?');
      expect(ask.time, isNull);
    });

    test('in the vacation it has the times from UCT’s PDFs', () async {
      final next = (await at(
        clock(9, 30, 23),
        stop: 'UC NORTH',
        sync: true,
        vacation: true,
      ))!;
      expect(next.scene, JammieStopState.coming);
      expect(next.time, isNotNull);
      expect(next.detail, isNot(contains('PDF')));
    });

    test('the other end of Upper Campus may still have one', () async {
      // A Sunday: nothing leaves from the South any more.
      final here = (await at(clock(9, 0, 27), stop: 'UC SOUTH', sync: true))!;
      expect(here.scene, isNot(JammieStopState.coming));
      expect(here.minutes, isNull);
      expect(
        here.detail,
        matches(RegExp(r'^From Upper Campus North today at \d\d:\d\d$')),
      );
    });

    test('a public holiday that UCT left out stays open', () async {
      final none = (await at(clock(9, 0, 26), stop: 'KRAMER', sync: true))!;
      expect(none.scene, JammieStopState.parked);
      expect(none.when, 'tomorrow');
      expect(none.detail, endsWith('public holiday today'));

      final gone = (await at(clock(20, 0, 26), stop: 'UC NORTH', sync: true))!;
      expect(gone.scene, JammieStopState.empty);
      expect(gone.detail, endsWith('the last listed one has gone'));
    });
  });

  // After the last stop of a table the bus goes on, and here the next round is
  // too far off to say where to.
  for (final (stop, time, title, detail) in [
    ('TUGWELL', '06:35', 'to Forest Hill', 'Route 5 · then 09:35'),
    ('FOREST HILL', '06:50', 'Route 5', 'the last one today'),
  ]) {
    testWidgets('A route’s name is never where it goes: $title', (
      tester,
    ) async {
      await tester.runAsync(loadGalleryFonts);
      final now = DateTime.utc(2026, 12, 17, 6, 20);
      final jammie = (await tester.runAsync(() async {
        final store = await VacationStore.open(
          VacationUct(),
          now: () => now.subtract(const Duration(hours: 2)),
          sheets: [
            ShuttleRoute(
              id: '5',
              number: '5',
              name: 'Claremont',
              notice: '14 - 20 DECEMBER 2026',
              sourceUrl: 'https://docs.google.com/spreadsheets/d/e/s/pubhtml',
              checkedAt: DateTime.utc(2026, 12, 14, 6),
              tabs: [
                Timetable(
                  label: 'Mon - Fri',
                  gid: '0',
                  rows: [
                    ['TUGWELL', 'FOREST HILL'],
                    ['06:35', '06:50'],
                    ['09:35', '09:50'],
                  ],
                ),
              ],
            ),
          ],
          saved: {
            'jammieStops': [stop],
          },
        );
        addTearDown(store.dispose);
        return JammieToday.of(store, now);
      }))!;
      expect((jammie.time, jammie.title, jammie.detail), (time, title, detail));
      expect(jammie.spoken, isNot(contains('Claremont')));

      for (final (width, text) in [(320.0, 2.0), (320.0, 1.0), (384.0, 1.0)]) {
        await _show(
          tester,
          _jammieTile(jammie),
          width: width,
          text: text,
          still: true,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.textContaining(title, findRichText: true),
          findsAtLeast(1),
          reason: '$width, $text',
        );
        expect(
          find.textContaining('Claremont', findRichText: true),
          findsNothing,
        );
        for (final words in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(JammieTile),
            matching: find.byType(RichText),
          ),
        )) {
          expect(words.didExceedMaxLines, isFalse);
        }
      }
    });
  }

  test('The bus is the closer the sooner it leaves', () {
    for (final width in [288.0, 328.0, 352.0, 700.0]) {
      final places = [
        for (var minutes = 0; minutes <= 30; minutes++)
          JammieRoad.front(minutes, width),
      ];
      for (var i = 1; i < places.length; i++) {
        expect(places[i], lessThan(places[i - 1]), reason: '$i, $width');
      }
      // One that is due is not mistaken for one with three minutes to go.
      expect(places[0] - places[3], greaterThan(40), reason: '$width');
      // However late it leaves, its front is out from behind the bush.
      expect(JammieRoad.front(300, width), places.last);
      expect(places.last, greaterThan(60));
      expect(JammieRoad.bay(width), lessThan(places.first));
    }
  });

  group('The scenes', () {
    testWidgets('move once and then stand still', (tester) async {
      await _show(tester, Column(children: [_jammieTile(), _libraryTile()]));
      final end = _end(tester);
      await tester.pump(const Duration(milliseconds: 100));
      final start = _painter<JammieBusPainter>(tester).front;
      expect(start, lessThan(end - 20));
      await tester.pump(const Duration(milliseconds: 500));
      final half = _painter<JammieBusPainter>(tester).front;
      expect(half, allOf(greaterThan(start), lessThanOrEqualTo(end)));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(_painter<JammieBusPainter>(tester).front, end);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('wait until they are seen', (tester) async {
      await _show(tester, _jammieTile(), above: 1200);
      await tester.pump(const Duration(seconds: 3));
      final waits = _painter<JammieBusPainter>(tester).front;
      expect(waits, lessThan(_end(tester) - 20));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(_painter<JammieBusPainter>(tester).front, _end(tester));
    });

    testWidgets('are there at once without motion', (tester) async {
      await _show(tester, _jammieTile(), still: true);
      expect(_painter<JammieBusPainter>(tester).front, _end(tester));
      expect(tester.hasRunningAnimations, isFalse);
      await _show(tester, _libraryTile(), still: true);
      expect(_painter<ReadingRoomPainter>(tester).open, isTrue);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('show no lights where nothing is open or runs', (tester) async {
      await _show(
        tester,
        _libraryTile(
          const LibrariesToday(
            title: 'All closed',
            detail: 'Main Library opens first, tomorrow at 08:30',
          ),
        ),
      );
      expect(_painter<ReadingRoomPainter>(tester).open, isFalse);
      await _show(
        tester,
        _jammieTile(
          const JammieToday(
            scene: JammieStopState.parked,
            title: 'No times now',
          ),
        ),
      );
      expect(_painter<JammieBusPainter>(tester).inService, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      // The road alone.
      await _show(
        tester,
        _jammieTile(
          const JammieToday(scene: JammieStopState.empty, title: 'to Tugwell'),
        ),
      );
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((paint) => paint.painter is JammieBusPainter),
        isEmpty,
      );
    });

    group('when a bus leaves', () {
      final due = DateTime.utc(2026, 10, 20, 13, 20);
      const name = 'Jammie from Tugwell';
      JammieToday bus(DateTime at, int minutes, {String stop = name}) =>
          JammieToday(
            scene: JammieStopState.coming,
            name: stop,
            title: 'to Upper Campus South',
            time: '13:20',
            at: at,
            minutes: minutes,
          );
      final next = bus(due.add(const Duration(minutes: 15)), 15);

      Future<ValueNotifier<JammieToday>> show(
        WidgetTester tester,
        JammieToday first, {
        bool still = false,
      }) async {
        final jammie = ValueNotifier(first);
        addTearDown(jammie.dispose);
        await _show(
          tester,
          ValueListenableBuilder(
            valueListenable: jammie,
            builder: (context, value, _) => _jammieTile(value),
          ),
          still: still,
        );
        await tester.pumpAndSettle();
        return jammie;
      }

      double front(WidgetTester tester) =>
          _painter<JammieBusPainter>(tester).front;

      testWidgets('it drives off, and then the next one comes', (tester) async {
        final jammie = await show(tester, bus(due, 0));
        final stop = front(tester);
        jammie.value = next;
        await tester.pump();
        expect(front(tester), closeTo(stop, 1));
        await tester.pump(const Duration(milliseconds: 2300));
        expect(front(tester), greaterThan(stop + 100));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        expect(front(tester), lessThan(stop));
        await tester.pumpAndSettle();
        expect(front(tester), lessThan(stop));
      });

      testWidgets('the road is empty after the last one', (tester) async {
        final jammie = await show(tester, bus(due, 0));
        jammie.value = JammieToday(
          scene: JammieStopState.empty,
          name: name,
          title: 'to Upper Campus South',
          at: due.add(const Duration(hours: 17)),
        );
        await tester.pump();
        expect(tester.hasRunningAnimations, isTrue);
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint && widget.painter is JammieBusPainter,
          ),
          findsNothing,
        );
      });

      testWidgets('nothing drives off without a reason or motion', (
        tester,
      ) async {
        // Another stop, and a phone that was put away.
        for (final (first, second) in [
          (bus(due, 0), bus(next.at!, 15, stop: 'Jammie from Rosebank')),
          (bus(due, 9), next),
        ]) {
          final jammie = await show(tester, first);
          jammie.value = second;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 2300));
          expect(front(tester), lessThan(_end(tester) + 1));
        }
        final jammie = await show(tester, bus(due, 0), still: true);
        jammie.value = next;
        await tester.pump();
        expect(tester.hasRunningAnimations, isFalse);
      });
    });

    testWidgets('the lamps go out when the last library closes', (
      tester,
    ) async {
      final libraries = ValueNotifier(_open);
      addTearDown(libraries.dispose);
      await _show(
        tester,
        ValueListenableBuilder(
          valueListenable: libraries,
          builder: (context, value, _) => _libraryTile(value),
        ),
      );
      List<bool> rooms() => [
        for (final paint in tester.widgetList<CustomPaint>(
          find.byType(CustomPaint),
        ))
          if (paint.painter case ReadingRoomPainter(:final open)) open,
      ];
      await tester.pumpAndSettle();
      expect(rooms(), [true]);
      libraries.value = const LibrariesToday(
        title: 'All closed',
        detail: 'The first open tomorrow at 08:00',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(rooms(), [false, true]);
      await tester.pumpAndSettle();
      expect(rooms(), [false]);
      libraries.value = _open;
      await tester.pumpAndSettle();
      expect(rooms(), [true]);
    });

    testWidgets('come closer while a finger is on the tile', (tester) async {
      double scale() => tester
          .widget<ScaleTransition>(
            find.descendant(
              of: find.byType(TilePicture),
              matching: find.byType(ScaleTransition),
            ),
          )
          .scale
          .value;
      await _show(tester, _libraryTile());
      await tester.pumpAndSettle();
      expect(scale(), 1);
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(TilePicture)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(scale(), greaterThan(1.02));
      // The page is scrolled.
      await finger.moveBy(const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(scale(), 1);
      await finger.up();

      await _show(tester, _libraryTile(), still: true);
      final still = await tester.startGesture(
        tester.getCenter(find.byType(TilePicture)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(scale(), 1);
      await still.cancel();
    });

    testWidgets('are painted again only for another light or place', (
      tester,
    ) async {
      final night = SceneLight.at(DateTime.utc(2026, 10, 20, 23), .dark);
      const state = JammieStopState.coming;
      final road = JammieRoadPainter(_light, state);
      expect(road.shouldRepaint(JammieRoadPainter(_light, state)), isFalse);
      expect(road.shouldRepaint(JammieRoadPainter(night, state)), isTrue);
      final bus = JammieBusPainter(_light, front: 100);
      expect(bus.shouldRepaint(JammieBusPainter(_light, front: 100)), isFalse);
      expect(bus.shouldRepaint(JammieBusPainter(_light, front: 101)), isTrue);
    });
  });

  testWidgets('Each tile is one button that says all of it', (tester) async {
    final semantics = tester.ensureSemantics();
    var opened = '';
    await _show(
      tester,
      Column(
        children: [
          _jammieTile(_coming, () => opened = 'jammie'),
          _libraryTile(_open, () => opened = 'libraries'),
        ],
      ),
      still: true,
    );
    for (final (tile, label) in [
      (
        'jammie',
        'Jammie from Tugwell. 13:20 in 12 min, to Upper Campus South. '
            'Route 1 · then 13:35 and 13:50',
      ),
      (
        'libraries',
        'Libraries. Main Library. Open until midnight. '
            'Until 22:00: Law, Health Sciences, Built Environment. '
            'Until 17:00: Music',
      ),
    ]) {
      final found = find.bySemanticsLabel(label);
      expect(found, findsOneWidget, reason: tile);
      final node = tester.getSemantics(found);
      expect(node.flagsCollection.isButton, isTrue, reason: tile);
      expect(node.childrenCount, 0, reason: tile);
      expect(
        node.getSemanticsData().hasAction(SemanticsAction.tap),
        isTrue,
        reason: tile,
      );
      await tester.tap(found);
      expect(opened, tile);
    }
    semantics.dispose();
  });

  testWidgets('The day of a bus stays beside its time', (tester) async {
    for (final width in [320.0, 360.0, 384.0]) {
      for (final text in [1.0, 2.0]) {
        for (final when in ['in 12 min', 'tomorrow', 'on Wednesday']) {
          double? top;
          for (final title in [
            'to Tugwell',
            'to Upper Campus South',
            'to Rochester House and Groote Schuur Hospital',
          ]) {
            final reason = '$when, $title at $width, $text';
            await _show(
              tester,
              _jammieTile(
                JammieToday(
                  scene: JammieStopState.empty,
                  name: 'Jammie from Forest Hill',
                  title: title,
                  time: '06:30',
                  when: when,
                  detail: 'Route 10 · today’s last one has gone',
                ),
              ),
              width: width,
              text: text,
              still: true,
            );
            expect(tester.takeException(), isNull, reason: reason);
            final line = find.text(
              '06:30  ${when.replaceAll(' ', '\u00A0')}',
              findRichText: true,
            );
            final words = tester.renderObject<RenderParagraph>(line);
            expect(words.didExceedMaxLines, isFalse, reason: reason);
            List<TextBox> boxes(int from, int to) => words.getBoxesForSelection(
              TextSelection(baseOffset: from, extentOffset: to),
            );
            final time = boxes(0, 5).first, day = boxes(7, 8).first;
            // Beside the time. In the largest text it may have to start the next
            // line, but never stands alone at the far end of one.
            final beside = (day.bottom - time.bottom).abs() <= 8 * text;
            expect(beside || text > 1 && day.left < 1, isTrue, reason: reason);
            if (beside) {
              expect(day.left - time.right, lessThan(20 * text));
            }
            // Where the bus goes changes nothing about where that stands.
            final at = tester.getTopLeft(line).dy;
            expect(at, top ??= at, reason: reason);
            expect(
              tester.getTopLeft(find.text(title)).dy,
              greaterThanOrEqualTo(tester.getBottomLeft(line).dy - .1),
              reason: reason,
            );
          }
        }
      }
    }
  });

  testWidgets('The words fit, and can be read', (tester) async {
    await tester.runAsync(loadGalleryFonts);
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x < y ? x : y) + .05);
    }

    for (final brightness in Brightness.values) {
      final paper = ridgeTheme(brightness).extension<RidgeColors>()!.surface;
      for (final (width, text) in [
        (320.0, 1.0), (320.0, 2.0), (360.0, 1.3), (384.0, 1.0), (840.0, 1.0), //
      ]) {
        await _show(
          tester,
          Column(children: [_jammieTile(), _libraryTile()]),
          width: width,
          text: text,
          brightness: brightness,
          still: true,
        );
        expect(tester.takeException(), isNull, reason: '$width, $text');
        for (final words in tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is JammieTile || widget is OpenNowTile,
            ),
            matching: find.byType(RichText),
          ),
        )) {
          expect(
            words.didExceedMaxLines,
            isFalse,
            reason: words.text.toPlainText(),
          );
          words.text.visitChildren((span) {
            final color = span.style?.color;
            if (span is TextSpan && span.text != null && color != null) {
              final icon =
                  span.style!.fontFamily?.contains('Phosphor') ?? false;
              expect(
                contrast(Color.alphaBlend(color, paper), paper),
                greaterThanOrEqualTo(icon ? 3 : 4.5),
                reason: '${span.text}, $brightness',
              );
            }
            return true;
          });
        }
      }
    }
  });
}
