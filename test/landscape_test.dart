import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/landscape/campus_landscape_painter.dart';
import 'package:ridge/ui/landscape/celestial.dart';
import 'package:ridge/ui/landscape/landscape_clock.dart';
import 'package:ridge/ui/landscape/landscape_look.dart';
import 'package:ridge/ui/landscape/mountain_art.dart';
import 'package:ridge/ui/landscape/mountain_trace.dart';
import 'package:ridge/ui/landscape/sky_art.dart';
import 'package:ridge/ui/landscape/weather_art.dart';

import 'gallery/gallery.dart';
import 'gallery/landscape_headers.dart';

DateTime _at(double hour, {int month = 11, int day = 15}) =>
    DateTime.utc(2026, month, day, hour.floor(), (hour % 1 * 60).round());

LandscapeLook _look(
  DateTime date, {
  Brightness brightness = Brightness.light,
  CampusWeatherKind? weather,
}) => LandscapeLook(
  sky: CampusSky.at(date).forAppearance(brightness).forWeather(weather),
  light: MountainLight.at(date, weather),
  canvas: brightness == Brightness.light
      ? RidgeColors.day.canvas
      : RidgeColors.night.canvas,
  weather: weather,
);

LandscapeScene _scene(
  DateTime date, {
  Brightness brightness = Brightness.light,
  CampusWeatherKind? weather,
  double height = 320,
  LandscapeView view = LandscapeView.today,
  List<Rect> words = const [],
}) => LandscapeScene(
  look: _look(date, brightness: brightness, weather: weather),
  date: date,
  height: height,
  pan: LandscapePan.still(view),
  words: words,
);

double _contrast(double a, double b) =>
    (math.max(a, b) + .05) / (math.min(a, b) + .05);

/// The contrast of the words with everything the landscape paints under them.
/// The lowest twentieth is left out: the tip of a peak or a drop of rain may
/// pass behind part of a letter.
Future<double> _worstContrast(LandscapeScene scene, _Layout layout) async {
  final size = layout.size;
  final bottom = layout.words.map((r) => r.bottom).reduce(math.max);
  final columns = (size.width / 4).ceil(), rows = (bottom / 4).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(.25);
  final clock = LandscapeClock.at(scene.date.hour * 170 + 2.4);
  for (final painter in [
    SkyPainter(scene),
    CloudPainter(scene, clock: clock),
    MountainPainter(scene),
    ForegroundPainter(scene, clock: clock),
  ]) {
    canvas.save();
    painter.paint(canvas, size);
    canvas.restore();
  }
  final image = recorder.endRecording().toImageSync(columns, rows);
  final bytes = (await image.toByteData())!;
  image.dispose();
  final ink = scene.look.sky.text.computeLuminance();
  var worst = double.infinity;
  for (final rect in layout.words) {
    final ratios = <double>[
      for (var y = rect.top ~/ 4; y < math.min(rect.bottom / 4, rows); y++)
        for (var x = rect.left ~/ 4; x < math.min(rect.right / 4, columns); x++)
          if ((y * columns + x) * 4 case final at)
            _contrast(
              ink,
              Color.fromARGB(
                255,
                bytes.getUint8(at),
                bytes.getUint8(at + 1),
                bytes.getUint8(at + 2),
              ).computeLuminance(),
            ),
    ]..sort();
    if (ratios.isEmpty) continue;
    worst = math.min(worst, ratios[ratios.length ~/ 20]);
  }
  return worst;
}

/// Where a real header has its words and buttons, in the landscape behind it.
typedef _Layout = ({Size size, List<Rect> words, List<Rect> buttons});

Future<_Layout> _layout(
  WidgetTester tester,
  LandscapePage page,
  String device,
) async {
  tester.view.physicalSize = galleryDevices[device]!.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: LandscapeHeader(
        page,
        key: ValueKey((page, device)),
        device: device,
        // The longest greeting.
        date: _at(14),
        still: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
  final scene = tester.getRect(find.byType(CampusLandscape));
  bool words(Widget widget) =>
      widget is RichText &&
      RegExp(r'\w{2}').hasMatch(widget.text.toPlainText());
  List<Rect> rects(Finder finder) => [
    for (final element in finder.evaluate())
      tester
          .getRect(find.byWidget(element.widget))
          .shift(-scene.topLeft)
          .intersect(Offset.zero & scene.size),
  ];
  return (
    size: scene.size,
    words: rects(find.byWidgetPredicate(words)),
    buttons: rects(find.byType(RidgeRoundButton)),
  );
}

void main() {
  group('The sky over Cape Town', () {
    test('The sun passes through the north and follows the season', () {
      final summer = capeTownSunPosition(_at(12.8, month: 12, day: 21));
      final winter = capeTownSunPosition(_at(12.8, month: 6, day: 21));
      expect(summer.altitude, closeTo(79.5, 1));
      expect(winter.altitude, closeTo(32.6, 1));
      expect(math.min(winter.bearing, 360 - winter.bearing), lessThan(5));

      final rise = capeTownSun(_at(12));
      expect(capeTownSunPosition(_at(rise.rise)).altitude, closeTo(-.8, .4));
      expect(capeTownSunPosition(_at(8)).bearing, inInclusiveRange(60, 120));
      expect(capeTownSunPosition(_at(17)).bearing, inInclusiveRange(240, 300));
    });

    test('The moon keeps its real phase', () {
      double off(DateTime date, double phase) {
        final d = (moonPhase(date) - phase).abs();
        return math.min(d, 1 - d);
      }

      // The eclipses of 8 April 2024 (new) and 14 March 2025 (full), in SAST.
      expect(off(DateTime.utc(2024, 4, 8, 20, 21), 0), lessThan(.03));
      expect(off(DateTime.utc(2025, 3, 14, 8, 55), .5), lessThan(.03));
    });

    test('Morning lights the eastern faces and evening the western ones', () {
      final morning = MountainLight.at(_at(7.5), null);
      final evening = MountainLight.at(_at(18.5), null);
      expect(morning.eastSteep, greaterThan(.1));
      expect(morning.westSteep, lessThan(0));
      expect(morning.rim, lessThan(0));
      expect(evening.westSteep, greaterThan(.1));
      expect(evening.eastSteep, lessThan(0));
      expect(evening.rim, greaterThan(0));
    });

    test('City lights come on at dusk and go off after sunrise', () {
      expect(MountainLight.at(_at(12), null).city, 0);
      final dusk = MountainLight.at(_at(19.6), null).city;
      expect(dusk, inExclusiveRange(0, 1));
      expect(MountainLight.at(_at(23), null).city, 1);
    });
  });

  test(
    'Text over the sky stays readable at every hour, in every weather',
    () async {
      const size = Size(400, 320);
      var worst = double.infinity, where = '';
      for (final brightness in Brightness.values) {
        for (final weather in CampusWeatherKind.values) {
          for (var hour = 0.0; hour < 24; hour += .5) {
            final scene = _scene(
              _at(hour),
              brightness: brightness,
              weather: weather,
            );
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder)..scale(.25);
            canvas.save();
            SkyPainter(scene).paint(canvas, size);
            canvas.restore();
            final clock = LandscapeClock.at(hour * 170);
            CloudPainter(scene, clock: clock).paint(canvas, size);
            final image = recorder.endRecording().toImageSync(100, 80);
            final bytes = (await image.toByteData())!;
            image.dispose();
            final ink = scene.look.sky.text.computeLuminance();
            final ratios = <double>[
              // Behind the greeting and the weather line.
              for (var y = 9; y < 46; y += 2)
                for (var x = 5; x < 62; x += 2)
                  () {
                    final at = (y * 100 + x) * 4;
                    final paper = Color.fromARGB(
                      255,
                      bytes.getUint8(at),
                      bytes.getUint8(at + 1),
                      bytes.getUint8(at + 2),
                    ).computeLuminance();
                    return _contrast(ink, paper);
                  }(),
            ]..sort();
            // The odd star may shine through a letter.
            final low = ratios[ratios.length ~/ 50];
            if (low < worst) {
              worst = low;
              where = '$brightness $weather $hour';
            }
          }
        }
      }
      expect(worst, greaterThanOrEqualTo(4.5), reason: where);
    },
  );

  test('The sun and moon stay clear of the words', () {
    for (final month in [6, 9, 12]) {
      for (var hour = 0.0; hour < 24; hour += .25) {
        final date = _at(hour, month: month);
        for (final width in [320.0, 400.0]) {
          final today = SkyPainter(_scene(date)).place(Size(width, 320));
          // Beside the greeting, or low enough to be behind the mountain.
          expect(
            today.dx - 13 > width * .62 || today.dy - 13 > 320 * .58,
            isTrue,
            reason: 'greeting: $width $month $hour $today',
          );
          final tab = SkyPainter(
            _scene(date, height: 199, view: LandscapeView.hub),
          ).place(Size(width, 199));
          expect(
            tab.dx - 13 > width * .5 || tab.dy - 13 > 97,
            isTrue,
            reason: 'title: $width $month $hour $tab',
          );
        }
      }
    }
  });

  group('On every phone and tablet', () {
    // The test font is much wider than the real ones.
    setUpAll(() async {
      for (final font in [RidgeType.family, RidgeType.serif]) {
        final loader = FontLoader(font)
          ..addFont(rootBundle.load('assets/fonts/$font.ttf'));
        await loader.load();
      }
    });

    for (final device in galleryDevices.keys) {
      testWidgets('The words stay readable on $device', (tester) async {
        var worst = double.infinity, where = '';
        for (final page in LandscapePage.values) {
          final layout = await _layout(tester, page, device);
          expect(layout.words, isNotEmpty);
          for (final brightness in Brightness.values) {
            for (final weather in const [
              CampusWeatherKind.clear,
              CampusWeatherKind.partlyCloudy,
              CampusWeatherKind.overcast,
              CampusWeatherKind.fog,
              CampusWeatherKind.rain,
              CampusWeatherKind.thunderstorm,
            ]) {
              for (final hour in const [
                0.0, 5.0, 5.5, 6.0, 7.5, 9.0, 12.5, //
                16.0, 17.5, 18.5, 19.0, 19.5, 20.0,
              ]) {
                final scene = _scene(
                  _at(hour),
                  brightness: brightness,
                  weather: weather,
                  height: layout.size.height,
                  view: page.view,
                  words: [...layout.words, ...layout.buttons],
                );
                final low = await tester.runAsync(
                  () => _worstContrast(scene, layout),
                );
                if (low! < worst) {
                  worst = low;
                  where = '${page.name} ${brightness.name} $weather $hour';
                }
              }
            }
          }
        }
        expect(worst, greaterThanOrEqualTo(4.5), reason: where);
      });

      testWidgets('Sun, moon and stars keep clear of the words on $device', (
        tester,
      ) async {
        for (final page in LandscapePage.values) {
          final layout = await _layout(tester, page, device);
          final size = layout.size;
          final taken = [...layout.words, ...layout.buttons];
          for (final star in StarField.of(size, taken).places(size, taken)) {
            expect(
              taken.any((rect) => rect.contains(star)),
              isFalse,
              reason: '${page.name} star $star',
            );
          }
          for (final month in const [6, 9, 12]) {
            for (var hour = 0.0; hour < 24; hour += .25) {
              final at = SkyPainter(
                _scene(
                  _at(hour, month: month),
                  height: size.height,
                  view: page.view,
                  words: taken,
                ),
              ).place(size);
              for (final rect in taken) {
                final nearest = Offset(
                  at.dx.clamp(rect.left, rect.right),
                  at.dy.clamp(rect.top, rect.bottom),
                );
                expect(
                  (nearest - at).distance,
                  greaterThanOrEqualTo(SkyArt.sunRadius),
                  reason: '${page.name} month $month $hour $at $rect',
                );
              }
            }
          }
        }
      });
    }

    test('A changing width moves the scene smoothly', () {
      for (final view in const [
        LandscapeView.today,
        LandscapeView.schedule,
        LandscapeView.amathuba,
        LandscapeView.hub,
      ]) {
        for (final height in [
          132.0,
          152.0,
          168.0,
          176.0,
          211.0,
          240.0,
          385.0,
        ]) {
          LandscapeFrame at(double width) =>
              LandscapeFrame(Size(width, height), height, view);
          for (var width = 320.0; width < 1400; width++) {
            final a = at(width), b = at(width + 1);
            // Nothing in view may jump while a window is dragged wider.
            for (final x in const [268, 390, 588]) {
              expect(
                (b.left + x * b.scale) - (a.left + x * a.scale),
                inInclusiveRange(-7, 7),
                reason: '$height $width',
              );
            }
            expect(b.summit - a.summit, inInclusiveRange(-3, 3));
          }
        }
      }
    });

    test('A resize keeps the stars it has', () {
      const words = [Rect.fromLTRB(20, 40, 200, 80)];
      final fields = {
        for (var width = 640.0; width < 896; width++)
          StarField.of(Size(width, 188), words),
      };
      expect(fields, hasLength(4));
    });
  });

  group('The mountain', () {
    double top(MassifTrace trace, double x) {
      final line = tracePoints(trace.skyline);
      final i = line.indexWhere((p) => p.dx >= x);
      return -line[i].dy;
    }

    test('Is Table Mountain: flat, between two lower or sharper peaks', () {
      final plateau = [
        for (var x = 325.0; x < 460; x += 5) top(MountainTrace.table, x),
      ];
      expect(plateau.reduce(math.max) - plateau.reduce(math.min), lessThan(6));
      Offset summit(MassifTrace trace) =>
          tracePoints(trace.skyline).reduce((a, b) => a.dy < b.dy ? a : b);
      final devil = summit(MountainTrace.devilsPeak);
      final lion = summit(MountainTrace.lionsHead);
      expect(devil.dx, lessThan(318));
      expect(lion.dx, greaterThan(463));
      expect(-devil.dy, closeTo(plateau.first, 6));
      expect(-lion.dy / plateau.last, closeTo(669 / 1067, .1));
    });

    test('Keeps its proportions and stays in the picture at any size', () {
      for (final width in [320.0, 360.0, 412.0, 600.0, 900.0]) {
        for (final height in [150.0, 190.0, 320.0, 420.0, 560.0]) {
          for (final view in const [
            LandscapeView.today,
            LandscapeView.schedule,
            LandscapeView.amathuba,
            LandscapeView.hub,
          ]) {
            final frame = LandscapeFrame(Size(width, height), height, view);
            expect(frame.summit, greaterThan(height * .25));
            expect(frame.summit, lessThan(frame.shore - 24));
            final subject = switch (view) {
              LandscapeView.schedule => 268, // Devil's Peak
              LandscapeView.hub => 588, // Lion's Head
              _ => 390, // The middle of the table
            };
            expect(
              frame.left + subject * frame.scale,
              inInclusiveRange(width * .3, width * .8),
              reason: '$width $height $subject',
            );
          }
        }
      }
    });

    test('Leaves room for the title of a tab', () {
      // A status bar of 47, the bar of 56 with the title in it, and the fold.
      const height = 199.0, below = 97.0;
      for (final (view, right) in const [
        (LandscapeView.schedule, 140),
        (LandscapeView.amathuba, 180),
        (LandscapeView.hub, 90),
      ]) {
        for (final width in [360.0, 412.0]) {
          final frame = LandscapeFrame(Size(width, height), height, view);
          for (final trace in const [
            MountainTrace.apostles,
            MountainTrace.table,
            MountainTrace.devilsPeak,
            MountainTrace.lionsHead,
            MountainTrace.signalHill,
          ]) {
            for (final p in tracePoints(trace.skyline)) {
              final x = frame.left + p.dx * frame.scale;
              if (x < 20 || x > right) continue;
              expect(
                frame.horizon + p.dy * frame.scale,
                greaterThan(below),
                reason: '$right $width $x',
              );
            }
          }
        }
      }
    });

    test('An overscroll adds sky without moving the mountain', () {
      const view = LandscapeView.today;
      final rest = LandscapeFrame(const Size(400, 320), 320, view);
      final pulled = LandscapeFrame(const Size(400, 400), 320, view);
      expect(pulled.scale, rest.scale);
      expect(pulled.summit - rest.summit, closeTo(80, .001));
    });

    test('Ends in a straight line, at any height and width', () async {
      for (final (width, height) in [
        (400, 188.0),
        (400, 195.4),
        (1366, 240.7),
        (400, 320.0),
      ]) {
        for (final brightness in Brightness.values) {
          final scene = _scene(
            _at(19.5),
            brightness: brightness,
            weather: CampusWeatherKind.thunderstorm,
            height: height,
            view: LandscapeView.amathuba,
          );
          final page = scene.look.canvas;
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder)..drawColor(page, BlendMode.src);
          for (final painter in [
            SkyPainter(scene),
            CloudPainter(scene),
            MountainPainter(scene),
            ForegroundPainter(scene),
          ]) {
            canvas.save();
            painter.paint(canvas, Size(width.toDouble(), height));
            canvas.restore();
          }
          final image = recorder.endRecording().toImageSync(width, 330);
          final bytes = (await image.toByteData())!;
          image.dispose();
          bool plain(int x, int y) {
            final at = (y * width + x) * 4;
            return bytes.getUint8(at) == (page.r * 255).round() &&
                bytes.getUint8(at + 1) == (page.g * 255).round();
          }

          for (var x = 0; x < width; x += 20) {
            final reason = '$width $height $brightness $x';
            // Land up to the edge, and the page right below it.
            expect(plain(x, height.floor() - 1), isFalse, reason: reason);
            expect(plain(x, height.ceil()), isTrue, reason: reason);
          }
        }
      }
    });

    test('Is painted once for a look and shared', () {
      final a = MountainArt.of(_look(_at(9)));
      expect(MountainArt.of(_look(_at(9))), same(a));
      expect(MountainArt.of(_look(_at(18))), isNot(same(a)));
    });

    test('The small contour fits its box', () {
      final bounds = mountainContour().getBounds();
      expect(bounds.left, closeTo(0, .1));
      expect(bounds.right, closeTo(400, .1));
      expect(bounds.top, inInclusiveRange(10, 40));
      expect(bounds.bottom, inInclusiveRange(80, 100));
    });
  });

  group('Life in the landscape', () {
    Widget page({
      LandscapeView view = LandscapeView.today,
      bool still = false,
      bool active = true,
      CampusWeatherKind? weather = CampusWeatherKind.partlyCloudy,
      double parallax = 0,
    }) => MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: TickerMode(
          enabled: active,
          child: Align(
            alignment: Alignment.topCenter,
            child: CampusLandscape(
              date: _at(21),
              height: 320,
              view: view,
              weather: weather,
              parallax: parallax,
              child: const SizedBox(),
            ),
          ),
        ),
      ),
    );

    T painter<T extends CustomPainter>(WidgetTester tester) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<T>()
        .single;

    testWidgets('Clouds move on a slow clock and never repaint the mountain', (
      tester,
    ) async {
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      var clouds = 0, mountain = 0;
      void cloud() => clouds++;
      void rock() => mountain++;
      final moving = painter<CloudPainter>(tester)..addListener(cloud);
      final still = painter<MountainPainter>(tester)..addListener(rock);
      await tester.pump(const Duration(seconds: 2));
      expect(clouds, 10);
      expect(mountain, 0);
      moving.removeListener(cloud);
      still.removeListener(rock);
      await tester.pumpAndSettle();
    });

    testWidgets('Everything rests with reduced motion or on a hidden tab', (
      tester,
    ) async {
      for (final (still, active) in [(true, true), (false, false)]) {
        await tester.pumpWidget(page(still: still, active: active));
        await tester.pumpAndSettle();
        expect(painter<CloudPainter>(tester).clock, isNull);
        final before = LandscapeClock.instance.seconds;
        await tester.pump(const Duration(seconds: 5));
        expect(LandscapeClock.instance.seconds, before);
      }
    });

    testWidgets('its clock rests while Ridge is not on the screen', (
      tester,
    ) async {
      final clock = LandscapeClock.instance;
      void listen() {}
      clock.addListener(listen);
      addTearDown(() {
        clock.removeListener(listen);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      });
      expect(clock.runs, isTrue);

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      final before = clock.seconds;
      await tester.pump(const Duration(seconds: 3));
      expect(clock.runs, isFalse);
      expect(clock.seconds, before);

      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(clock.seconds, greaterThan(before));

      clock.removeListener(listen);
      expect(clock.runs, isFalse);
    });

    testWidgets('A new view pans there and settles', (tester) async {
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.pumpWidget(page(view: LandscapeView.hub));
      await tester.pump(const Duration(milliseconds: 200));
      final pan = painter<MountainPainter>(tester).scene.pan;
      expect(pan.progress, inExclusiveRange(0, 1));
      // Near layers lead the far ones, and all of them end up together.
      expect(pan.at(0).center, greaterThan(pan.at(Massif.apostles.lag).center));
      await tester.pump(const Duration(milliseconds: 520));
      final end = painter<MountainPainter>(tester).scene.pan;
      expect(end.at(0), LandscapeView.hub);
      expect(end.at(Massif.apostles.lag), LandscapeView.hub);
      await tester.pumpAndSettle();
    });

    testWidgets('A pan that is interrupted carries on from where it was', (
      tester,
    ) async {
      await tester.pumpWidget(page());
      await tester.pumpWidget(page(view: LandscapeView.hub));
      await tester.pump(const Duration(milliseconds: 150));
      final halfway = painter<MountainPainter>(tester).scene.pan.at(0);
      await tester.pumpWidget(page(view: LandscapeView.schedule));
      final next = painter<MountainPainter>(tester).scene.pan.at(0);
      expect(next.center, closeTo(halfway.center, .001));
      await tester.pumpAndSettle();
    });

    testWidgets('Reduced motion changes the view without a pan', (
      tester,
    ) async {
      await tester.pumpWidget(page(still: true));
      await tester.pumpWidget(page(still: true, view: LandscapeView.hub));
      expect(painter<MountainPainter>(tester).scene.pan.progress, 1);
    });

    test('Lightning is rare and soft', () {
      final strikes = <double>[];
      var before = 0.0;
      for (var tick = 0; tick < 5 * 600; tick++) {
        final now = Lightning.glow(tick * .2);
        // It never jumps from dark to full in one step.
        expect(now - before, lessThanOrEqualTo(.51));
        if (now > 0 && before == 0) strikes.add(tick * .2);
        before = now;
      }
      expect(strikes.length, greaterThan(30));
      for (var i = 1; i < strikes.length; i++) {
        expect(strikes[i] - strikes[i - 1], greaterThan(8));
      }
    });

    testWidgets('Rain falls with the clock, and hangs still without it', (
      tester,
    ) async {
      final scene = _scene(_at(13), weather: CampusWeatherKind.rain);
      Future<List<int>> frame(double? seconds) async {
        final recorder = ui.PictureRecorder();
        ForegroundPainter(
          scene,
          clock: seconds == null ? null : LandscapeClock.at(seconds),
        ).paint(Canvas(recorder), const Size(400, 320));
        final image = recorder.endRecording().toImageSync(400, 150);
        final bytes = (await image.toByteData())!;
        image.dispose();
        return bytes.buffer.asUint8List();
      }

      await tester.runAsync(() async {
        expect(await frame(1), isNot(await frame(1.2)));
        expect(await frame(null), await frame(null));
      });

      await tester.pumpWidget(page(weather: CampusWeatherKind.thunderstorm));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        page(weather: CampusWeatherKind.thunderstorm, still: true),
      );
      expect(painter<ForegroundPainter>(tester).clock, isNull);
    });

    testWidgets('Turning the device keeps the pictures and starts nothing', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.view.physicalSize = const Size(412, 892);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      final look = painter<MountainPainter>(tester).scene.look;
      final art = MountainArt.of(look);
      for (var step = 0; step <= 20; step++) {
        tester.view.physicalSize = Size(412 + step * 24, 892 - step * 24);
        await tester.pump();
        final scene = painter<MountainPainter>(tester).scene;
        expect(scene.look, same(look));
        expect(scene.pan.progress, 1);
        expect(MountainArt.of(scene.look), same(art));
        expect(tester.binding.transientCallbackCount, 0);
      }
    });

    testWidgets('Scrolling repaints from the same pictures', (tester) async {
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      final look = painter<MountainPainter>(tester).scene.look;
      final art = MountainArt.of(look);
      await tester.pumpWidget(page(parallax: 60));
      final scrolled = painter<MountainPainter>(tester).scene;
      expect(scrolled.parallax, 60);
      expect(scrolled.look, same(look));
      expect(MountainArt.of(scrolled.look), same(art));
    });
  });
}
