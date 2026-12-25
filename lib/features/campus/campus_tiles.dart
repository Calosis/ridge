import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/maps/map_service.dart';
import '../../theme/ridge_theme.dart';

/// The tiles of [service], redrawn in Ridge's pigments with one colour matrix.
///
/// By day white becomes paper and black becomes navy ink, at half the colour.
/// At night lightness is exchanged, so paper turns to the indigo of the evening
/// sky and labels to pale ink, while parks stay green and water stays blue.
class CampusTiles extends StatefulWidget {
  const CampusTiles({
    super.key,
    required this.onError,
    this.service = MapService.openStreetMap,
    this.provider,
  });

  final VoidCallback onError;

  final MapService service;

  /// Tiles are fetched from [service] unless a test supplies its own.
  final TileProvider? provider;

  @override
  State<CampusTiles> createState() => _CampusTilesState();
}

class _CampusTilesState extends State<CampusTiles> {
  late final _client = mapClient();
  late final _provider =
      widget.provider ??
      NetworkTileProvider(
        httpClient: _client,
        headers: {'User-Agent': mapUserAgent},
      );

  // One instance, so moving the sheet or choosing a filter never touches it.
  late Widget tiles = _tiles();

  Widget _tiles() => TileLayer(
    urlTemplate: widget.service.tiles,
    userAgentPackageName: 'za.ridge',
    tileProvider: _provider,
    errorTileCallback: (_, _, _) => widget.onError(),
  );

  @override
  void didUpdateWidget(CampusTiles old) {
    super.didUpdateWidget(old);
    if (old.service.tiles != widget.service.tiles) tiles = _tiles();
  }

  @override
  void dispose() {
    if (widget.provider == null) _client.close();
    super.dispose();
  }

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
