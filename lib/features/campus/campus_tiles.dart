import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// OpenStreetMap's tiles, redrawn in Ridge's pigments with one colour matrix.
///
/// By day white becomes paper and black becomes navy ink, at half the colour.
/// At night lightness is exchanged, so paper turns to the indigo of the evening
/// sky and labels to pale ink, while parks stay green and water stays blue.
class CampusTiles extends StatefulWidget {
  const CampusTiles({super.key, required this.onError, this.provider});

  final VoidCallback onError;

  /// Tiles are fetched from OpenStreetMap unless a test supplies its own.
  final TileProvider? provider;

  @override
  State<CampusTiles> createState() => _CampusTilesState();
}

class _CampusTilesState extends State<CampusTiles> {
  // One instance, so moving the sheet or choosing a filter never touches it.
  late final Widget tiles = TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'za.ridge',
    tileProvider: widget.provider,
    errorTileCallback: (_, _, _) => widget.onError(),
  );

  @override
  Widget build(BuildContext context) =>
      ColorFiltered(colorFilter: context.isNight ? _night : _day, child: tiles);
}

final _day = _tint(
  white: const [255, 251, 243],
  black: const [20, 34, 56],
  chroma: .52,
);

final _night = _tint(
  white: const [36, 32, 56],
  black: const [242, 230, 226],
  chroma: .19,
);

/// Maps the luminance range onto [black]..[white] and keeps [chroma] of each
/// pixel's own colour on top.
ColorFilter _tint({
  required List<double> white,
  required List<double> black,
  required double chroma,
}) {
  const luminance = [.2126, .7152, .0722];
  return ColorFilter.matrix([
    for (var row = 0; row < 3; row++) ...[
      for (var column = 0; column < 3; column++)
        (white[row] - black[row]) / 255 * luminance[column] +
            chroma * ((row == column ? 1 : 0) - luminance[column]),
      0,
      black[row],
    ],
    0, 0, 0, 1, 0, //
  ]);
}
