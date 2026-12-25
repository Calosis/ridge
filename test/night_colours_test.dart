import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/oklch.dart';
import 'package:ridge/theme/ridge_theme.dart';

/// What makes the night readable and calm. The pages only pick tokens, so a
/// token that keeps to this keeps every page to it.
void main() {
  const c = RidgeColors.night;

  double contrast(Color text, Color ground) {
    final a = Color.alphaBlend(text, ground).computeLuminance() + .05;
    final b = ground.computeLuminance() + .05;
    return a > b ? a / b : b / a;
  }

  final papers = {
    'canvas': c.canvas,
    'surface': c.surface,
    'raised': c.raised,
    'sunk': c.sunk,
  };

  test('text can be read on everything it stands on', () {
    final inks = {
      'ink': c.ink,
      'ink2': c.ink2,
      'ink3': c.ink3,
      'link': c.link,
      'sun': c.sun,
      'amber': c.amber,
      'signal': c.signal,
      for (final hue in RidgeHue.values) hue.name: c.paint(hue).tone,
    };
    for (final MapEntry(key: ground, value: paper) in papers.entries) {
      for (final MapEntry(key: name, value: ink) in inks.entries) {
        expect(
          contrast(ink, paper),
          greaterThanOrEqualTo(4.5),
          reason: '$name on $ground',
        );
      }
    }

    // Tags and quiet buttons on a card, and the fields on a sheet.
    final fill = Color.alphaBlend(c.neutralFill, c.surface);
    for (final MapEntry(key: name, value: ink) in inks.entries) {
      expect(contrast(ink, fill), greaterThanOrEqualTo(4.5), reason: name);
    }
    final field = Color.alphaBlend(c.neutralFill, c.raised);
    for (final ink in [c.ink, c.ink2, c.ink3]) {
      expect(contrast(ink, field), greaterThanOrEqualTo(4.5));
    }

    expect(contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
    expect(contrast(c.onSun, c.sun), greaterThanOrEqualTo(4.5));
  });

  test('text can be read on every colour, and on its wash', () {
    for (final hue in RidgeHue.values) {
      final paint = c.paint(hue);
      for (final text in [paint.onSolid, paint.onSolid2]) {
        expect(
          contrast(text, paint.solid),
          greaterThanOrEqualTo(4.5),
          reason: '${hue.name} solid',
        );
      }
      expect(
        contrast(paint.tone, paint.wash),
        greaterThanOrEqualTo(4.5),
        reason: '${hue.name} wash',
      );
    }
    for (final tone in [c.link, c.sun, c.amber, c.signal]) {
      final wash = c.washOf(tone);
      for (final text in [tone, c.ink, c.ink2]) {
        expect(contrast(text, wash), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('a card lies on the page, and a sheet on the card', () {
    final [sunk, page, card, sheet] = [
      for (final paper in [c.sunk, c.canvas, c.surface, c.raised])
        oklchOf(paper).l,
    ];
    expect(page - sunk, greaterThan(.025));
    expect(card - page, greaterThan(.06));
    expect(sheet - card, greaterThan(.03));
    // One family. A page in one hue and its cards in another look dirty.
    for (final paper in papers.values) {
      expect(oklchOf(paper).h, closeTo(oklchOf(c.canvas).h, 4));
    }
  });

  test('no course is louder than another', () {
    final tones = [
      for (final hue in RidgeHue.values) oklchOf(c.paint(hue).tone).l,
    ]..sort();
    final solids = [
      for (final hue in RidgeHue.values) oklchOf(c.paint(hue).solid).l,
    ]..sort();
    expect(tones.last - tones.first, lessThan(.03));
    expect(solids.last - solids.first, lessThan(.04));
  });

  test('a colour survives the way through its look', () {
    for (final color in [c.canvas, c.sun, c.link, RidgeColors.day.ink]) {
      expect(oklch(oklchOf(color)).toARGB32(), color.toARGB32());
    }
  });
}
