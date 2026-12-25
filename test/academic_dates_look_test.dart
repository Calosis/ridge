import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/campus_info/year_chapters.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/campus_info/academic_dates_page.dart';
import 'package:ridge/features/campus_info/year_chapter_card.dart';
import 'package:ridge/features/campus_info/year_header.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/year/year_banner.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/campus_info_fixtures.dart';

/// The whole header, which itself is a sliver.
final _header = find
    .descendant(of: find.byType(YearHeader), matching: find.byType(ColoredBox))
    .first;

final _christmas = DateTime.utc(2026, 12, 25, 11, 10);

double _contrast(double a, double b) =>
    (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);

/// Everything painted inside [of], but no words.
Future<(ByteData, int)> _picture(WidgetTester tester, Finder of) async {
  final box = tester.getRect(of);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(-box.left, -box.top);
  for (final element
      in find
          .descendant(of: of, matching: find.byType(CustomPaint))
          .evaluate()) {
    final object = element.renderObject! as RenderCustomPaint;
    final painter = object.painter;
    if (painter == null) continue;
    final at = object.localToGlobal(Offset.zero);
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    painter.paint(canvas, object.size);
    canvas.restore();
  }
  late ByteData pixels;
  final wide = box.width.toInt();
  await tester.runAsync(() async {
    final image = await recorder.endRecording().toImage(
      wide,
      box.height.toInt(),
    );
    pixels = (await image.toByteData())!;
    image.dispose();
  });
  return (pixels, wide);
}

/// The words in [of] that can't be read well against the picture behind them.
/// With [calm] also those which have something else than sky around them.
Future<List<String>> _weak(
  WidgetTester tester,
  Finder of,
  String name, {
  bool calm = false,
}) async {
  final (pixels, wide) = await _picture(tester, of);
  final box = tester.getRect(of);
  final weak = <String>[];
  final texts = find.descendant(of: of, matching: find.byType(RichText));
  for (final element in texts.evaluate()) {
    final words = element.renderObject! as RenderParagraph;
    final at = words.localToGlobal(Offset.zero) - box.topLeft;
    final plain = words.text.toPlainText();
    // The tag stands on a colour of its own, and an icon isn't a word.
    if (plain == 'Now' || plain.codeUnitAt(0) > 0xE000) continue;
    words.text.visitChildren((span) {
      final style = span.style;
      final piece = (span as TextSpan).text;
      if (piece == null || piece.trim().isEmpty || style?.color == null) {
        return true;
      }
      final start = plain.indexOf(piece);
      final ink = style!.color!.computeLuminance();
      final needed = style.fontSize! >= 24 ? 3.0 : 4.5;
      final behind = <double>[];
      for (final line in words.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + piece.length),
      )) {
        final rect = line.toRect().shift(at).inflate(calm ? 6 : 0);
        for (var y = rect.top.floor(); y < rect.bottom; y += 2) {
          for (var x = rect.left.floor(); x < rect.right; x += 2) {
            if (x < 0 || x >= wide || y < 0) continue;
            final i = (y * wide + x) * 4;
            final paper = Color.fromARGB(
              255,
              pixels.getUint8(i),
              pixels.getUint8(i + 1),
              pixels.getUint8(i + 2),
            ).computeLuminance();
            behind.add(paper);
          }
        }
      }
      behind.sort();
      // Without the few pixels of a drop, a flake or a star that passes.
      final few = behind.length ~/ 60;
      final dark = behind[few], bright = behind[behind.length - 1 - few];
      final least = math.min(_contrast(ink, dark), _contrast(ink, bright));
      if (least < needed) {
        weak.add('$name: "${piece.trim()}" ${least.toStringAsFixed(1)}');
      }
      if (calm && _contrast(dark, bright) > 1.6) {
        weak.add(
          '$name: "${piece.trim()}" stands on something, '
          '${_contrast(dark, bright).toStringAsFixed(1)}',
        );
      }
      return true;
    });
  }
  return weak;
}

void main() {
  late CampusStore store;
  final saved = LiveStorage.memory();

  setUpAll(loadGalleryFonts);

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    required DateTime at,
    Size size = const Size(384, 832),
    double text = 1,
    bool still = false,
    Brightness brightness = Brightness.light,
    CampusWeatherKind? weather,
    EdgeInsets padding = const EdgeInsets.only(top: 44, bottom: 24),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ClockScope(
        clock: StoppedClock(at),
        child: MaterialApp(
          // Or the colours fade over.
          key: ValueKey((at, size, text, brightness, weather)),
          theme: ridgeTheme(brightness),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: padding,
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
            ),
            child: RidgeSkyScope(
              weather: weather,
              campusLight: true,
              child: page,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> read(
    WidgetTester tester, {
    DateTime? at,
    Map<String, http.Response Function()> instead = const {},
  }) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      store = CampusStore(
        await SharedPreferences.getInstance(),
        live: campusInfoLive(
          instead: {'academic-calendar': summerCalendar, ...instead},
          storage: instead.isEmpty ? saved : null,
          now: () => (at ?? _christmas).subtract(const Duration(hours: 2)),
        ),
      );
      await store.live.openAcademicYear();
    });
    addTearDown(store.dispose);
  }

  testWidgets('The name of every chapter stands in a calm sky', (tester) async {
    final weak = <String>[];
    for (final (name, first, last) in [
      ('30 August', DateTime.utc(2027, 8, 30), DateTime.utc(2027, 12, 17)),
      ('8 February', DateTime.utc(2027, 2, 8), DateTime.utc(2027, 3, 19)),
      ('30 March', DateTime.utc(2027, 3, 30), DateTime.utc(2027, 6, 7)),
      ('12 July', DateTime.utc(2027, 7, 12), DateTime.utc(2027, 8, 20)),
    ]) {
      for (final kind in [AcademicKind.quarter, AcademicKind.vacation]) {
        for (final brightness in Brightness.values) {
          for (final (width, now) in [
            (320.0, _christmas),
            (360.0, _christmas),
            (384.0, _christmas),
            (384.0, DateTime.utc(2028)),
            (700.0, _christmas),
          ]) {
            await show(
              tester,
              Scaffold(
                body: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    YearChapterCard(
                      chapter: YearChapter(
                        season: AcademicDate(
                          kind: kind,
                          name: 'Mid-term vacation',
                          first: first,
                          last: last,
                        ),
                        dates: const [],
                      ),
                      now: now,
                    ),
                  ],
                ),
              ),
              at: _christmas,
              size: Size(width, 500),
              brightness: brightness,
            );
            final banner = find.byWidgetPredicate(
              (widget) =>
                  widget is CustomPaint && widget.painter is YearBannerPainter,
            );
            for (final words in tester.renderObjectList<RenderParagraph>(
              find.descendant(of: banner, matching: find.byType(RichText)),
            )) {
              expect(
                words.localToGlobal(Offset(0, words.size.height)).dy -
                    tester.getTopLeft(banner).dy,
                lessThan(YearBannerPainter.words),
                reason: 'one line each at $width',
              );
            }
            weak.addAll(
              await _weak(
                tester,
                find.byType(YearChapterCard),
                '$name ${kind.name} ${brightness.name} $width $now',
                calm: true,
              ),
            );
          }
        }
      }
    }
    expect(weak, isEmpty, reason: weak.join('\n'));
  });

  testWidgets('The answer can be read at every hour, in every weather', (
    tester,
  ) async {
    final weak = <String>[];
    for (final (month, away) in const [(12, true), (7, false)]) {
      for (final brightness in Brightness.values) {
        for (final weather in [null, ...CampusWeatherKind.values]) {
          for (var minute = 0; minute < 24 * 60; minute += 45) {
            // Between dawn and dusk a sky without much change is enough.
            if (minute % 135 != 0 &&
                !(minute > 290 && minute < 510) &&
                !(minute > 1030 && minute < 1250)) {
              continue;
            }
            final at = DateTime.utc(2026, month, 25, 0, minute);
            await show(
              tester,
              CustomScrollView(
                slivers: [
                  YearHeader(
                    name: 'Academic dates',
                    place: (season: CapeSeason.on(at), away: away),
                    count: '128',
                    unit: 'days',
                    words: 'until supplementary exams',
                    detail: 'Wednesday 28 September',
                  ),
                ],
              ),
              at: at,
              brightness: brightness,
              weather: weather,
              still: true,
            );
            weak.addAll(
              await _weak(
                tester,
                _header,
                '${brightness.name} ${weather?.name} $at',
              ),
            );
          }
        }
      }
    }
    expect(weak, isEmpty, reason: weak.take(60).join('\n'));
  });

  testWidgets('On a wide screen the answer stands beside the mountain', (
    tester,
  ) async {
    final weak = <String>[];
    for (final size in const [
      Size(640, 360),
      Size(832, 384),
      Size(700, 900),
      Size(1100, 800),
      Size(1400, 900),
    ]) {
      for (final brightness in Brightness.values) {
        for (final hour in [0, 6, 7, 12, 18, 19, 20]) {
          for (final away in [false, true]) {
            final at = DateTime.utc(2027, 3, 25, hour, 20);
            await show(
              tester,
              CustomScrollView(
                slivers: [
                  YearHeader(
                    name: 'Academic dates',
                    place: (season: CapeSeason.on(at), away: away),
                    count: '128',
                    unit: 'days',
                    words: 'until supplementary exams',
                    detail: 'Wednesday 28 September',
                  ),
                ],
              ),
              at: at,
              size: size,
              brightness: brightness,
              still: true,
            );
            weak.addAll(
              await _weak(
                tester,
                _header,
                '${brightness.name} $size $hour $away',
                calm: true,
              ),
            );
          }
        }
      }
    }
    expect(weak, isEmpty, reason: weak.take(60).join('\n'));
  });

  testWidgets('Another choice is read from its first date on', (tester) async {
    await read(tester);
    await show(tester, AcademicDatesPage(store: store), at: _christmas);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1800));
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(RidgeChip, 'Exams');
    await tester.tap(chip);
    await tester.pumpAndSettle();
    final first = find.text('2027');
    expect(first.hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(first).dy,
      greaterThan(tester.getBottomLeft(chip).dy),
    );
  });

  testWidgets('And on the wall of the exam hall', (tester) async {
    for (final brightness in Brightness.values) {
      for (final hour in [3, 9, 14, 18, 22]) {
        for (final size in const [
          Size(320, 640),
          Size(384, 832),
          Size(832, 384),
          Size(1100, 900),
        ]) {
          final at = DateTime.utc(2027, 6, 3, hour);
          await show(
            tester,
            CustomScrollView(
              slivers: [
                YearHeader(
                  name: 'Academic dates',
                  place: (season: CapeSeason.on(at), away: false),
                  exams: true,
                  count: '15',
                  unit: 'days',
                  words: 'until the vacation',
                  detail: 'Wednesday 28 September',
                ),
              ],
            ),
            at: at,
            size: size,
            brightness: brightness,
            still: true,
          );
          expect(
            await _weak(
              tester,
              _header,
              '${brightness.name} $hour $size',
              calm: true,
            ),
            isEmpty,
          );
        }
      }
    }
  });

  testWidgets('Without motion everything is there at once', (tester) async {
    await read(tester);
    await show(
      tester,
      AcademicDatesPage(store: store),
      at: _christmas,
      still: true,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RidgeChip, 'Exams'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('Supplementary and deferred exams'), findsWidgets);
    expect(find.text('Christmas Day'), findsNothing);
  });

  testWidgets('A screen reader hears the answer first, then the year', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await read(tester);
    await show(
      tester,
      AcademicDatesPage(store: store),
      at: _christmas,
      still: true,
    );
    await tester.pumpAndSettle();
    final heard = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label.replaceAll('\n', ' '),
    ];
    expect(
      heard.take(12),
      containsAllInOrder([
        'Academic dates',
        '45 days until lectures start Monday 8 February',
        contains('All'),
        contains('Exams'),
        'Vacation, 19 December to 7 February, 7 weeks, now',
        'Earlier dates',
        'Christmas Day, Friday 25 December, today',
      ]),
    );
    semantics.dispose();
  });

  testWidgets('Today has one mark, and what runs says so', (tester) async {
    await read(tester);
    await show(tester, AcademicDatesPage(store: store), at: _christmas);
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsNothing);
    expect(find.byType(RidgeTag), findsOneWidget, reason: 'the vacation');
  });

  testWidgets('It is not painted again while it is scrolled', (tester) async {
    await read(tester);
    await show(tester, AcademicDatesPage(store: store), at: _christmas);
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(const Offset(190, 700));
    // Beyond where the header folds.
    for (var i = 0; i < 12; i++) {
      await finger.moveBy(const Offset(0, -60));
      await tester.pump(const Duration(milliseconds: 8));
    }
    final painted = <Type>[];
    debugOnProfilePaint = (object) {
      if (object case RenderCustomPaint(:final painter?)) {
        painted.add(painter.runtimeType);
      }
    };
    try {
      for (var i = 0; i < 6; i++) {
        await finger.moveBy(const Offset(0, -2));
        await tester.pump(const Duration(milliseconds: 8));
      }
      expect(painted, isEmpty);
    } finally {
      debugOnProfilePaint = null;
    }
    await finger.up();
    await tester.pumpAndSettle();
  });

  for (final (size, text) in const [
    (Size(320, 568), 1.0),
    (Size(320, 568), 2.0),
    (Size(280, 653), 1.3),
    (Size(384, 832), 2.0),
    (Size(832, 384), 1.0),
    (Size(832, 384), 2.0),
    (Size(1100, 800), 1.0),
  ]) {
    testWidgets('Nothing is cut at ${size.width}, $text', (tester) async {
      await read(tester);
      for (final at in [_christmas, DateTime.utc(2027, 6, 3, 15)]) {
        await show(
          tester,
          AcademicDatesPage(store: store),
          at: at,
          size: size,
          text: text,
          still: true,
        );
        await tester.pumpAndSettle();
        final list = find.byType(Scrollable).first;
        for (var i = 0; i < 40; i++) {
          expect(tester.takeException(), isNull);
          for (final words in tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(AcademicDatesPage),
              matching: find.byType(RichText),
            ),
          )) {
            expect(
              words.didExceedMaxLines,
              isFalse,
              reason: words.text.toPlainText(),
            );
          }
          final position = tester.state<ScrollableState>(list).position;
          if (position.pixels >= position.maxScrollExtent) break;
          position.jumpTo(
            (position.pixels + size.height * .8).clamp(
              0,
              position.maxScrollExtent,
            ),
          );
          await tester.pump();
        }
      }
    });
  }
}
