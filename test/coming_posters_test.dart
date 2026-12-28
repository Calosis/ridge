import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus_info/campus_events.dart';
import 'package:ridge/features/today/coming_words.dart';
import 'package:ridge/features/today/tiles/poster_card.dart';
import 'package:ridge/features/today/tiles/tile_dates.dart';
import 'package:ridge/features/today/today_facts.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/posters/poster_painter.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/today_fixtures.dart';

/// Three days before a Wednesday, the longest of all the words.
final _now = DateTime.utc(2026, 10, 25, 9);

final _words = ComingWords.of(
  ComingOther(
    DateTime.utc(2026, 10, 28),
    'Something with a name',
    detail: 'all day',
    source: 0,
  ),
  _now,
);

Future<void> _show(
  WidgetTester tester,
  Poster poster, {
  required double width,
  required double text,
  required Brightness brightness,
}) => tester.pumpWidget(
  MaterialApp(
    // Or the colours fade over.
    key: ValueKey((poster, width, text, brightness)),
    theme: ridgeTheme(brightness),
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width + 40, 900),
        textScaler: TextScaler.linear(text),
        disableAnimations: true,
      ),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: PosterCard(
              title: 'Something with a name',
              words: _words,
              place: '',
              poster: poster,
              narrow: width < PosterCard.wide,
              onTap: () {},
            ),
          ),
        ),
      ),
    ),
  ),
);

/// Every picture there is, by day and for what begins in the evening.
final _all = [
  for (final kind in PosterKind.values)
    for (var variant = 0; variant < kind.variants; variant++) ...[
      Poster(kind, at: DateTime.utc(2026, 10, 28), variant: variant),
      Poster(
        kind,
        at: DateTime.utc(2026, 10, 28, 20, 30),
        timed: true,
        variant: variant,
      ),
    ],
];

double _contrast(double a, double b) =>
    (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);

void main() {
  setUpAll(loadGalleryFonts);

  testWidgets('Every word on every poster can be read', (tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final weak = <String>[];
    for (final brightness in Brightness.values) {
      for (final poster in _all) {
        for (final (width, text) in const [
          (168.0, 1.0),
          (190.0, 1.0),
          (216.0, 1.0),
          (228.0, 1.0),
          (240.0, 1.0),
          (252.0, 1.05),
          (344.0, 1.0),
          (420.0, 1.05),
        ]) {
          await _show(
            tester,
            poster,
            width: width,
            text: text,
            brightness: brightness,
          );
          final paint = find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint && widget.painter is PosterPainter,
          );
          final painter =
              tester.widget<CustomPaint>(paint).painter! as PosterPainter;
          final box = tester.getRect(paint);
          final wide = box.width.toInt();
          final recorder = ui.PictureRecorder();
          painter.paint(ui.Canvas(recorder), box.size);
          late ByteData pixels;
          await tester.runAsync(() async {
            final image = await recorder.endRecording().toImage(
              wide,
              box.height.toInt(),
            );
            pixels = (await image.toByteData())!;
            image.dispose();
          });
          final texts = find.descendant(
            of: paint,
            matching: find.byType(RichText),
          );
          expect(texts, findsNWidgets(2));
          for (final element in texts.evaluate()) {
            final words = element.renderObject! as RenderParagraph;
            final at = words.localToGlobal(Offset.zero) - box.topLeft;
            final plain = words.text.toPlainText();
            words.text.visitChildren((span) {
              final piece = (span as TextSpan).text;
              if (piece == null || piece.trim().isEmpty) return true;
              final start = plain.indexOf(piece);
              final ink = span.style!.color!.computeLuminance();
              final needed = span.style!.fontSize! > 24 ? 3.0 : 4.5;
              var least = 99.0;
              var where = '';
              for (final line in words.getBoxesForSelection(
                TextSelection(
                  baseOffset: start + (piece.startsWith(' ') ? 1 : 0),
                  extentOffset: start + piece.length,
                ),
              )) {
                // Without the empty space over and under the letters.
                final rect = line.toRect().shift(at);
                final part = Rect.fromLTRB(
                  rect.left,
                  rect.top + rect.height * .2,
                  rect.right,
                  rect.bottom - rect.height * .16,
                );
                for (var y = part.top.floor(); y < part.bottom; y++) {
                  for (var x = part.left.floor(); x < part.right; x++) {
                    final i = (y * wide + x) * 4;
                    final paper = Color.fromARGB(
                      255,
                      pixels.getUint8(i),
                      pixels.getUint8(i + 1),
                      pixels.getUint8(i + 2),
                    ).computeLuminance();
                    final contrast = _contrast(ink, paper);
                    if (contrast < least) {
                      least = contrast;
                      where = '$x, $y';
                    }
                  }
                }
              }
              if (least < needed) {
                weak.add(
                  '${poster.kind.name} ${poster.variant} '
                  '${poster.timed ? 'late ' : ''}${brightness.name} '
                  '$width: "${piece.trim()}" ${least.toStringAsFixed(1)} at $where',
                );
              }
              return true;
            });
          }
        }
      }
    }
    expect(weak, isEmpty, reason: weak.join('\n'));
  });

  group('The row', () {
    late CampusStore store;

    Future<List<ComingDate>> row(
      WidgetTester tester, {
      int count = 4,
      Size size = const Size(384, 832),
      double text = 1,
      bool still = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      store = CampusStore(
        await SharedPreferences.getInstance(),
        client: MockClient((_) async => http.Response('', 503)),
        live: silentLive(),
      );
      addTearDown(store.dispose);
      final opened = <ComingDate>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(RidgeSpace.gutter),
                child: ComingTile(
                  store: store,
                  dates: _dates.take(count).toList(),
                  now: _now,
                  onOpen: opened.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      return opened;
    }

    Rect card(WidgetTester tester, int i) =>
        tester.getRect(find.byType(PosterCard).at(i));

    for (final width in [320.0, 360.0, 384.0]) {
      for (final text in [1.0, 1.15, 2.0]) {
        testWidgets('cuts nothing at $width, $text', (tester) async {
          await row(tester, size: Size(width, 832), text: text);
          expect(tester.takeException(), isNull);
          for (final words in tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(PosterCard),
              matching: find.byType(RichText),
            ),
          )) {
            expect(words.didExceedMaxLines, isFalse);
            expect(words.maxLines, isNull);
          }
          // As high as each other, and the next one looks in at the edge.
          expect(card(tester, 0).left, RidgeSpace.gutter);
          expect(card(tester, 0).height, card(tester, 3).height);
          expect(width - card(tester, 1).left, greaterThanOrEqualTo(24));
          // At the end the last one is whole.
          await tester.drag(find.byType(ComingTile), const Offset(-3000, 0));
          await tester.pumpAndSettle();
          expect(card(tester, 3).right, closeTo(width - RidgeSpace.gutter, 1));
        });
      }
    }

    testWidgets('comes to rest where a poster begins', (tester) async {
      await row(tester);
      final tile = find.byType(ComingTile);
      // Let go in the middle of nowhere.
      await tester.timedDrag(
        tile,
        const Offset(-170, 0),
        const Duration(milliseconds: 900),
      );
      await tester.pumpAndSettle();
      expect(card(tester, 1).left, closeTo(RidgeSpace.gutter, 1));
      // A short flick is one further, and back.
      await tester.fling(tile, const Offset(-80, 0), 500);
      await tester.pumpAndSettle();
      expect(card(tester, 2).left, closeTo(RidgeSpace.gutter, 1));
      await tester.fling(tile, const Offset(80, 0), 500);
      await tester.pumpAndSettle();
      expect(card(tester, 1).left, closeTo(RidgeSpace.gutter, 1));
      await tester.fling(tile, const Offset(600, 0), 3000);
      await tester.pumpAndSettle();
      expect(card(tester, 0).left, closeTo(RidgeSpace.gutter, 1));
    });

    testWidgets('stays where it is let go without motion', (tester) async {
      await row(tester, still: true);
      await tester.timedDrag(
        find.byType(ComingTile),
        const Offset(-100, 0),
        const Duration(milliseconds: 900),
      );
      final left = card(tester, 0).left;
      await tester.pump(const Duration(seconds: 1));
      expect(card(tester, 0).left, closeTo(left, 2));
      expect(left, lessThan(0));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is not painted again while it is swiped', (tester) async {
      await row(tester);
      final painted = <Type>[];
      debugOnProfilePaint = (object) => painted.add(object.runtimeType);
      try {
        final finger = await tester.startGesture(
          tester.getCenter(find.byType(ComingTile)),
        );
        for (var i = 0; i < 8; i++) {
          await finger.moveBy(const Offset(-18, 0));
          await tester.pump(const Duration(milliseconds: 8));
        }
        expect(card(tester, 0).left, lessThan(-60));
        expect(painted, isNot(contains(RenderParagraph)));
        expect(painted, isNot(contains(RenderCustomPaint)));
        await finger.up();
        await tester.pumpAndSettle();
      } finally {
        debugOnProfilePaint = null;
      }
    });

    testWidgets('is one button for each, and says how many', (tester) async {
      final semantics = tester.ensureSemantics();
      final opened = await row(tester);
      for (final (i, label) in const [
        'Class test 2. Tomorrow, Monday 26 October. 17:30 · Sports Centre. '
            '1 of 4',
        'Surveying for beginners course. Wednesday 28 October, in 3 days. '
            'Until 30 October · Room 1. 2 of 4',
        'Garden design workshop with a rather long name that needs three '
            'lines. Monday 2 November. 3 of 4',
        'Heritage Day. Tuesday 3 November. Public holiday. 4 of 4',
      ].indexed) {
        final poster = find.byType(PosterCard).at(i);
        final node = tester.getSemantics(
          find.descendant(of: poster, matching: find.byType(RidgePress)),
        );
        expect(node.label, label);
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(node.flagsCollection.isButton, isTrue);
        // Going there brings it into view.
        await tester.ensureVisible(poster);
        await tester.pumpAndSettle();
        expect(card(tester, i).right, lessThanOrEqualTo(384));
        expect(card(tester, i).left, greaterThanOrEqualTo(0));
        await tester.tap(poster);
      }
      await tester.pumpAndSettle();
      expect(opened, _dates);
      semantics.dispose();
    });

    testWidgets('with one date is as wide as the page', (tester) async {
      final semantics = tester.ensureSemantics();
      await row(tester, count: 1);
      expect(card(tester, 0).width, 384 - 2 * RidgeSpace.gutter);
      expect(
        find.bySemanticsLabel(RegExp(r'^Class test 2\..*Sports Centre$')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('hangs side by side on a wide screen', (tester) async {
      await row(tester, size: const Size(1100, 800));
      expect({for (var i = 0; i < 4; i++) card(tester, i).top}, hasLength(1));
      expect(card(tester, 3).right, 1100 - RidgeSpace.gutter);
      // In one column of two, or with large words, there are two in a row.
      await row(tester, size: const Size(620, 900));
      expect(card(tester, 0).top, card(tester, 1).top);
      expect(card(tester, 2).top, greaterThan(card(tester, 0).bottom));
      expect(card(tester, 3).right, 620 - RidgeSpace.gutter);
      expect(tester.takeException(), isNull);
    });
  });
}

final _dates = <ComingDate>[
  ComingOther(
    DateTime.utc(2026, 10, 26),
    'Class test 2',
    detail: '17:30 · Sports Centre',
    source: 0,
    start: DateTime.utc(2026, 10, 26, 17, 30),
  ),
  ComingEvent(
    CampusEvent(
      title: 'Surveying for beginners course',
      page: Uri.parse('https://example.org/surveying'),
      first: DateTime.utc(2026, 10, 28),
      last: DateTime.utc(2026, 10, 30),
      place: 'Room 1',
    ),
  ),
  ComingEvent(
    CampusEvent(
      title:
          'Garden design workshop with a rather long name that needs '
          'three lines',
      page: Uri.parse('https://example.org/garden'),
      first: DateTime.utc(2026, 11, 2),
      last: DateTime.utc(2026, 11, 2),
    ),
  ),
  ComingHoliday(
    DateTime.utc(2026, 11, 3),
    'Heritage Day',
    last: DateTime.utc(2026, 11, 3),
  ),
];
