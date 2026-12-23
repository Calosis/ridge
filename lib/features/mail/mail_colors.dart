import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

const _names = {
  'black': 0x000000,
  'white': 0xffffff,
  'red': 0xff0000,
  'green': 0x008000,
  'lime': 0x00ff00,
  'blue': 0x0000ff,
  'navy': 0x000080,
  'yellow': 0xffff00,
  'orange': 0xffa500,
  'purple': 0x800080,
  'maroon': 0x800000,
  'teal': 0x008080,
  'aqua': 0x00ffff,
  'cyan': 0x00ffff,
  'fuchsia': 0xff00ff,
  'magenta': 0xff00ff,
  'olive': 0x808000,
  'gray': 0x808080,
  'grey': 0x808080,
  'silver': 0xc0c0c0,
  'whitesmoke': 0xf5f5f5,
  'lightgray': 0xd3d3d3,
  'lightgrey': 0xd3d3d3,
  'darkgray': 0xa9a9a9,
  'dimgray': 0x696969,
  'darkblue': 0x00008b,
  'darkred': 0x8b0000,
  'darkgreen': 0x006400,
  'windowtext': 0x000000,
};

final _color = RegExp(
  r'#[0-9a-f]{3,8}\b|rgba?\([^)]*\)|(?<![\w-])('
  '${_names.keys.join('|')}'
  r')(?![\w-])',
  caseSensitive: false,
);

Color _rgb(int value, [double alpha = 1]) =>
    Color.fromRGBO(value >> 16 & 0xff, value >> 8 & 0xff, value & 0xff, alpha);

/// The first colour in a CSS value, or null when there is none to judge.
Color? mailColor(String? value) {
  final text = value == null ? null : _color.firstMatch(value)?[0];
  if (text == null) return null;

  final lower = text.toLowerCase();
  if (_names[lower] case final named?) return _rgb(named);
  if (lower.startsWith('#')) {
    var hex = lower.substring(1);
    if (hex.length < 6) {
      hex = [for (final digit in hex.split('')) '$digit$digit'].join();
    }
    return _rgb(
      int.parse(hex.substring(0, 6), radix: 16),
      hex.length == 8 ? int.parse(hex.substring(6), radix: 16) / 255 : 1,
    );
  }
  final parts = [
    for (final match in RegExp(r'[\d.]+%?').allMatches(lower)) match[0]!,
  ];
  if (parts.length < 3) return null;
  double part(int i, double full) => parts[i].endsWith('%')
      ? (double.tryParse(parts[i].replaceAll('%', '')) ?? 0) / 100 * full
      : double.tryParse(parts[i]) ?? 0;
  return Color.fromRGBO(
    part(0, 255).round().clamp(0, 255),
    part(1, 255).round().clamp(0, 255),
    part(2, 255).round().clamp(0, 255),
    parts.length > 3 ? part(3, 1).clamp(0, 1).toDouble() : 1,
  );
}

String mailCss(Color color) {
  String byte(double channel) =>
      (channel * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${byte(color.r)}${byte(color.g)}${byte(color.b)}';
}

/// Black, white and the greys between, which carry no meaning of their own.
bool mailNeutral(Color color) {
  final high = math.max(color.r, math.max(color.g, color.b));
  final low = math.min(color.r, math.min(color.g, color.b));
  return high - low < .1;
}

double mailContrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// The author's hue at the first lightness that can be read on [background].
Color mailReadable(Color color, Color background) {
  final up = background.computeLuminance() < .2;
  var hsl = HSLColor.fromColor(color.withValues(alpha: 1));
  while (mailContrast(hsl.toColor(), background) < 4.5) {
    final next = hsl.lightness + (up ? .03 : -.03);
    if (next < 0 || next > 1) break;
    hsl = hsl.withLightness(next);
  }
  return hsl.toColor();
}

/// Any text on any background has to reach 4.5 to 1, so text is at least this
/// light and a background at most this light: (.42 + .05) / (.05 + .05) = 4.7.
const _textLight = .42, _backgroundLight = .05;

/// Turns a message that was designed for white paper into one for the night.
///
/// Each colour is judged on its own, without knowing what is behind it, so the
/// rule has to hold for any pair an author chose: light backgrounds go dark,
/// dark text goes light, and what already works at night stays exactly as it
/// was. White on a deep blue button is still white on deep blue.
class MailNight {
  const MailNight(this.colors);

  final RidgeColors colors;

  Color background(Color color) {
    if (color.a < .05 || color.computeLuminance() <= .18) return color;
    if (mailNeutral(color)) {
      final light = HSLColor.fromColor(color).lightness;
      return light > .97
          ? colors.canvas
          : Color.lerp(
              colors.surface,
              colors.raised,
              ((.97 - light) / .25).clamp(0, 1),
            )!;
    }
    var hsl = HSLColor.fromColor(color.withValues(alpha: 1));
    hsl = hsl.withSaturation(math.min(hsl.saturation, .5)).withLightness(.26);
    while (hsl.toColor().computeLuminance() > _backgroundLight) {
      hsl = hsl.withLightness(hsl.lightness - .02);
    }
    return hsl.toColor();
  }

  Color text(Color color) {
    if (color.computeLuminance() >= _textLight) return color;
    if (mailNeutral(color)) {
      return color.computeLuminance() < .06 ? colors.ink : colors.ink2;
    }
    var hsl = HSLColor.fromColor(color.withValues(alpha: 1));
    while (hsl.toColor().computeLuminance() < _textLight && hsl.lightness < 1) {
      hsl = hsl.withLightness(math.min(1, hsl.lightness + .02));
    }
    return hsl.toColor();
  }

  Color border(Color color) =>
      mailNeutral(color) ? colors.line : background(color);

  static final _declaration = RegExp(
    r'([a-z-]+)(\s*:\s*)([^;{}]+)',
    caseSensitive: false,
  );

  /// Rewrites the colours in a style attribute.
  String declarations(String css) => css.replaceAllMapped(_declaration, (
    match,
  ) {
    final property = match[1]!.toLowerCase();
    if (property == 'color-scheme') return 'color-scheme:dark';
    final Color Function(Color)? change = switch (property) {
      'color' => text,
      'background' || 'background-color' || 'background-image' => background,
      _ when property.startsWith('border') => border,
      _ => null,
    };
    if (change == null) return match[0]!;
    final value = match[3]!.replaceAllMapped(_color, (found) {
      final color = mailColor(found[0]);
      final next = color == null ? null : change(color);
      return next == null || next == color ? found[0]! : mailCss(next);
    });
    return '${match[1]}${match[2]}$value';
  });

  /// Rewrites the colours in a style sheet, leaving the selectors alone.
  String sheet(String css) => css.replaceAllMapped(
    RegExp(r'\{([^{}]*)\}'),
    (match) => '{${declarations(match[1]!)}}',
  );
}
