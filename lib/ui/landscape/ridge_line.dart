import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'mountain_art.dart';
import 'mountain_trace.dart';

final _contour = _line(MountainTrace.contour);
final _mark = _line(MountainTrace.mark);

Path _line(String outline) {
  final points = tracePoints(outline);
  final left = points.first.dx, right = points.last.dx;
  return Path()..addPolygon([
    for (final p in points)
      Offset((p.dx - left) * 400 / (right - left), 92 + p.dy * .8),
  ], false);
}

/// The skyline from Devil's Peak to Lion's Head as one open line, in a box of
/// 400 by 100. The same mountain as the landscape, reduced for small sizes.
Path mountainContour() => Path.from(_contour);

class RidgeLine extends StatelessWidget {
  const RidgeLine({super.key, this.color, this.progress = 1, this.start = 0});

  final Color? color;
  final double progress;
  final double start;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _RidgeLinePainter(color ?? context.rc.ink3, progress, start),
  );
}

class _RidgeLinePainter extends CustomPainter {
  const _RidgeLinePainter(this.color, this.progress, this.start);

  final Color color;
  final double progress;
  final double start;

  // The loader draws this line on every frame, always at the same size.
  static Size? _size;
  static late Path _path;
  static late ui.PathMetric _metric;

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    if (_size != size) {
      _size = size;
      // Below the width of a word, only the landmarks still read as one.
      _path = (size.width < 60 ? _mark : _contour).transform(
        Matrix4.diagonal3Values(size.width / 400, size.height / 100, 1).storage,
      );
      _metric = _path.computeMetrics().first;
    }
    final from = start.clamp(0.0, 1.0), to = progress.clamp(0.0, 1.0);
    c.drawPath(
      from == 0 && to == 1
          ? _path
          : _metric.extractPath(_metric.length * from, _metric.length * to),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RidgeLinePainter old) =>
      old.color != color || old.progress != progress || old.start != start;
}
