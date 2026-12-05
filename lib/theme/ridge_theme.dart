import 'package:figma_squircle/figma_squircle.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';
import 'package:transition_lab/transition_lab.dart';

/// The Ridge design system. Feature widgets only consume semantic tokens.
@immutable
class RidgeColors extends ThemeExtension<RidgeColors> {
  const RidgeColors({
    required this.canvas,
    required this.surface,
    required this.sunk,
    required this.line,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.primary,
    required this.onPrimary,
    required this.protea,
    required this.fynbos,
    required this.atlantic,
    required this.amber,
    required this.signal,
    required this.erica,
    required this.kelp,
    required this.disa,
    required this.restio,
  });

  final Color canvas;
  final Color surface;
  final Color sunk;
  final Color line;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color primary;
  final Color onPrimary;
  final Color protea;
  final Color fynbos;
  final Color atlantic;
  final Color amber;
  final Color signal;
  final Color erica;
  final Color kelp;
  final Color disa;
  final Color restio;

  static const peakNavy = Color(0xFF0B2A4A);
  static const cream = Color(0xFFF4EFE7);
  static const safetyBackground = Color(0xFF120A0D);
  static const safetyRed = Color(0xFFE2362E);
  static const day = RidgeColors(
    canvas: cream,
    surface: Color(0xFFFFFCF7),
    sunk: Color(0xFFEBE4D9),
    line: Color(0xFFE2DACD),
    ink: Color(0xFF0F1C2E),
    ink2: Color(0xFF4E5868),
    ink3: Color(0xFF8C93A0),
    primary: peakNavy,
    onPrimary: cream,
    protea: Color(0xFFE0517A),
    fynbos: Color(0xFF3C7A57),
    atlantic: Color(0xFF2E6BD9),
    amber: Color(0xFFD98B1F),
    signal: safetyRed,
    erica: Color(0xFF8A6BD1),
    kelp: Color(0xFF2F8C8C),
    disa: Color(0xFFE8643C),
    restio: Color(0xFFA17D22),
  );

  // The same paper-and-ink palette after dark: warm lettering, charcoal
  // surfaces and quieter pigments, rather than blue-black and icy white.
  static const night = RidgeColors(
    canvas: Color(0xFF1C2326),
    surface: Color(0xFF273034),
    sunk: Color(0xFF171E21),
    line: Color(0xFF374246),
    ink: Color(0xFFF3ECE1),
    ink2: Color(0xFFB9BDBB),
    ink3: Color(0xFF94A09F),
    primary: Color(0xFFE9DFCF),
    onPrimary: Color(0xFF20282D),
    protea: Color(0xFFD990A4),
    fynbos: Color(0xFF99B99F),
    atlantic: Color(0xFF96B5CE),
    amber: Color(0xFFD8B784),
    signal: Color(0xFFFF5A4F),
    erica: Color(0xFFB7AACB),
    kelp: Color(0xFF8FBAB5),
    disa: Color(0xFFD9A18A),
    restio: Color(0xFFBDB58C),
  );

  List<Color> get _values => [
    canvas,
    surface,
    sunk,
    line,
    ink,
    ink2,
    ink3,
    primary,
    onPrimary,
    protea,
    fynbos,
    atlantic,
    amber,
    signal,
    erica,
    kelp,
    disa,
    restio,
  ];

  @override
  RidgeColors copyWith() => this;

  @override
  RidgeColors lerp(covariant RidgeColors? other, double t) {
    if (other == null) return this;

    final c = List.generate(
      _values.length,
      (i) => Color.lerp(_values[i], other._values[i], t)!,
    );
    return RidgeColors(
      canvas: c[0],
      surface: c[1],
      sunk: c[2],
      line: c[3],
      ink: c[4],
      ink2: c[5],
      ink3: c[6],
      primary: c[7],
      onPrimary: c[8],
      protea: c[9],
      fynbos: c[10],
      atlantic: c[11],
      amber: c[12],
      signal: c[13],
      erica: c[14],
      kelp: c[15],
      disa: c[16],
      restio: c[17],
    );
  }

  Color course(String code) {
    // A stable hash, shared by the agenda, next-up card and results.
    final hash = code.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x7fffffff);
    return [atlantic, protea, fynbos, erica, kelp, disa, restio][hash % 7];
  }
}

extension RidgeContext on BuildContext {
  RidgeColors get rc =>
      Theme.of(this).extension<RidgeColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? RidgeColors.night
          : RidgeColors.day);

  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}

abstract final class RidgeMotion {
  static const quick = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 280);
  static const emphasized = Duration(milliseconds: 400);
  static const exit = Duration(milliseconds: 240);
  static const sky = Duration(milliseconds: 600);
  static const curve = Cubic(.2, 0, 0, 1);
  static const enter = Cubic(.05, .7, .1, 1);
}

abstract final class RidgeType {
  static TextStyle display(double size, {Color? color}) => TextStyle(
    fontFamily: 'Fraunces',
    fontSize: size,
    height: 1.05,
    fontWeight: FontWeight.w400,
    letterSpacing: -size * .025,
    color: color,
    fontVariations: const [
      FontVariation('SOFT', 80),
      FontVariation('opsz', 96),
    ],
  );

  static TextStyle mono({double size = 12.5, Color? color}) => TextStyle(
    fontFamily: 'GeistMono',
    fontSize: size,
    color: color,
    letterSpacing: .25,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

SmoothRectangleBorder ridgeShape(
  double radius, {
  BorderSide side = BorderSide.none,
}) => SmoothRectangleBorder(
  side: side,
  borderRadius: SmoothBorderRadius(cornerRadius: radius, cornerSmoothing: .6),
);

ThemeData ridgeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? RidgeColors.night : RidgeColors.day;
  var scheme =
      ColorScheme.fromSeed(
        seedColor: RidgeColors.peakNavy,
        brightness: brightness,
      ).copyWith(
        primary: c.primary,
        onPrimary: c.onPrimary,
        surface: c.surface,
        onSurface: c.ink,
        onSurfaceVariant: c.ink2,
        outline: c.ink3,
        outlineVariant: c.line,
        surfaceContainerHighest: c.sunk,
        primaryContainer: c.fynbos.withValues(alpha: .15),
        onPrimaryContainer: c.fynbos,
        error: c.amber,
        errorContainer: c.amber.withValues(alpha: .14),
      );
  if (dark) {
    // Material controls and overlays use the same surface ladder as Ridge cards.
    // Avoid falling back to the seed's unrelated blue/purple elevation colours.
    scheme = scheme.copyWith(
      secondary: c.kelp,
      onSecondary: c.onPrimary,
      secondaryContainer: c.kelp.withValues(alpha: .14),
      onSecondaryContainer: c.kelp,
      tertiary: c.amber,
      onTertiary: c.onPrimary,
      tertiaryContainer: c.amber.withValues(alpha: .14),
      onTertiaryContainer: c.amber,
      primaryContainer: c.sunk,
      onPrimaryContainer: c.ink,
      surfaceDim: c.canvas,
      surfaceBright: const Color(0xFF3A454A),
      surfaceContainerLowest: c.sunk,
      surfaceContainerLow: c.canvas,
      surfaceContainer: c.surface,
      surfaceContainerHigh: const Color(0xFF303A3F),
      surfaceContainerHighest: const Color(0xFF3A454A),
      surfaceTint: Colors.transparent,
      inverseSurface: c.ink,
      onInverseSurface: c.canvas,
      inversePrimary: RidgeColors.peakNavy,
    );
  }
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Geist',
    scaffoldBackgroundColor: c.canvas,
  );
  return base.copyWith(
    extensions: [c],
    dialogTheme: dark
        ? DialogThemeData(
            backgroundColor: c.surface,
            surfaceTintColor: Colors.transparent,
          )
        : base.dialogTheme,
    popupMenuTheme: dark
        ? PopupMenuThemeData(
            color: c.surface,
            surfaceTintColor: Colors.transparent,
          )
        : base.popupMenuTheme,
    textSelectionTheme: dark
        ? TextSelectionThemeData(
            cursorColor: c.primary,
            selectionColor: c.atlantic.withValues(alpha: .25),
            selectionHandleColor: c.atlantic,
          )
        : base.textSelectionTheme,
    textTheme: base.textTheme
        .copyWith(
          displayLarge: RidgeType.display(72),
          displayMedium: RidgeType.display(38),
          headlineLarge: RidgeType.display(34),
          headlineMedium: RidgeType.display(30),
          headlineSmall: RidgeType.display(24),
          titleLarge: const TextStyle(
            fontFamily: 'Geist',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -.3,
          ),
          bodyLarge: const TextStyle(
            fontFamily: 'Geist',
            fontSize: 15,
            height: 1.45,
          ),
          bodyMedium: const TextStyle(
            fontFamily: 'Geist',
            fontSize: 13.5,
            height: 1.4,
          ),
          bodySmall: TextStyle(
            fontFamily: 'Geist',
            fontSize: 12.5,
            height: 1.4,
            color: c.ink2,
          ),
        )
        .apply(bodyColor: c.ink, displayColor: c.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: c.canvas,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Geist',
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: c.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: ridgeShape(
        22,
        side: BorderSide(color: c.line.withValues(alpha: .65)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: ridgeShape(16),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(
          fontFamily: 'Geist',
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: ridgeShape(16),
        side: BorderSide(color: c.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c.atlantic, width: 1.5),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: c.line),
      selectedColor: c.primary,
      backgroundColor: c.surface,
      showCheckmark: false,
      labelStyle: TextStyle(
        fontFamily: 'Geist',
        fontSize: 12.5,
        color: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.onPrimary : c.ink,
        ),
      ),
      secondaryLabelStyle: TextStyle(
        fontFamily: 'Geist',
        fontSize: 12.5,
        color: c.onPrimary,
      ),
      checkmarkColor: c.onPrimary,
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1, thickness: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      constraints: base.platform == TargetPlatform.android
          ? const BoxConstraints(minWidth: double.infinity)
          : null,
      shape: base.platform == TargetPlatform.android
          ? const SmoothRectangleBorder(
              borderRadius: SmoothBorderRadius.only(
                topLeft: SmoothRadius(cornerRadius: 30, cornerSmoothing: .6),
                topRight: SmoothRadius(cornerRadius: 30, cornerSmoothing: .6),
              ),
            )
          : ridgeShape(30),
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.primary,
      contentTextStyle: TextStyle(fontFamily: 'Geist', color: c.onPrimary),
      behavior: SnackBarBehavior.floating,
      shape: const StadiumBorder(),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.fynbos : c.line,
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: SharedAxisPageTransitionsBuilder(
          duration: Duration(milliseconds: 340),
          distance: 24,
        ),
        TargetPlatform.iOS: SharedAxisPageTransitionsBuilder(
          duration: Duration(milliseconds: 340),
          distance: 24,
        ),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
