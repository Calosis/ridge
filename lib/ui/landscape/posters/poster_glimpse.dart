import 'package:material_ui/material_ui.dart';

import 'poster_painter.dart';

/// The part of a poster by which one knows it, for a small picture in a row.
class PosterGlimpsePainter extends CustomPainter {
  const PosterGlimpsePainter(this.poster, {required this.dark, this.veil});

  final Poster poster;
  final bool dark;

  /// Lies over what is past.
  final Color? veil;

  /// As wide as a poster on Home, whose middle is at [_middle].
  static const _wide = 260.0, _middle = _wide * .68;

  /// What to look at, from the middle of the poster, and how much of its
  /// height.
  static (Offset, double) _look(Poster poster) => switch (poster.kind) {
    PosterKind.festive => (const Offset(-2, 112), 76),
    PosterKind.newYear => (const Offset(17, 74), 98),
    PosterKind.holiday => (const Offset(8, 90), 82),
    PosterKind.flag => (const Offset(6, 74), 78),
    PosterKind.tools => (const Offset(8, 101), 76),
    PosterKind.picnic => (const Offset(2, 114), 72),
    PosterKind.braai => (const Offset(2, 104), 84),
    PosterKind.exam => (const Offset(9, 92), 112),
    PosterKind.term => (const Offset(0, 98), 84),
    PosterKind.talk => (const Offset(4, 86), 84),
    // The laptop, the notebook, and the table with its chairs.
    PosterKind.course => switch (poster.variant) {
      0 => (const Offset(-24, 92), 64),
      1 => (const Offset(4, 98), 88),
      _ => (const Offset(8, 100), 96),
    },
    _ => (const Offset(0, 96), 100),
  };

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final (at, high) = _look(poster);
    final scale = size.height / high;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(
        size.width / 2 - (_middle + at.dx) * scale,
        size.height / 2 - at.dy * scale,
      )
      ..scale(scale);
    PosterPainter(
      poster,
      dark: dark,
    ).paint(canvas, const Size(_wide, posterHeight));
    canvas.restore();
    if (veil case final veil?) {
      canvas.drawRect(Offset.zero & size, Paint()..color = veil);
    }
  }

  @override
  bool shouldRepaint(PosterGlimpsePainter old) =>
      old.poster != poster || old.dark != dark || old.veil != veil;
}
