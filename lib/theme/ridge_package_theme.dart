// Packages still look for this one. See [RidgePackageTheme].
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter show Theme, ThemeData;
import 'package:material_ui/material_ui.dart';

import 'ridge_theme.dart';

/// Ridge's appearance for packages that ask Flutter's own `Theme`.
///
/// Ridge takes its theme from `material_ui`, which is another widget. A package
/// that finds none falls back to a white page, also at night: it showed as a
/// flash whenever a page zoomed open.
class RidgePackageTheme extends StatelessWidget {
  const RidgePackageTheme({super.key, required this.child});

  final Widget child;

  static final _themes = {
    for (final (brightness, colors) in [
      (Brightness.light, RidgeColors.day),
      (Brightness.dark, RidgeColors.night),
    ])
      brightness: flutter.ThemeData(
        brightness: brightness,
        scaffoldBackgroundColor: colors.canvas,
      ),
  };

  @override
  Widget build(BuildContext context) =>
      flutter.Theme(data: _themes[Theme.of(context).brightness]!, child: child);
}
