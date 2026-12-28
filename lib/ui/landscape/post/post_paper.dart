import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../art_cache.dart';
import '../scene_light.dart';
import '../subjects/subject_paper.dart';
import '../subjects/subject_piece.dart';

/// What a piece of news comes in.
enum PostKind {
  /// An envelope from behind: a letter that somebody wrote.
  letter,

  /// A folder: marked work, or something to read for a course.
  folder,
}

/// The sheet that somebody has pulled out of its envelope or folder, large
/// enough to read. The envelope has the colour of the course, and on its back
/// stands who sent it, as on a real one.
class PostPaper extends StatelessWidget {
  const PostPaper({
    super.key,
    required this.kind,
    required this.paint,
    required this.sheet,
    required this.sender,
    this.out = kAlwaysCompleteAnimation,
  });

  final PostKind kind;
  final RidgePaint paint;
  final Widget sheet;

  /// On the envelope, in `paint.onSolid`.
  final Widget sender;

  /// How far the sheet has been pulled out.
  final Animation<double> out;

  /// How deep it is in there at first. The envelope is never less high.
  static const _deep = 60.0;

  /// How much narrower the sheet is than what it comes in, on each side.
  static const inset = 10.0;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final dark = context.isNight;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          painter: _Behind(kind, paint.solid),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: inset),
            child: AnimatedBuilder(
              animation: out,
              builder: (context, sheet) => Transform.translate(
                offset: Offset(0, _deep * (1 - out.value)),
                child: sheet,
              ),
              child: CustomPaint(
                painter: _Sheet(
                  c.surface,
                  c.line.withValues(alpha: .6),
                  shadow: dark ? null : c.shadow,
                ),
                child: sheet,
              ),
            ),
          ),
        ),
        CustomPaint(
          painter: _Front(
            kind,
            paint.solid,
            paper: c.surface,
            dark: dark,
            shadow: dark ? null : c.shadow,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              kind == PostKind.letter ? _Front.dip + 6 : 13,
              20,
              15,
            ),
            child: sender,
          ),
        ),
      ],
    );
  }
}

/// The open flap, or the back of the folder. Only its edges can be seen.
class _Behind extends CustomPainter {
  const _Behind(this.kind, this.pigment);

  final PostKind kind;
  final Color pigment;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: w, height: h) = size;
    final inside = mixed(pigment, Colors.black, .26);
    canvas.drawPath(switch (kind) {
      PostKind.letter =>
        Path()
          ..moveTo(0, h + 1)
          ..lineTo(w / 2, math.max(0, h - w * .5))
          ..lineTo(w, h + 1),
      PostKind.folder =>
        Path()..addRRect(
          RRect.fromLTRBAndCorners(
            0,
            h - 26,
            w,
            h + 1,
            topLeft: const Radius.circular(6),
            topRight: const Radius.circular(6),
          ),
        ),
    }, Paint()..color = inside);
  }

  @override
  bool shouldRepaint(_Behind old) => old.kind != kind || old.pigment != pigment;
}

class _Sheet extends CustomPainter {
  const _Sheet(this.paper, this.edge, {required this.shadow});

  final Color paper;
  final Color edge;
  final Color? shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Offset.zero & size,
          topLeft: const Radius.circular(8),
          topRight: const Radius.circular(8),
        ),
      );
    if (shadow case final shadow?) {
      canvas.drawPath(
        sheet.shift(const Offset(0, 2)),
        Paint()
          ..color = shadow.withValues(alpha: .10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
    canvas
      ..drawPath(sheet, Paint()..color = paper)
      ..drawPath(
        sheet,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = edge,
      );
  }

  @override
  bool shouldRepaint(_Sheet old) =>
      old.paper != paper || old.edge != edge || old.shadow != shadow;
}

class _Front extends CustomPainter {
  const _Front(
    this.kind,
    this.pigment, {
    required this.paper,
    required this.dark,
    required this.shadow,
  });

  final PostKind kind;
  final Color pigment;
  final Color paper;
  final bool dark;
  final Color? shadow;

  /// How far the edge of an envelope goes down in the middle.
  static const dip = 22.0;

  static Path _edge(PostKind kind, Size size) {
    final Size(width: w, height: h) = size;
    return switch (kind) {
      PostKind.letter =>
        Path()
          ..moveTo(0, 0)
          ..lineTo(w / 2 - 26, dip - 2.6)
          ..quadraticBezierTo(w / 2, dip + 2.6, w / 2 + 26, dip - 2.6)
          ..lineTo(w, 0)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
      PostKind.folder => Path()..addRect(Offset.zero & size),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: w, height: h) = size;
    final front = Path.combine(
      PathOperation.intersect,
      _edge(kind, size),
      ridgeShape(RidgeRadius.card).getOuterPath(Rect.fromLTRB(0, -60, w, h)),
    );
    if (shadow case final shadow?) {
      canvas.drawPath(
        front.shift(const Offset(0, 6)),
        Paint()
          ..color = shadow.withValues(alpha: .12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
    // The sheet goes on down into it.
    if (kind == PostKind.letter) {
      canvas.drawRect(
        Rect.fromLTRB(PostPaper.inset, -1, w - PostPaper.inset, dip + 6),
        Paint()..color = paper,
      );
    }
    // What the front throws on the sheet.
    for (final (far, strength) in const [(1.6, .10), (3.4, .06)]) {
      canvas.drawPath(
        front.shift(Offset(0, -far)),
        Paint()..color = Colors.black.withValues(alpha: strength),
      );
    }
    canvas
      ..drawPath(front, Paint()..color = pigment)
      ..save()
      ..clipPath(front)
      // Light from the upper left, with a clear edge as on the covers.
      ..drawPath(
        corners([w * .46, 0, w * .74, 0, w * .56, h, w * .28, h]),
        Paint()..color = Colors.white.withValues(alpha: dark ? .035 : .05),
      )
      ..drawPath(
        corners([w * .80, 0, w * .86, 0, w * .68, h, w * .62, h]),
        Paint()..color = Colors.white.withValues(alpha: dark ? .035 : .05),
      )
      ..restore()
      ..drawPath(
        _rim(size),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: dark ? .16 : .24),
      );
  }

  Path _rim(Size size) => switch (kind) {
    PostKind.letter =>
      Path()
        ..moveTo(1, 1)
        ..lineTo(size.width / 2 - 26, dip - 2)
        ..quadraticBezierTo(
          size.width / 2,
          dip + 3.2,
          size.width / 2 + 26,
          dip - 2,
        )
        ..lineTo(size.width - 1, 1),
    PostKind.folder =>
      Path()
        ..moveTo(0, .6)
        ..lineTo(size.width, .6),
  };

  @override
  bool shouldRepaint(_Front old) =>
      old.kind != kind ||
      old.pigment != pigment ||
      old.paper != paper ||
      old.dark != dark;
}

/// The picture of a course as a sticker on its envelope or folder.
class CourseSticker extends StatelessWidget {
  const CourseSticker(this.courseCode, {super.key, required this.edge});

  final String courseCode;

  /// The paper around the picture.
  final Color edge;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: edge,
      shape: ridgeShape(RidgeRadius.tile + 2),
    ),
    child: Padding(
      padding: const EdgeInsets.all(2.5),
      child: SubjectPiece(courseCode, size: 46),
    ),
  );
}

/// The same in small, beside a line of news: an envelope that is still sealed,
/// one that has been opened, a folder, or marked work with its percent sign.
class PostPiece extends StatelessWidget {
  const PostPiece({
    super.key,
    required this.kind,
    required this.pigment,
    this.sealed = false,
    this.marked = false,
  });

  final PostKind kind;
  final Color pigment;

  /// Nobody has looked at it yet.
  final bool sealed;

  /// The sheet in the folder has a mark on it.
  final bool marked;

  static const size = Size(50, 42);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: size,
      painter: _Piece(
        kind,
        pigment,
        sealed: sealed,
        marked: marked,
        dark: context.isNight,
      ),
    ),
  );
}

class _Piece extends CustomPainter {
  const _Piece(
    this.kind,
    this.pigment, {
    required this.sealed,
    required this.marked,
    required this.dark,
  });

  final PostKind kind;
  final Color pigment;
  final bool sealed;
  final bool marked;
  final bool dark;

  /// As many as a long list has of them, so that none is drawn twice.
  static final _drawn = PictureCache<(PostKind, Color, bool, bool, bool)>(48);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPicture(
    _drawn.of((kind, pigment, sealed, marked, dark), _draw),
  );

  void _draw(Canvas canvas) {
    final p = SubjectPaper(canvas, pigment, dark: dark);
    void tinted(Path path, Color color) =>
        canvas.drawPath(path, Paint()..color = color);
    final light = mixed(pigment, Colors.white, dark ? .16 : .2);
    final deep = mixed(pigment, Colors.black, .28);
    switch ((kind, sealed)) {
      case (PostKind.letter, true):
        final body = box(2, 7, 48, 39, 4);
        p.cut(body, pigment, lift: .7);
        tinted(body, pigment);
        final flap = Path()
          ..moveTo(2.4, 9.4)
          ..quadraticBezierTo(3, 7, 6, 7)
          ..lineTo(44, 7)
          ..quadraticBezierTo(47, 7, 47.6, 9.4)
          ..lineTo(28, 25.4)
          ..quadraticBezierTo(25, 27.6, 22, 25.4)
          ..close();
        tinted(flap.shift(const Offset(0, 1.6)), deep.withValues(alpha: .5));
        tinted(flap, light);
        p.cut(oval(25, 24.6, 4.8), SubjectPaper.cream, lift: .4);
      case (PostKind.letter, false):
        p.cut(corners([2, 20, 25, 3, 48, 20, 48, 36, 2, 36]), deep, lift: .7);
        tinted(corners([2, 20, 25, 3, 48, 20, 48, 36, 2, 36]), deep);
        p
          ..cut(box(8, 6, 42, 36, 2), SubjectPaper.cream, lift: .4)
          ..line(corners([13, 12, 28, 12], close: false), pigment, 2.4)
          ..line(
            corners([13, 17.4, 36, 17.4], close: false),
            SubjectPaper.straw,
            1.7,
          );
        final front = Path.combine(
          PathOperation.intersect,
          corners([2, 19, 25, 30.6, 48, 19, 48, 40, 2, 40]),
          box(2, 0, 48, 40, 4),
        );
        tinted(front.shift(const Offset(0, -1)), deep.withValues(alpha: .4));
        tinted(front, pigment);
      case (PostKind.folder, _) when marked:
        p
          ..cut(box(3, 12, 47, 38, 3), deep, lift: .7)
          ..cut(box(8, 1, 42, 38, 2.4), SubjectPaper.cream, lift: .4)
          ..line(corners([20, 20, 30, 7], close: false), pigment, 2.4)
          ..line(oval(20, 9.4, 2.9), pigment, 2.2)
          ..line(oval(30, 17.6, 2.9), pigment, 2.2);
        final front = box(2, 25, 48, 40, 4);
        tinted(front.shift(const Offset(0, -1)), deep.withValues(alpha: .4));
        tinted(front, pigment);
        tinted(box(2, 25, 48, 26.4, 1), light);
      case (PostKind.folder, _):
        final back = Path()
          ..addPath(box(3, 8, 47, 38, 3), Offset.zero)
          ..addPath(box(3, 4, 21, 16, 3), Offset.zero);
        p.cut(back, deep, lift: .7);
        tinted(back, deep);
        p
          ..cut(box(9, 7.6, 41, 34, 2), SubjectPaper.cream, lift: .4)
          ..line(
            corners([14, 13, 30, 13], close: false),
            SubjectPaper.straw,
            1.8,
          );
        final front = box(2, 18, 48, 40, 4);
        tinted(front.shift(const Offset(0, -1)), deep.withValues(alpha: .4));
        tinted(front, pigment);
        tinted(box(2, 18, 48, 19.4, 1), light);
    }
  }

  @override
  bool shouldRepaint(_Piece old) =>
      old.kind != kind ||
      old.pigment != pigment ||
      old.sealed != sealed ||
      old.marked != marked ||
      old.dark != dark;
}
