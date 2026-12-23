import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery.dart';

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('class cards and covers', (tester, brightness, look) async {
    final now = DateTime.utc(2026, 10, 21, 10, 18);
    DateTime at(int h, [int m = 0]) => DateTime.utc(2026, 10, 21, h, m);
    await pumpGallery(
      tester,
      size: const Size(412, 1180),
      Builder(
        builder: (context) {
          final c = context.rc;
          Widget cover(String code, String title) => Expanded(
            child: SizedBox(
              height: 158,
              child: RidgeCover(
                paint: c.coursePaint(code),
                seed: code,
                onTap: () {},
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 3,
                      style: context.type.heading.copyWith(
                        color: c.coursePaint(code).onSolid,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      code,
                      style: context.type.code.copyWith(
                        color: c.coursePaint(code).onSolid,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          return RidgePage(
            title: 'Cards',
            children: [
              for (final (title, code, start, end, venue) in [
                (
                  'Parallel programming',
                  'CSC2002S',
                  at(10),
                  at(10, 45),
                  'Leslie Social 2A',
                ),
                (
                  'Machine learning',
                  'CSC2042S',
                  at(11),
                  at(11, 45),
                  'New Science Lecture Theatre',
                ),
                (
                  'Systems design and development workshop',
                  'INF2011S',
                  at(14),
                  at(16),
                  '',
                ),
                ('Statistics', 'STA1000S', at(8), at(8, 45), 'Menzies 10'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RidgeClassCard(
                    title: title,
                    detail: '$code · Lecture',
                    start: start,
                    end: end,
                    now: now,
                    venue: venue,
                    paint: c.coursePaint(code),
                    onTap: () {},
                    onVenue: () {},
                  ),
                ),
              Row(
                spacing: 12,
                children: [
                  cover('CSC2042S', 'Machine learning'),
                  cover('INF2011S', 'Systems design and development'),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                spacing: 12,
                children: [
                  cover('STA1000S', 'Introductory statistics'),
                  cover('MAM1000W', 'Mathematics 1'),
                ],
              ),
              RidgeButton(
                label: 'Done',
                icon: PhosphorIconsRegular.check,
                onPressed: () {},
              ),
            ],
          );
        },
      ),
      brightness: brightness,
    );
    await shoot(tester, 'cards-$look');
  });

  galleryTest('reading page', (tester, brightness, look) async {
    const notice =
        'The Jagger Reading Room opens until midnight from Monday 19 October '
        'to Friday 13 November.\n\nBring your student card. After 22:00 the '
        'only way in is through the main entrance on University Avenue.\n\n'
        'The late Jammie leaves from the North Stop, and Campus Protection '
        'will walk with you if you ask at the desk.';
    for (final (name, title, byline, seed, hue) in [
      (
        'notice',
        'Libraries stay open until midnight during exams',
        const RidgeByline(
          name: 'UCT Libraries',
          detail: 'Friday 16 October, 09:12',
          icon: PhosphorIconsFill.megaphoneSimple,
        ),
        'uct',
        RidgeHue.atlantic,
      ),
      (
        'message',
        'The CSC2002S practical test moves to the Scilab on Friday at 14:00',
        const RidgeByline(name: 'Naledi Example', detail: 'Yesterday, 16:40'),
        'naledi',
        RidgeHue.protea,
      ),
    ]) {
      for (final scale in [1.0, 2.0]) {
        await pumpGallery(
          tester,
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: RidgePage(
                title: title,
                longTitle: true,
                paint: context.rc.paint(hue),
                seed: seed,
                header: byline,
                children: [
                  const SizedBox(height: RidgeSpace.m),
                  const RidgeReading(folds: false, child: RidgeProse(notice)),
                  const SizedBox(height: RidgeSpace.xl),
                  RidgeButton(
                    variant: RidgeButtonStyle.tonal,
                    label: 'Opening hours',
                    icon: PhosphorIconsRegular.globeSimple,
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        await shoot(tester, 'reading-$name${scale == 1 ? '' : '-large'}-$look');
      }
    }
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -90));
    await tester.pump();
    await shoot(tester, 'reading-folding-$look');
  });

  galleryTest('class cards at large text', (tester, brightness, look) async {
    final now = DateTime.utc(2026, 10, 21, 10, 18);
    DateTime at(int h, [int m = 0]) => DateTime.utc(2026, 10, 21, h, m);
    for (final (name, width, scale) in [
      ('150', 360.0, 1.5),
      ('small-150', 320.0, 1.5),
      ('200', 360.0, 2.0),
    ]) {
      await pumpGallery(
        tester,
        Builder(
          builder: (context) => RidgePage(
            title: 'Cards',
            children: [
              for (final (title, code, start, venue) in [
                (
                  'Parallel programming',
                  'CSC2002S',
                  at(10),
                  'Leslie Social 2A',
                ),
                (
                  'Machine learning',
                  'CSC2042S',
                  at(11),
                  'New Science Lecture Theatre',
                ),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RidgeClassCard(
                    title: title,
                    detail: '$code · Lecture',
                    start: start,
                    end: start.add(const Duration(minutes: 45)),
                    now: now,
                    venue: venue,
                    paint: context.rc.coursePaint(code),
                    onTap: () {},
                    onVenue: () {},
                  ),
                ),
            ],
          ),
        ),
        brightness: brightness,
        size: Size(width, 860),
        textScale: scale,
      );
      // Every word of the venue is on screen, and no word is split.
      for (final text in ['Leslie Social 2A', 'Parallel programming']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: '$text $name');
        for (final word in RegExp(r'\S+').allMatches(text)) {
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          );
          expect(
            boxes.map((box) => box.top.round()).toSet(),
            hasLength(1),
            reason: '${word[0]} is split at $name',
          );
        }
      }
      await shoot(tester, 'cards-large-$name-$look');
    }
  });
}
