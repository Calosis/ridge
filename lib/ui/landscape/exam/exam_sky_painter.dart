import 'package:material_ui/material_ui.dart';

import '../art_cache.dart';
import '../campus_landscape_painter.dart';
import '../campus_sky.dart';
import '../landscape_look.dart';
import '../landscape_view.dart';

/// The mountain in the light of the hour at which an exam starts, for one that
/// isn't written in an exam hall: online, in a lab or in a lecture theatre.
/// Nobody should look for a hall there.
class ExamSkyPainter extends CustomPainter {
  const ExamSkyPainter({
    required this.time,
    required this.brightness,
    required this.paper,
    required this.words,
  });

  /// Campus time.
  final DateTime time;
  final Brightness brightness;

  /// What the hills run into.
  final Color paper;

  /// Where the sky stays calm.
  final Rect words;

  /// The mountain stands to the right of the words.
  static const _view = LandscapeView(
    center: .5,
    wide: WideFraming(center: .5, anchor: .74, reach: .33, sink: 0),
  );

  static CampusSky _sky(DateTime time, Brightness brightness) =>
      CampusSky.at(time).forAppearance(brightness);

  static Color ink(DateTime time, Brightness brightness) =>
      _sky(time, brightness).text;

  static final _pictures =
      PictureCache<(DateTime, Brightness, Color, Rect, Size)>(4);

  void _paint(Canvas canvas, Size size) {
    final scene = LandscapeScene(
      look: LandscapeLook(
        sky: _sky(time, brightness),
        light: MountainLight.at(time, null),
        canvas: paper,
        weather: null,
      ),
      date: time,
      height: size.height,
      pan: const LandscapePan.still(_view),
      words: [words],
    );
    for (final painter in [
      SkyPainter(scene),
      MountainPainter(scene),
      ForegroundPainter(scene),
    ]) {
      canvas.save();
      painter.paint(canvas, size);
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawPicture(
        _pictures.of((
          time,
          brightness,
          paper,
          words,
          size,
        ), (canvas) => _paint(canvas, size)),
      );
  }

  @override
  bool shouldRepaint(ExamSkyPainter old) =>
      old.time != time ||
      old.brightness != brightness ||
      old.paper != paper ||
      old.words != words;
}
