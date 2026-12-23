import 'package:material_ui/material_ui.dart';

import 'ridge_colors.dart';

/// Literata speaks: greetings, titles, headings and figures. Hanken Grotesk
/// does the work: rows, labels, buttons and reading text.
abstract final class RidgeType {
  static const family = 'HankenGrotesk';
  static const serif = 'Literata';

  static const _display = [FontVariation('opsz', 60)];
  static const _tabular = [FontFeature.tabularFigures()];

  static const hero = TextStyle(
    fontFamily: serif,
    fontSize: 37,
    height: 1.08,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.7,
    fontVariations: _display,
  );
  static const title = TextStyle(
    fontFamily: serif,
    fontSize: 31,
    height: 1.12,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.5,
    fontVariations: _display,
  );
  static const heading = TextStyle(
    fontFamily: serif,
    fontSize: 21,
    height: 1.22,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.25,
    fontVariations: [FontVariation('opsz', 32)],
  );
  static const lead = TextStyle(
    fontFamily: family,
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.05,
  );
  static const body = TextStyle(
    fontFamily: family,
    fontSize: 15.5,
    height: 1.45,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
  static const label = TextStyle(
    fontFamily: family,
    fontSize: 14.5,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );
  static const meta = TextStyle(
    fontFamily: family,
    fontSize: 13.5,
    height: 1.38,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
  static const micro = TextStyle(
    fontFamily: family,
    fontSize: 12,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.05,
  );

  /// Times, counts, marks and route numbers.
  ///
  /// Set [tabular] where digits line up vertically or tick in place.
  static TextStyle figure(double size, {Color? color, bool tabular = false}) =>
      TextStyle(
        fontFamily: serif,
        fontSize: size,
        height: 1.05,
        fontWeight: FontWeight.w600,
        letterSpacing: -size * .015,
        color: color,
        fontVariations: _display,
        fontFeatures: tabular ? _tabular : null,
      );
}

/// The complete set of text roles. Reach them through `context.type`.
///
/// | Role | Use |
/// | --- | --- |
/// | hero | The greeting and full-screen moments |
/// | title | One per page |
/// | heading | Sections, sheets, the main line of a painted card |
/// | lead | Row and card titles |
/// | body | Reading text |
/// | label | Buttons, chips, tabs |
/// | meta | Supporting text, in ink2 |
/// | micro | Tags and captions, in ink2 |
/// | code | Course codes, times and references inside running text |
@immutable
class RidgeText {
  const RidgeText(this.colors);

  final RidgeColors colors;

  TextStyle get hero => RidgeType.hero.copyWith(color: colors.ink);
  TextStyle get title => RidgeType.title.copyWith(color: colors.ink);
  TextStyle get heading => RidgeType.heading.copyWith(color: colors.ink);
  TextStyle get lead => RidgeType.lead.copyWith(color: colors.ink);
  TextStyle get body => RidgeType.body.copyWith(color: colors.ink);
  TextStyle get label => RidgeType.label.copyWith(color: colors.ink);
  TextStyle get meta => RidgeType.meta.copyWith(color: colors.ink2);
  TextStyle get micro => RidgeType.micro.copyWith(color: colors.ink2);
  TextStyle get code => RidgeType.meta.copyWith(
    color: colors.ink2,
    fontWeight: FontWeight.w500,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  TextStyle figure(double size, {bool tabular = false}) =>
      RidgeType.figure(size, color: colors.ink, tabular: tabular);
}
