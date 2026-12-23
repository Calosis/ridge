import 'package:material_ui/material_ui.dart';

/// Paint for things that belong to the student: courses, routes, services.
///
/// The neutrals stay quiet so that these can be loud. A hue is always used
/// through [RidgePaint], never as a loose colour, so a course looks the same on
/// Today, in the timetable, in Amathuba and in the results.
enum RidgeHue { atlantic, protea, fynbos, erica, kelp, disa, restio }

/// One hue in the four strengths the interface needs.
@immutable
class RidgePaint {
  const RidgePaint({
    required this.solid,
    required this.tone,
    required this.wash,
    this.onSolid = const Color(0xFFFFFBF3),
  });

  /// A painted block. Text and icons on it use [onSolid].
  final Color solid;
  final Color onSolid;

  /// Readable as text or an icon on canvas, surface and [wash].
  final Color tone;

  /// A tinted background behind [tone].
  final Color wash;

  /// Secondary text on [solid]. Still above 4.5:1.
  Color get onSolid2 => onSolid.withValues(alpha: .88);
}

/// Semantic colours. Day is navy ink on cream paper; night is cream ink on the
/// navy of the evening sky. The same two pigments, exchanged.
@immutable
class RidgeColors extends ThemeExtension<RidgeColors> {
  const RidgeColors({
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.sunk,
    required this.line,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.primary,
    required this.onPrimary,
    required this.link,
    required this.sun,
    required this.onSun,
    required this.amber,
    required this.signal,
    required this.scrim,
    required this.shadow,
    required this.atlantic,
    required this.protea,
    required this.fynbos,
    required this.erica,
    required this.kelp,
    required this.disa,
    required this.restio,
    required this.solids,
    required this.washStrength,
  });

  /// The page itself. The landscape's haze dissolves into this colour.
  final Color canvas;

  /// Cards and grouped rows, one step above [canvas].
  final Color surface;

  /// Sheets, dialogs and floating controls, one step above [surface].
  final Color raised;

  /// Wells: segmented tracks, code, skeletons, inset fields on a card.
  final Color sunk;
  final Color line;

  final Color ink;
  final Color ink2;
  final Color ink3;

  /// Filled actions and selection. Use [link] for the same idea as text.
  final Color primary;
  final Color onPrimary;
  final Color link;

  /// Reserved for the present moment: the now line, a live class, a countdown.
  final Color sun;
  final Color onSun;

  /// Caution. Always paired with a warning icon.
  final Color amber;

  /// Errors, destructive actions and Campus Protection.
  final Color signal;

  final Color scrim;
  final Color shadow;

  // Hue tones, readable as text and icons.
  final Color atlantic;
  final Color protea;
  final Color fynbos;
  final Color erica;
  final Color kelp;
  final Color disa;
  final Color restio;

  /// Block colours, in [RidgeHue] order. White text clears 4.5:1 on each.
  final List<Color> solids;
  final double washStrength;

  static const safetyBackground = Color(0xFF16090C);
  static const safetyRed = Color(0xFFD3302A);

  static const day = RidgeColors(
    canvas: Color(0xFFF4EFE7),
    surface: Color(0xFFFFFCF7),
    raised: Color(0xFFFFFCF7),
    sunk: Color(0xFFEAE3D7),
    line: Color(0xFFE0D7C9),
    ink: Color(0xFF0F1C2E),
    ink2: Color(0xFF4A5464),
    ink3: Color(0xFF656C79),
    primary: Color(0xFF0B2A4A),
    onPrimary: Color(0xFFF8F3EA),
    link: Color(0xFF1C4F8C),
    sun: Color(0xFFF0A83A),
    onSun: Color(0xFF0F1C2E),
    amber: Color(0xFF955207),
    signal: Color(0xFFC22F25),
    scrim: Color(0x800B1626),
    shadow: Color(0x1A3A2C14),
    atlantic: Color(0xFF2557A8),
    protea: Color(0xFFB2355C),
    fynbos: Color(0xFF2D6B49),
    erica: Color(0xFF6A4CB0),
    kelp: Color(0xFF1D6C72),
    disa: Color(0xFFAF4520),
    restio: Color(0xFF765A12),
    solids: [
      Color(0xFF2C5690),
      Color(0xFFA53F5F),
      Color(0xFF336B4D),
      Color(0xFF5E4A94),
      Color(0xFF296A70),
      Color(0xFFAC4E2B),
      Color(0xFF7A6120),
    ],
    washStrength: .11,
  );

  static const night = RidgeColors(
    canvas: Color(0xFF101B2A),
    surface: Color(0xFF1A2839),
    raised: Color(0xFF23344A),
    sunk: Color(0xFF0C1521),
    line: Color(0xFF30425A),
    ink: Color(0xFFF5EEE2),
    ink2: Color(0xFFBEC1C4),
    ink3: Color(0xFF98A2AE),
    primary: Color(0xFFF0E4CF),
    onPrimary: Color(0xFF14202F),
    link: Color(0xFFF0CF9A),
    sun: Color(0xFFF5BC5C),
    onSun: Color(0xFF14202F),
    amber: Color(0xFFF0B57C),
    signal: Color(0xFFFF8B7E),
    scrim: Color(0xA6060C14),
    shadow: Color(0x59000000),
    atlantic: Color(0xFF9FC1EA),
    protea: Color(0xFFF0A0B6),
    fynbos: Color(0xFF9FCFAC),
    erica: Color(0xFFC6B5EB),
    kelp: Color(0xFF92CDC8),
    disa: Color(0xFFF0AE90),
    restio: Color(0xFFD8CB94),
    solids: [
      Color(0xFF34629F),
      Color(0xFFAE4A69),
      Color(0xFF3A7556),
      Color(0xFF6A56A2),
      Color(0xFF30747A),
      Color(0xFFB45835),
      Color(0xFF846A27),
    ],
    washStrength: .24,
  );

  List<Color> get _tones => [
    atlantic,
    protea,
    fynbos,
    erica,
    kelp,
    disa,
    restio,
  ];

  RidgePaint paint(RidgeHue hue) => RidgePaint(
    solid: solids[hue.index],
    tone: _tones[hue.index],
    wash: washOf(_tones[hue.index]),
  );

  /// A neutral fill for tags and secondary buttons. Translucent at night, so
  /// that it shows on the page, on cards and on sheets alike.
  Color get neutralFill => _night ? ink.withValues(alpha: .10) : sunk;

  bool get _night => canvas.computeLuminance() < .2;

  /// The tinted background that belongs behind a tone used as text.
  ///
  /// Night tones are pale, so blending them directly gives grey. Their hue is
  /// deepened first, which keeps tints rich against the dark surface.
  Color washOf(Color tone) {
    var pigment = tone;
    if (_night) {
      final hsl = HSLColor.fromColor(tone);
      pigment = hsl
          .withSaturation((hsl.saturation * .9).clamp(0, 1))
          .withLightness(.46)
          .toColor();
    }
    return Color.alphaBlend(pigment.withValues(alpha: washStrength), surface);
  }

  /// A stable hue for a course code or route, shared by every feature.
  static RidgeHue hueFor(String key) {
    final hash = key.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x7fffffff);
    return const [
      RidgeHue.atlantic,
      RidgeHue.protea,
      RidgeHue.fynbos,
      RidgeHue.erica,
      RidgeHue.kelp,
      RidgeHue.disa,
      RidgeHue.restio,
    ][hash % 7];
  }

  RidgePaint coursePaint(String code) => paint(hueFor(code));

  /// The course hue as text or an icon.
  Color course(String code) => coursePaint(code).tone;

  @override
  RidgeColors copyWith() => this;

  @override
  RidgeColors lerp(covariant RidgeColors? other, double t) {
    if (other == null || identical(this, other)) return this;

    Color mix(Color Function(RidgeColors) pick) =>
        Color.lerp(pick(this), pick(other), t)!;
    return RidgeColors(
      canvas: mix((c) => c.canvas),
      surface: mix((c) => c.surface),
      raised: mix((c) => c.raised),
      sunk: mix((c) => c.sunk),
      line: mix((c) => c.line),
      ink: mix((c) => c.ink),
      ink2: mix((c) => c.ink2),
      ink3: mix((c) => c.ink3),
      primary: mix((c) => c.primary),
      onPrimary: mix((c) => c.onPrimary),
      link: mix((c) => c.link),
      sun: mix((c) => c.sun),
      onSun: mix((c) => c.onSun),
      amber: mix((c) => c.amber),
      signal: mix((c) => c.signal),
      scrim: mix((c) => c.scrim),
      shadow: mix((c) => c.shadow),
      atlantic: mix((c) => c.atlantic),
      protea: mix((c) => c.protea),
      fynbos: mix((c) => c.fynbos),
      erica: mix((c) => c.erica),
      kelp: mix((c) => c.kelp),
      disa: mix((c) => c.disa),
      restio: mix((c) => c.restio),
      solids: [
        for (var i = 0; i < solids.length; i++)
          Color.lerp(solids[i], other.solids[i], t)!,
      ],
      washStrength: washStrength + (other.washStrength - washStrength) * t,
    );
  }
}
