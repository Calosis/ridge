import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';
import 'package:transition_lab/transition_lab.dart';

import 'ridge_colors.dart';
import 'ridge_type.dart';

export 'ridge_colors.dart';
export 'ridge_type.dart';

extension RidgeContext on BuildContext {
  /// Semantic colours for the current appearance.
  RidgeColors get rc =>
      Theme.of(this).extension<RidgeColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? RidgeColors.night
          : RidgeColors.day);

  /// Text roles, already coloured for the current appearance.
  RidgeText get type => RidgeText(rc);

  bool get isNight => Theme.of(this).brightness == Brightness.dark;

  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);

  /// How long something here takes to change its colour or shape: no time with
  /// reduced motion, and none while nobody sees it. A page behind another one
  /// stands still, so it would keep its old colours until it is seen again.
  Duration motion(Duration duration) =>
      reduceMotion || !TickerMode.valuesOf(this).enabled
      ? Duration.zero
      : duration;
}

abstract final class RidgeMotion {
  static const quick = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 280);
  static const emphasized = Duration(milliseconds: 400);
  static const exit = Duration(milliseconds: 240);
  static const sky = Duration(milliseconds: 600);
  static const curve = Cubic(.2, 0, 0, 1);
  static const enter = Cubic(.05, .7, .1, 1);

  /// A small overshoot for things that land: selections, badges, checkmarks.
  static const settle = Cubic(.3, 1.45, .5, 1);
}

/// The only distances used between and inside components.
abstract final class RidgeSpace {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Left and right page margin, on every screen.
  static const double gutter = 20;

  /// Widest a column of content gets on tablets and in landscape.
  static const double maxContent = 640;

  /// The same for pages whose content uses columns.
  static const double maxWide = 1080;
}

/// The only corner sizes. Pick by what the thing is, not by how big it is.
abstract final class RidgeRadius {
  static const double sheet = 28;
  static const double card = 22;
  static const double control = 16;
  static const double tile = 12;
  static const double tag = 7;
}

OutlinedBorder ridgeShape(double radius, {BorderSide side = BorderSide.none}) =>
    RoundedSuperellipseBorder(
      side: side,
      borderRadius: BorderRadius.circular(radius),
    );

ThemeData ridgeTheme(Brightness brightness, {RidgeColors? colors}) {
  final dark = brightness == Brightness.dark;
  final c = colors ?? (dark ? RidgeColors.night : RidgeColors.day);
  final t = RidgeText(c);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: RidgeColors.day.primary,
        brightness: brightness,
      ).copyWith(
        primary: c.primary,
        onPrimary: c.onPrimary,
        primaryContainer: c.washOf(c.atlantic),
        onPrimaryContainer: c.link,
        secondary: c.link,
        onSecondary: dark ? c.canvas : Colors.white,
        secondaryContainer: c.sunk,
        onSecondaryContainer: c.ink,
        tertiary: c.sun,
        onTertiary: c.onSun,
        tertiaryContainer: c.washOf(c.sun),
        onTertiaryContainer: c.ink,
        error: c.signal,
        onError: dark ? c.canvas : Colors.white,
        errorContainer: c.washOf(c.signal),
        onErrorContainer: c.signal,
        surface: c.surface,
        onSurface: c.ink,
        onSurfaceVariant: c.ink2,
        surfaceDim: c.canvas,
        surfaceBright: c.raised,
        surfaceContainerLowest: c.sunk,
        surfaceContainerLow: c.canvas,
        surfaceContainer: c.surface,
        surfaceContainerHigh: c.raised,
        surfaceContainerHighest: dark ? c.raised : c.sunk,
        surfaceTint: Colors.transparent,
        outline: c.ink3,
        outlineVariant: c.line,
        inverseSurface: c.ink,
        onInverseSurface: c.canvas,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: RidgeType.family,
    scaffoldBackgroundColor: c.canvas,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(RidgeRadius.control),
    borderSide: BorderSide.none,
  );
  return base.copyWith(
    extensions: [c],
    textTheme: base.textTheme
        .copyWith(
          displayLarge: t.hero,
          displayMedium: t.hero,
          displaySmall: t.title,
          headlineLarge: t.title,
          headlineMedium: t.title,
          headlineSmall: t.heading,
          titleLarge: t.heading,
          titleMedium: t.lead,
          titleSmall: t.label,
          bodyLarge: t.body,
          bodyMedium: t.body,
          bodySmall: t.meta,
          labelLarge: t.label,
          labelMedium: t.meta,
          labelSmall: t.micro,
        )
        .apply(displayColor: c.ink),
    iconTheme: IconThemeData(color: c.ink, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: c.canvas,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      titleTextStyle: t.lead,
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: RidgeSpace.m),
      shape: ridgeShape(RidgeRadius.card),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: ridgeShape(RidgeRadius.control),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        textStyle: t.label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 50),
        foregroundColor: c.ink,
        shape: ridgeShape(RidgeRadius.control),
        side: BorderSide(color: c.line, width: 1.5),
        textStyle: t.label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: c.link,
        shape: ridgeShape(RidgeRadius.control),
        textStyle: t.label,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(44, 44),
        iconSize: 22,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: t.body.copyWith(color: c.ink3),
      labelStyle: t.body.copyWith(color: c.ink2),
      floatingLabelStyle: t.meta.copyWith(color: c.link),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: field,
      enabledBorder: field,
      disabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: c.link, width: 2),
      ),
      errorBorder: field.copyWith(
        borderSide: BorderSide(color: c.signal, width: 1.5),
      ),
      focusedErrorBorder: field.copyWith(
        borderSide: BorderSide(color: c.signal, width: 2),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: BorderSide(color: c.line),
      selectedColor: c.primary,
      backgroundColor: c.surface,
      showCheckmark: false,
      labelStyle: t.label.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.onPrimary : c.ink,
        ),
      ),
      secondaryLabelStyle: t.label.copyWith(color: c.onPrimary),
      checkmarkColor: c.onPrimary,
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: c.raised,
      surfaceTintColor: Colors.transparent,
      shape: ridgeShape(RidgeRadius.sheet),
      titleTextStyle: t.heading,
      contentTextStyle: t.body.copyWith(color: c.ink2),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.raised,
      surfaceTintColor: Colors.transparent,
      shape: ridgeShape(RidgeRadius.control),
      textStyle: t.body,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.link,
      selectionColor: c.link.withValues(alpha: .28),
      selectionHandleColor: c.link,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.link,
      linearTrackColor: c.sunk,
      circularTrackColor: c.sunk,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: ShapeDecoration(
        color: c.ink,
        shape: ridgeShape(RidgeRadius.tile),
      ),
      textStyle: t.meta.copyWith(color: c.canvas),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.raised,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: c.scrim,
      constraints: const BoxConstraints(
        minWidth: double.infinity,
        maxWidth: double.infinity,
      ),
      shape: const RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(RidgeRadius.sheet),
        ),
      ),
      dragHandleColor: c.line,
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      actionTextColor: dark ? RidgeColors.day.link : RidgeColors.toastLink,
      contentTextStyle: t.label.copyWith(color: c.canvas),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: ridgeShape(RidgeRadius.control),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(
        dark ? c.paint(RidgeHue.fynbos).onSolid : Colors.white,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? c.paint(RidgeHue.fynbos).solid
            : c.ink3,
      ),
    ),
    // Without a colour of its own, the package takes one from Flutter's theme,
    // which is not in Ridge's tree: every page would open through white.
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in [TargetPlatform.android, TargetPlatform.iOS])
          platform: SharedAxisPageTransitionsBuilder(
            duration: const Duration(milliseconds: 340),
            distance: 24,
            fillColor: c.canvas,
          ),
        TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
