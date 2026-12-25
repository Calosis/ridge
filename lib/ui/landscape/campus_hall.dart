import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The hall over its steps on Upper Campus, between two wings with creepers.
/// The poster of a university date and the terms of the academic year share it.
abstract final class CampusHall {
  static const _stone = Color(0xFFF3E6CD), _shade = Color(0xFFD3BE9C);

  /// The house, with the foot of its columns at [foot] and [m] as its middle.
  /// [land] gives a colour the light of the picture, and [pane] is the glass.
  /// [ivy] paints what grows on a wing, from its outer edge at the ground;
  /// `inwards` is the way to the porch.
  static void house(
    Canvas c,
    double m,
    double foot, {
    required Paint Function(Color own) land,
    required Paint pane,
    required void Function(Offset corner, double inwards) ivy,
  }) {
    for (final side in const [-1.0, 1.0]) {
      final from = m + side * 30, to = m + side * 56;
      final wing = Rect.fromLTRB(
        math.min(from, to),
        foot - 31,
        math.max(from, to),
        foot + 5,
      );
      c
        ..drawRect(wing, land(const Color(0xFFE6D3B1)))
        ..drawRect(
          Rect.fromLTRB(
            wing.left - 1.5,
            foot - 35,
            wing.right + 1.5,
            foot - 30,
          ),
          land(const Color(0xFFB9603F)),
        );
      for (var i = 0; i < 6; i++) {
        final x = wing.left + 5 + i % 3 * 8.0, y = foot - 25 + i ~/ 3 * 14;
        c.drawRect(Rect.fromLTRB(x - 2, y, x + 2, y + 7.4), pane);
      }
      ivy(Offset(to, foot + 4), -side);
    }
    // The porch: a dark wall, six columns, the gable.
    c
      ..drawRect(
        Rect.fromLTRB(m - 31, foot - 38, m + 31, foot),
        land(const Color(0xFF9A7F63)),
      )
      ..drawRect(Rect.fromLTRB(m - 4.4, foot - 23, m + 4.4, foot), pane);
    for (var i = 0; i < 6; i++) {
      final x = m - 27.5 + i * 11;
      c
        ..drawRect(
          Rect.fromLTRB(x - 2.4, foot - 36, x + 2.4, foot),
          land(_stone),
        )
        ..drawRect(
          Rect.fromLTRB(x + .9, foot - 36, x + 2.4, foot),
          land(_shade),
        )
        ..drawRect(
          Rect.fromLTRB(x - 3.4, foot - 38, x + 3.4, foot - 35),
          land(_stone),
        );
    }
    void gable(double half, double low, double top, Color color) => c.drawPath(
      Path()..addPolygon([
        Offset(m - half, foot - low),
        Offset(m, foot - top),
        Offset(m + half, foot - low),
      ], true),
      land(color),
    );
    gable(36, 42, 58.4, _shade);
    gable(28, 43.4, 55.6, _stone);
    c
      ..drawRect(
        Rect.fromLTRB(m - 34, foot - 43, m + 34, foot - 37.4),
        land(_stone),
      )
      ..drawRect(
        Rect.fromLTRB(m - 34, foot - 38.4, m + 34, foot - 37.2),
        land(_shade),
      );
  }

  /// The wide steps down from it, [count] of them.
  static void steps(
    Canvas c,
    double m,
    double foot, {
    required Paint Function(Color own) land,
    int count = 7,
  }) {
    for (var i = 0; i < count; i++) {
      final y = foot - .5 + i * 4.2, half = 35 + i * 3.4;
      c
        ..drawRect(
          Rect.fromLTRB(m - half, y, m + half, y + 4.4),
          land(const Color(0xFFCDB690)),
        )
        ..drawRect(
          Rect.fromLTRB(m - half, y, m + half, y + 1.9),
          land(const Color(0xFFF6EAD3)),
        );
    }
  }
}
