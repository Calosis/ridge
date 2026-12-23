import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart';
import 'support/spoken.dart';

/// What a screen reader makes of something to press, and what a switch says.
void main() {
  setUpAll(loadGalleryFonts);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(412, 892),
    double text = 1,
  }) => pumpGallery(
    tester,
    // One item of a list, where neighbours would become one stop.
    Scaffold(body: ListView(children: [child])),
    size: size,
    textScale: text,
  );

  final kinds = <String, (String, Widget Function(BuildContext))>{
    'a press': (
      'Open it',
      (_) => RidgePress(onTap: () {}, child: const Text('Open it')),
    ),
    'a press with a label': (
      'Open it',
      (_) => RidgePress(
        onTap: () {},
        label: 'Open it',
        child: const Icon(PhosphorIconsRegular.arrowRight),
      ),
    ),
    'a card': (
      'Open it',
      (_) => RidgeCard(onTap: () {}, child: const Text('Open it')),
    ),
    'a cover': (
      'Open it',
      (context) => RidgeCover(
        paint: context.rc.paint(RidgeHue.kelp),
        seed: 'Open it',
        onTap: () {},
        child: const Text('Open it'),
      ),
    ),
    'a fact': (
      'Phone\n000 0000',
      (_) => RidgeFacts([
        RidgeFact(label: 'Phone', value: '000 0000', onTap: () {}),
      ]),
    ),
    'a button': (
      'Open it',
      (_) => RidgeButton(label: 'Open it', onPressed: () {}),
    ),
    'a round button': (
      'Open it',
      (_) => RidgeRoundButton(
        icon: PhosphorIconsRegular.x,
        label: 'Open it',
        onTap: () {},
      ),
    ),
    'a chip': (
      'Open it',
      (_) => RidgeChip('Open it', selected: true, onSelected: () {}),
    ),
  };
  for (final MapEntry(key: kind, value: (words, build)) in kinds.entries) {
    testWidgets('$kind is a stop of its own', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(
        tester,
        Builder(
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [const Text('Something to read'), build(context)],
          ),
        ),
      );
      expectApart(tester, text: ['Something to read'], buttons: [words]);
      semantics.dispose();
    });
  }

  testWidgets('what is said around a press belongs to it', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      Column(
        children: [
          const Text('Something to read'),
          Semantics(
            container: true,
            selected: true,
            child: RidgePress(onTap: () {}, child: const Text('Chosen')),
          ),
          RidgeRoundButton(
            icon: PhosphorIconsRegular.x,
            label: 'Close',
            onTap: () {},
          ),
        ],
      ),
    );
    expect(spoken(tester).map((stop) => stop.words), [
      'Something to read',
      'Chosen',
      'Close',
    ]);
    expect(
      tester.getSemantics(find.text('Chosen')),
      isSemantics(
        label: 'Chosen',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.byType(RidgeRoundButton)),
      isSemantics(
        label: 'Close',
        tooltip: 'Close',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('the event open beside the day is said to be', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      Builder(
        builder: (context) => RidgeDaySheet(
          paint: context.rc.coursePaint('CSC2002S'),
          seed: 'CSC2002S',
          selected: true,
          onTap: () {},
          child: const Text('Lecture'),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('Lecture')),
      isSemantics(
        label: 'Lecture',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('a button inside something to press stays a button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      RidgeCard(
        onTap: () {},
        child: Column(
          children: [
            const Text('Focus timer'),
            RidgeButton(label: 'Start', onPressed: () {}),
          ],
        ),
      ),
    );
    expectApart(tester, buttons: ['Focus timer', 'Start']);
    semantics.dispose();
  });

  for (final (width, text) in [(320.0, 1.0), (320.0, 2.0), (360.0, 2.0)]) {
    testWidgets('a switch says all of it, $width wide at $text', (
      tester,
    ) async {
      await show(
        tester,
        RidgeGroup(
          children: [
            RidgeSwitchRow(
              icon: PhosphorIconsDuotone.megaphone,
              title: 'Notify me of new UCT notices',
              subtitle:
                  'Also when your exam timetable is out. The notification '
                  'doesn’t show what it says.',
              value: true,
              onChanged: (_) {},
            ),
          ],
        ),
        size: Size(width, 900),
        text: text,
      );
      for (final words in ['Notify me', 'Also when']) {
        final line = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.textContaining(words),
            matching: find.byType(RichText),
          ),
        );
        expect(line.didExceedMaxLines, isFalse, reason: words);
      }
    });
  }
}
