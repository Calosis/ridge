import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Soft round tufts, from which every cloud and bank of mist here is built.
///
/// All tufts of a picture are one mesh with the colours in its corners, in the
/// order in which they were added. A gradient for each of them would do as
/// well, but Flutter lays a fine pattern of dots over every gradient, and under
/// a hundred of them on top of each other a phone shows that pattern.
class SoftTufts {
  /// [airy] or [full].
  SoftTufts([this._fall = airy]);

  /// How far from the middle, and how much is left there.
  static const airy = [
    (.38, .94),
    (.62, .62),
    (.82, .22),
    (.93, .05),
    (1.0, 0.0),
  ];
  static const full = [
    (.34, .94),
    (.58, .66),
    (.78, .26),
    (.91, .06),
    (1.0, 0.0),
  ];

  final List<(double, double)> _fall;
  final _places = <double>[];
  final _colors = <int>[];

  static const _around = 20, _rings = 5;

  /// Points of one tuft.
  static const _points = 1 + _rings * _around;

  /// As many as 16 bits can count.
  static const _most = 0xFFFF ~/ _points;

  /// The directions of a ring, and those of the next one, which is turned by
  /// half a step.
  static final _turns = [
    for (final half in const [0.0, .5])
      [
        for (var i = 0; i < _around; i++)
          (
            x: math.cos((i + half) * 2 * math.pi / _around),
            y: math.sin((i + half) * 2 * math.pi / _around),
          ),
      ],
  ];

  /// The triangles of one tuft.
  static final _triangles = () {
    final corners = <int>[];
    for (var ring = 0; ring < _rings; ring++) {
      final outer = 1 + ring * _around, inner = outer - _around;
      // One of two rings is half a step ahead of the other.
      final (behind, ahead) = ring.isOdd ? (inner, outer) : (outer, inner);
      for (var i = 0; i < _around; i++) {
        final next = (i + 1) % _around;
        corners.addAll(
          ring == 0
              ? [0, outer + i, outer + next]
              : [
                  ...[behind + i, ahead + i, behind + next],
                  ...[ahead + i, behind + next, ahead + next],
                ],
        );
      }
    }
    return corners;
  }();

  void add(
    ui.Color color,
    double x,
    double y,
    double rx,
    double ry,
    double strength,
  ) {
    int shade(double left) => color
        .withValues(alpha: (color.a * strength * left).clamp(0, 1))
        .toARGB32();

    _places
      ..add(x)
      ..add(y);
    _colors.add(shade(1));
    for (final (ring, (at, left)) in _fall.indexed) {
      final tone = shade(left);
      for (final turn in _turns[ring % 2]) {
        _places
          ..add(x + turn.x * rx * at)
          ..add(y + turn.y * ry * at);
        _colors.add(tone);
      }
    }
  }

  void paint(ui.Canvas canvas) {
    final count = _colors.length ~/ _points;
    for (var from = 0; from < count; from += _most) {
      final to = math.min(count, from + _most);
      final mesh = ui.Vertices.raw(
        ui.VertexMode.triangles,
        Float32List.fromList(
          _places.sublist(from * _points * 2, to * _points * 2),
        ),
        colors: Int32List.fromList(
          _colors.sublist(from * _points, to * _points),
        ),
        indices: Uint16List.fromList([
          for (var tuft = 0; tuft < to - from; tuft++)
            for (final corner in _triangles) tuft * _points + corner,
        ]),
      );
      canvas.drawVertices(mesh, ui.BlendMode.dst, ui.Paint());
      mesh.dispose();
    }
  }
}
