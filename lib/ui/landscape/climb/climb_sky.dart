import 'package:material_ui/material_ui.dart';

import '../range/range_painters.dart';
import '../sky_art.dart';

/// The sky over a climb. Its sun or moon hangs in the free piece between the
/// words on the left and the summit on the right, and nowhere if there is none.
class ClimbSkyPainter extends RangeSkyPainter {
  const ClimbSkyPainter({
    required super.look,
    required super.date,
    required super.words,
    required this.until,
  });

  /// Where the summit begins, or what stands on it.
  final double until;

  @override
  Offset? place(Size size) {
    const least = SkyArt.sunRadius + 8;
    return until - words.width < least * 2
        ? null
        : Offset((words.width + until) / 2, 40);
  }

  @override
  bool shouldRepaint(ClimbSkyPainter old) =>
      old.until != until || super.shouldRepaint(old);
}
