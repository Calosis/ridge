import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/student/results_chart.dart';
import 'package:ridge/features/student/results_range.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/range/range_art.dart';
import 'package:ridge/ui/landscape/range/range_painters.dart';
import 'package:ridge/ui/landscape/sky_art.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/campus_info_fixtures.dart' show StoppedClock;
import 'support/results_years.dart';

final _noon = DateTime.utc(2026, 12, 28, 11, 10);

Finder _painted<T>() =>
    find.byWidgetPredicate((w) => w is CustomPaint && w.painter is T);

T _painter<T>(WidgetTester tester) =>
    tester.widget<CustomPaint>(_painted<T>()).painter! as T;

RangeArt _art(WidgetTester tester) => _painter<RangePainter>(tester).art;

/// How high the peak of [code] stands, in pixels.
double? _high(WidgetTester tester, String code) {
  final art = _art(tester);
  return art
      .mountains[art.peaks.indexWhere((peak) => peak.seed == code)]
      ?.height;
}

/// The button of a course, not the answer about it.
Finder _peak(String title) => find.byWidgetPredicate(
  (w) => w is RidgePress && (w.label ?? '').startsWith('$title, '),
);

double _contrast(double a, double b) =>
    (math.max(a, b) + .05) / (math.min(a, b) + .05);

/// The words on the sky that can't be read well against what is painted there.
Future<List<String>> _weak(WidgetTester tester, String name) async {
  final sky = tester.getRect(_painted<RangeSkyPainter>());
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..translate(-sky.left, -sky.top);
  for (final finder in [
    _painted<RangeSkyPainter>(),
    _painted<RangePainter>(),
  ]) {
    final object = tester.renderObject<RenderCustomPaint>(finder);
    final at = object.localToGlobal(Offset.zero);
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    object.painter!.paint(canvas, object.size);
    canvas.restore();
  }
  final picture = recorder.endRecording();
  final wide = sky.width.toInt();
  late ByteData pixels;
  await tester.runAsync(() async {
    final image = await picture.toImage(wide, sky.height.toInt());
    pixels = (await image.toByteData())!;
    image.dispose();
  });
  picture.dispose();

  final weak = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final words = element.renderObject! as RenderParagraph;
    final at = words.localToGlobal(Offset.zero) - sky.topLeft;
    if (at.dy + words.size.height > sky.height) continue;
    if (element.findAncestorWidgetOfExactType<AnimatedOpacity>()?.opacity ==
        0) {
      continue;
    }
    final plain = words.text.toPlainText();
    words.text.visitChildren((span) {
      final piece = (span as TextSpan).text;
      if (piece == null || piece.trim().isEmpty) return true;
      final start = plain.indexOf(piece);
      final ink = span.style!.color!.computeLuminance();
      final behind = <double>[];
      for (final line in words.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + piece.length),
      )) {
        final box = line.toRect().shift(at);
        // Digits have nothing under their line, and there the summit begins.
        final rect = RegExp(r'^[\d.]+$').hasMatch(piece)
            ? Rect.fromLTRB(
                box.left,
                box.top,
                box.right,
                box.bottom - box.height * .22,
              )
            : box;
        for (var y = rect.top.floor(); y < rect.bottom; y += 2) {
          for (var x = rect.left.floor(); x < rect.right; x += 2) {
            if (x < 0 || x >= wide || y < 0) continue;
            final i = (y * wide + x) * 4;
            behind.add(
              Color.fromARGB(
                255,
                pixels.getUint8(i),
                pixels.getUint8(i + 1),
                pixels.getUint8(i + 2),
              ).computeLuminance(),
            );
          }
        }
      }
      if (behind.isEmpty) return true;
      behind.sort();
      // Without the few pixels of a drop that falls past.
      final few = behind.length ~/ 60;
      final least = math.min(
        _contrast(ink, behind[few]),
        _contrast(ink, behind[behind.length - 1 - few]),
      );
      if (least < 4.5) {
        weak.add('$name: "${piece.trim()}" ${least.toStringAsFixed(1)}');
      }
      return true;
    });
  }
  return weak;
}

void main() {
  setUpAll(loadGalleryFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(
    WidgetTester tester,
    List<CourseResult> results, {
    double width = 344,
    double text = 1,
    bool still = false,
    bool settle = true,
    DateTime? at,
    CampusWeatherKind? weather,
    Brightness brightness = Brightness.light,
    String? chosen,
    ValueChanged<String?>? onChosen,
  }) async {
    tester.view
      ..physicalSize = Size(width + 40, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
            ),
            child: ClockScope(
              clock: StoppedClock(at ?? _noon),
              child: RidgeSkyScope(
                weather: weather,
                campusLight: true,
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ResultsRange(
                      results: results,
                      chosen: chosen,
                      onChosen: onChosen,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  group('The average', () {
    test('is cut and never rounded up into the next class', () {
      final marks = [
        for (final mark in ['74.96', '74.96']) result('CSC1015F', 'A', mark),
      ];
      expect(ResultsRange.average(marks), 74.9);
    });

    test('counts numbers only', () {
      expect(ResultsRange.average(resultYears['seven']!), 77.6);
      expect(ResultsRange.average(resultYears['none']!), isNull);
      expect(ResultsRange.average(resultYears['passes']!), isNull);
    });
  });

  group('The mountains', () {
    testWidgets('are as high as their marks, in every year alike', (
      tester,
    ) async {
      await show(tester, resultYears['seven']!);
      final one = _high(tester, 'INF2008F')! / 84;
      for (final (code, mark) in [
        ('CSC2001F', 78),
        ('CSC2002S', 71),
        ('CSC2046S', 81),
        ('INF2010S', 74),
      ]) {
        expect(
          _high(tester, code)! / mark,
          moreOrLessEquals(one),
          reason: code,
        );
      }
      for (final (year, code, mark) in [
        ('low', 'MAM1000W', 38),
        ('low', 'STA1000S', 71),
        ('one', 'CSC1010H', 75),
        ('twelve', 'CSC1015F', 88),
      ]) {
        await show(tester, resultYears[year]!);
        expect(
          _high(tester, code)! / mark,
          moreOrLessEquals(one),
          reason: year,
        );
      }
    });

    testWidgets('are drawn up to that height', (tester) async {
      await show(tester, resultYears['low']!);
      final art = _art(tester);
      for (final (i, mountain) in art.mountains.indexed) {
        expect(
          -mountain!.outline.getBounds().top,
          moreOrLessEquals(mountain.height, epsilon: 1),
          reason: art.peaks[i].seed,
        );
      }
    });

    testWidgets('stand in the order of the list, the lower ones in front', (
      tester,
    ) async {
      await show(tester, resultYears['low']!);
      final art = _art(tester);
      expect(
        [for (final peak in art.peaks) peak.seed],
        [for (final course in resultYears['low']!) course.code],
      );
      expect(art.peaks[art.order.last].seed, 'MAM1000W');
    });

    testWidgets('leave their place empty while there is no mark', (
      tester,
    ) async {
      await show(tester, resultYears['seven']!);
      expect(_high(tester, 'PHI2043S'), isNull);
      expect(_art(tester).mountains, contains(null));
      expect(find.text('0'), findsNothing);
      expect(find.text('1 not released yet, 1 without a number'), findsOne);
      // A pass without a number has no height, and no place here.
      expect(find.text('2004Z'), findsNothing);

      await show(tester, resultYears['low']!);
      expect(_art(tester).mountains, isNot(contains(null)));
    });

    testWidgets('a mark of nothing is still a hill', (tester) async {
      await show(tester, [
        result('MAM1000W', 'Mathematics 1', '0'),
        result('CSC1015F', 'Computer science 1015', '100'),
      ]);
      expect(_high(tester, 'MAM1000W'), greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a year without any mark says so', (tester) async {
    await show(tester, resultYears['none']!);
    expect(find.text('No marks yet'), findsOne);
    expect(find.text('4 not released yet'), findsOne);
    expect(find.textContaining('range'), findsNothing);
    expect(_art(tester).order, isEmpty);
  });

  testWidgets('a year of passes without numbers draws nothing', (tester) async {
    expect(ResultsRange.shows(resultYears['passes']!), isFalse);
    expect(ResultsRange.shows(resultYears['none']!), isTrue);
    await show(tester, resultYears['passes']!);
    expect(find.byType(RidgeCard), findsNothing);
    await show(tester, const []);
    expect(find.byType(RidgeCard), findsNothing);
  });

  group('A tap', () {
    testWidgets('brings a mark into the sky, and again the average', (
      tester,
    ) async {
      await show(tester, resultYears['seven']!);
      expect(find.textContaining('77.6'), findsOne);

      await tester.tap(_peak('Information economics'));
      await tester.pumpAndSettle();
      expect(find.textContaining('84\u2002First'), findsOne);
      expect(find.text('Information economics'), findsOne);
      expect(find.text('Average 77.6 · First-class range'), findsOne);

      await tester.tap(_peak('Information economics'));
      await tester.pumpAndSettle();
      expect(find.textContaining('77.6\u2002Average'), findsOne);
      expect(find.text('Information economics'), findsNothing);
    });

    testWidgets('on the sky brings the average back', (tester) async {
      await show(tester, resultYears['seven']!);
      await tester.tap(_peak('Business ethics'));
      await tester.pumpAndSettle();
      expect(find.text('Not released yet'), findsOne);

      await tester.tapAt(
        tester.getTopLeft(find.byType(ResultsRange)) + const Offset(200, 20),
      );
      await tester.pumpAndSettle();
      expect(find.text('Not released yet'), findsNothing);
    });

    testWidgets('only asks when the page keeps the choice', (tester) async {
      final asked = <String?>[];
      final year = resultYears['seven']!;
      await show(tester, year, onChosen: asked.add);
      await tester.tap(_peak('Digital graphics'));
      await tester.pumpAndSettle();
      expect(asked, ['CSC2046S']);
      expect(find.textContaining('77.6\u2002Average'), findsOne);

      await show(tester, year, chosen: 'CSC2046S', onChosen: asked.add);
      expect(find.textContaining('81\u2002First'), findsOne);
      await tester.tap(_peak('Digital graphics'));
      expect(asked, ['CSC2046S', null]);
      await tester.pumpAndSettle();
    });

    testWidgets('a finger along the range meets one peak after the other', (
      tester,
    ) async {
      final asked = <String?>[];
      await show(tester, resultYears['low']!, onChosen: asked.add);
      final from = tester.getCenter(_peak('Mathematics 1'));
      final to = tester.getCenter(_peak('Microeconomics'));
      await tester.timedDragFrom(from, to - from, const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        asked.whereType<String>().toSet(),
        containsAll(['CSC1015F', 'PHY1004W', 'STA1000S', 'ECO1010F']),
      );
    });
  });

  group('Twelve courses on a small phone', () {
    testWidgets('slide, and the list can bring any of them into view', (
      tester,
    ) async {
      final year = resultYears['twelve']!;
      for (final text in [1.0, 2.0]) {
        await show(tester, year, width: 280, text: text, onChosen: (_) {});
        for (final code in ['DOH1002F', 'ACC1006F', 'INF1002F']) {
          await show(
            tester,
            year,
            width: 280,
            text: text,
            chosen: code,
            onChosen: (_) {},
          );
          expect(tester.takeException(), isNull);
          final name = find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is RidgePress && (w.label ?? '').contains(code),
            ),
            matching: find.text(code.substring(3)),
          );
          final card = tester.getRect(find.byType(ResultsRange));
          final word = tester.getRect(name);
          expect(word.left, greaterThanOrEqualTo(card.left), reason: code);
          expect(word.right, lessThanOrEqualTo(card.right), reason: code);
        }
      }
    });
  });

  testWidgets('another year starts at its beginning, without the last choice', (
    tester,
  ) async {
    await show(tester, resultYears['twelve']!, width: 280);
    await tester.drag(find.text('1036F'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await tester.tap(_peak('Macroeconomics'));
    await tester.pumpAndSettle();
    await show(tester, resultYears['low']!, width: 280);
    expect(find.textContaining('57\u2002Average'), findsOne);
    expect(
      tester.getRect(find.text('1000W')).left,
      greaterThan(tester.getRect(find.byType(ResultsRange)).left),
    );
  });

  group('A screen reader', () {
    testWidgets('hears the answer, then every course, then what it is of', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final text in [1.0, 1.5]) {
        await show(tester, resultYears['seven']!, text: text, width: 440);
        final heard = [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            node.getSemanticsData().label.replaceAll('\n', ', '),
        ];
        expect(heard, [
          'Average, 77.6',
          'Data structures, CSC2001F, 78, First',
          'Parallel programming and computer architecture, CSC2002S, 71, '
              'Upper second',
          'Digital graphics, CSC2046S, 81, First',
          'Information economics, INF2008F, 84, First',
          'Database design and queries, INF2010S, 74, Upper second',
          'Business ethics, PHI2043S, Not released yet',
          startsWith('First-class range, Of 5 marks, all counted equally'),
          'Show as a chart',
        ], reason: '$text');
      }
      handle.dispose();
    });

    testWidgets('knows the peak in front', (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester, resultYears['seven']!);
      final peak = _peak('Digital graphics');
      expect(
        tester.getSemantics(peak).flagsCollection.isSelected,
        ui.Tristate.isFalse,
      );
      await tester.tap(peak);
      await tester.pumpAndSettle();
      final data = tester.getSemantics(peak).flagsCollection;
      expect(data.isSelected, ui.Tristate.isTrue);
      expect(data.isButton, isTrue);
      expect(
        tester.getSemantics(find.textContaining('81\u2002First')).label,
        'Digital graphics, 81, First',
      );
      handle.dispose();
    });
  });

  testWidgets('every peak is wide enough for a finger, and nothing is cut', (
    tester,
  ) async {
    for (final width in [280.0, 332.0, 420.0, 640.0]) {
      for (final text in [1.0, 1.5, 2.0]) {
        for (final MapEntry(:key, :value) in resultYears.entries) {
          await show(tester, value, width: width, text: text);
          final reason = '$key, $width px, $text';
          expect(tester.takeException(), isNull, reason: reason);
          for (final element in find.byType(RidgePress).evaluate()) {
            final size = element.size!;
            expect(size.width, greaterThanOrEqualTo(44), reason: reason);
            expect(size.height, greaterThanOrEqualTo(44), reason: reason);
          }
        }
      }
    }
  });

  testWidgets('no number touches the average, the sun or another mountain', (
    tester,
  ) async {
    final years = [
      ...resultYears.entries.where((year) => year.key != 'passes'),
      MapEntry('extremes', [
        result('MAM1000W', 'Mathematics 1', '100'),
        result('CSC1015F', 'Computer science 1015', '12'),
        result('PHY1004W', 'Matter and interactions', '99.5'),
        result('STA1000S', 'Introductory statistics', '100'),
      ]),
    ];
    for (final MapEntry(key: name, value: year) in years) {
      for (final width in [280.0, 344.0, 640.0]) {
        for (final text in [1.0, 1.5]) {
          for (var hour = 0; hour < 24; hour++) {
            final reason = '$name, $width px, $text, $hour:35';
            await show(
              tester,
              year,
              width: width,
              text: text,
              still: true,
              at: DateTime.utc(2026, 12, 28, hour, 35),
            );
            final sky = tester.getRect(_painted<RangeSkyPainter>());
            final range = tester.getRect(_painted<RangePainter>());
            final art = _art(tester);
            final numbers = [
              for (var i = 0; i < art.peaks.length; i++)
                art.numberOf(i)?.shift(range.bottomLeft),
            ];
            final place = _painter<RangeSkyPainter>(tester).place(sky.size);
            final sun = place == null
                ? null
                : Rect.fromCircle(
                    center: place + sky.topLeft,
                    radius: SkyArt.sunRadius,
                  );
            final answer = tester.getRect(
              find
                  .byWidgetPredicate(
                    (w) =>
                        w is RichText &&
                        w.text.toPlainText().contains(
                          RegExp('Average|No marks'),
                        ),
                  )
                  .first,
            );
            if (sun != null) {
              expect(sun.overlaps(answer), isFalse, reason: reason);
            }
            for (final (i, number) in numbers.indexed) {
              if (number == null) continue;
              expect(number.overlaps(answer), isFalse, reason: reason);
              expect(sun?.overlaps(number) ?? false, isFalse, reason: reason);
              final at = number.shift(-range.bottomLeft).deflate(1);
              for (final mountain in art.mountains.nonNulls) {
                for (final corner in [
                  at.bottomLeft,
                  at.bottomCenter,
                  at.bottomRight,
                  at.centerLeft,
                  at.centerRight,
                ]) {
                  expect(
                    mountain.outline.contains(corner),
                    isFalse,
                    reason: '$reason, ${art.peaks[i].seed}',
                  );
                }
              }
            }
          }
        }
      }
    }
  });

  testWidgets('the words on the sky are readable at every hour', (
    tester,
  ) async {
    final weak = <String>[];
    for (final brightness in Brightness.values) {
      for (final weather in [null, ...CampusWeatherKind.values]) {
        for (var half = 0; half < 48; half += weather == null ? 1 : 3) {
          final at = DateTime.utc(2026, 12, 28, 0, half * 30 + 10);
          for (final (year, chosen) in const [
            ('seven', null),
            ('seven', 'CSC2002S'),
          ]) {
            await show(
              tester,
              resultYears[year]!,
              still: true,
              at: at,
              weather: weather,
              brightness: brightness,
              chosen: chosen,
              onChosen: (_) {},
            );
            weak.addAll(
              await _weak(
                tester,
                '${brightness.name} ${weather?.name} ${at.hour}:${at.minute} '
                '$chosen',
              ),
            );
          }
        }
      }
    }
    expect(weak, isEmpty, reason: weak.join('\n'));
  });

  group('The other side', () {
    final button = find.byType(RidgeRoundButton);
    RingPainter ring(WidgetTester tester) => _painter<RingPainter>(tester);

    /// Where the middle of the slice for the [index]th mark of the ring is.
    Offset slice(WidgetTester tester, int index) =>
        tester.getTopLeft(find.byType(ResultsChart)) +
        ring(tester).layout.middle(index);

    testWidgets('has the same marks, the best class first', (tester) async {
      await show(tester, resultYears['low']!);
      expect(find.byType(ResultsChart), findsNothing);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(ResultsRange), findsOne);
      expect(_painted<RangePainter>(), findsNothing);
      final chart = tester.widget<ResultsChart>(find.byType(ResultsChart));
      expect(
        [for (final mark in chart.marks) (mark.number, mark.letters)],
        [
          ('71', 'STA'),
          ('66', 'CSC'),
          ('52', 'PHY'),
          ('58', 'ECO'),
          ('38', 'MAM'),
        ],
      );
      for (final word in ['Upper\nsecond', 'Lower\nsecond', 'Third', 'Fail']) {
        expect(find.text(word), findsOne);
      }
      expect(find.text('57'), findsOne);
      expect(find.text('Of 5 marks, all counted equally'), findsOne);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(ResultsChart), findsNothing);
      expect(_painted<RangePainter>(), findsOne);
    });

    testWidgets('is as high as the first', (tester) async {
      for (final width in [280.0, 344.0, 640.0]) {
        for (final MapEntry(:key, :value) in resultYears.entries) {
          if (ResultsRange.average(value) == null) continue;
          double? high;
          for (final chosen in [null, for (final r in value) r.code]) {
            SharedPreferences.setMockInitialValues({});
            await tester.pumpWidget(const SizedBox());
            await show(
              tester,
              value,
              width: width,
              still: true,
              chosen: chosen,
              onChosen: (_) {},
            );
            final reason = '$key, $width px, $chosen';
            final card = find.byType(RidgeCard);
            high ??= tester.getSize(card).height;
            expect(tester.getSize(card).height, high, reason: reason);
            await tester.tap(button);
            await tester.pumpAndSettle();
            expect(find.byType(ResultsChart), findsOne, reason: reason);
            expect(tester.getSize(card).height, high, reason: reason);
            expect(tester.takeException(), isNull, reason: reason);
          }
        }
      }
    });

    testWidgets('comes up again on the next visit', (tester) async {
      await show(tester, resultYears['seven']!);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await show(tester, resultYears['low']!);
      expect(find.byType(ResultsChart), findsOne);

      // Nothing was released, so there is nothing to chart.
      await show(tester, resultYears['none']!);
      expect(find.byType(ResultsChart), findsNothing);
      expect(button, findsNothing);
      expect(find.text('No marks yet'), findsOne);
    });

    testWidgets('chooses with a tap on a slice', (tester) async {
      final asked = <String?>[];
      final year = resultYears['seven']!;
      SharedPreferences.setMockInitialValues({'results.chart': true});
      await show(tester, year, onChosen: asked.add);
      for (var i = 0; i < 5; i++) {
        await tester.tapAt(slice(tester, i));
      }
      expect(asked, [
        'CSC2001F',
        'CSC2046S',
        'INF2008F',
        'CSC2002S',
        'INF2010S',
      ]);
      asked.clear();
      await show(tester, year, chosen: 'CSC2002S', onChosen: asked.add);
      expect(find.text('CSC2002S · Average 77.6'), findsOne);
      expect(
        find.text('Parallel programming and computer architecture'),
        findsOne,
      );
      await tester.tapAt(slice(tester, 3));
      await tester.tapAt(
        tester.getTopLeft(find.byType(ResultsChart)) +
            ring(tester).layout.center,
      );
      expect(asked, [null, null]);
    });

    testWidgets('keeps its marks when the text is twice as large', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'results.chart': true});
      await show(tester, resultYears['seven']!, width: 320, text: 2);
      for (final mark in ['78', '81', '84', '71', '74']) {
        expect(find.text(mark), findsOne);
      }
      expect(find.text('Upper second'), findsOne);
      expect(find.text('71, 74'), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('names what has no mark without a slice', (tester) async {
      SharedPreferences.setMockInitialValues({'results.chart': true});
      await show(
        tester,
        resultYears['seven']!,
        chosen: 'PHI2043S',
        onChosen: (_) {},
      );
      expect(ring(tester).layout.count, 5);
      expect(find.text('Business ethics'), findsOne);
      expect(find.text('PHI2043S · Not released yet'), findsOne);
      expect(find.text('77.6'), findsOne);
    });

    test('has equal slices, and room for every word', () {
      const word = Size(48, 40);
      for (final counts in [
        [1],
        [5],
        [3, 2],
        [1, 1, 2, 1],
        [3, 3, 3, 2, 1],
        [1, 1, 1, 1, 1],
      ]) {
        for (final box in const [
          Size(256, 260),
          Size(320, 280),
          Size(616, 300),
        ]) {
          final reason = '$counts in $box';
          final ring = RingLayout.fit(box, counts, [
            for (final _ in counts) word,
          ]);
          expect(ring.radius, greaterThanOrEqualTo(RingLayout.least));
          expect(ring.words, hasLength(counts.length), reason: reason);
          for (var i = 1; i < ring.count; i++) {
            expect(ring.slice(i).$2, ring.slice(0).$2);
          }
          for (var i = 0; i < ring.count; i++) {
            expect(ring.at(ring.middle(i)), i, reason: reason);
          }
          final area = (Offset.zero & box).inflate(.01);
          for (final (i, place) in ring.words.indexed) {
            expect(area.contains(place.topLeft), isTrue, reason: reason);
            expect(area.contains(place.bottomRight), isTrue, reason: reason);
            final near = Offset(
              ring.center.dx.clamp(place.left, place.right),
              ring.center.dy.clamp(place.top, place.bottom),
            );
            expect(
              (near - ring.center).distance,
              greaterThan(ring.radius + 7),
              reason: reason,
            );
            for (final other in ring.words.skip(i + 1)) {
              expect(place.overlaps(other), isFalse, reason: reason);
            }
          }
        }
      }
    });

    testWidgets('has marks that can be read on their slices', (tester) async {
      for (final brightness in Brightness.values) {
        SharedPreferences.setMockInitialValues({'results.chart': true});
        await tester.pumpWidget(const SizedBox());
        await show(tester, resultYears['twelve']!, brightness: brightness);
        final chart = tester.widget<ResultsChart>(find.byType(ResultsChart));
        for (final (i, mark) in chart.marks.indexed) {
          final own = ring(tester).colors[i];
          for (final paper in [own, Color.lerp(own, Colors.black, .2)!]) {
            expect(
              _contrast(
                mark.paint.onSolid.computeLuminance(),
                paper.computeLuminance(),
              ),
              greaterThanOrEqualTo(4.5),
              reason: '${brightness.name} ${mark.spoken}',
            );
          }
        }
      }
    });

    testWidgets('is heard as well as seen', (tester) async {
      final handle = tester.ensureSemantics();
      SharedPreferences.setMockInitialValues({'results.chart': true});
      for (final text in [1.0, 1.5]) {
        await tester.pumpWidget(const SizedBox());
        await show(tester, resultYears['low']!, text: text);
        expect(
          [
            for (final node
                in tester.semantics.simulatedAccessibilityTraversal())
              node.getSemanticsData().label.replaceAll('\n', ', '),
          ],
          [
            'Average, 57',
            'Introductory statistics, STA1000S, 71, Upper second',
            'Computer science 1015, CSC1015F, 66, Lower second',
            'Matter and interactions, PHY1004W, 52, Third',
            'Microeconomics, ECO1010F, 58, Third',
            'Mathematics 1, MAM1000W, 38, Fail',
            'Third-class range, Of 5 marks, all counted equally',
            'Show as mountains',
          ],
          reason: '$text',
        );
      }
      handle.dispose();
    });

    testWidgets('comes round in one turn, as a picture', (tester) async {
      await show(tester, resultYears['seven']!);
      SnapshotController picture() =>
          tester.widget<SnapshotWidget>(find.byType(SnapshotWidget)).controller;
      double leaning() => tester
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byType(RidgeCard),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .entry(0, 0);
      expect(picture().allowSnapshotting, isFalse);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(picture().allowSnapshotting, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(leaning(), lessThan(.8));
      expect(find.byType(ResultsChart), findsNothing);
      await tester.pump(const Duration(milliseconds: 60));
      expect(leaning(), greaterThan(0), reason: 'never seen from behind');
      expect(find.byType(ResultsChart), findsOne);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(picture().allowSnapshotting, isFalse);
      expect(leaning(), 1);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('only fades with reduced motion', (tester) async {
      await show(tester, resultYears['seven']!, still: true);
      await tester.tap(button);
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        for (final turn in tester.widgetList<Transform>(
          find.ancestor(
            of: find.byType(RidgeCard),
            matching: find.byType(Transform),
          ),
        )) {
          expect(turn.transform.isIdentity(), isTrue);
        }
      }
      await tester.pumpAndSettle();
      expect(find.byType(ResultsChart), findsOne);
    });
  });

  group('It moves', () {
    testWidgets('once, and then stands still', (tester) async {
      await show(tester, resultYears['twelve']!, settle: false);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('not at all with reduced motion', (tester) async {
      await show(tester, resultYears['seven']!, still: true, settle: false);
      expect(_painter<RangePainter>(tester).rise.value, 1);
      expect(find.textContaining('77.6\u2002Average'), findsOne);
      await tester.tap(_peak('Digital graphics'));
      await tester.pump();
      expect(_painter<RangePainter>(tester).front.value, 1);
      expect(find.textContaining('81\u2002First'), findsOne);
      await show(tester, resultYears['low']!, still: true, settle: false);
      expect(_painter<RangePainter>(tester).rise.value, 1);
      expect(find.textContaining('57\u2002Average'), findsOne);
    });

    testWidgets('and can be left at any moment', (tester) async {
      await show(tester, resultYears['seven']!, settle: false);
      await tester.pump(const Duration(milliseconds: 200));
      await show(tester, resultYears['low']!, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      await show(tester, resultYears['one']!, settle: false);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
