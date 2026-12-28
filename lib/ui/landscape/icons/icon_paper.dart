import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/oklch.dart';
import '../../../theme/ridge_colors.dart';
import '../scene_light.dart';
import '../subjects/subject_paper.dart';

export '../subjects/subject_paper.dart' show SubjectPaper, box, corners, oval;

/// The colours of a glyph tile and of what lies on it, all from the one colour
/// that the page gives.
@immutable
class IconLook {
  const IconLook._({
    required this.tile,
    required this.main,
    required this.deep,
    required this.ink,
    required this.rule,
    required this.stand,
    required this.onMain,
    required this.bright,
    required this.dark,
  });

  /// [color] is a tone of [colors]. With [solid] the tile has that colour
  /// itself.
  factory IconLook.of(RidgeColors colors, Color color, {Color? solid}) {
    final key = (colors.surface, color, solid);
    if (_known[key] case final look?) return look;
    // The colours between day and night come by once, and are let go of here.
    if (_known.length >= 128) _known.clear();
    return _known[key] = IconLook._from(colors, color, solid: solid);
  }

  /// One for each colour in use, by day and at night.
  static final _known = <(Color, Color, Color?), IconLook>{};

  factory IconLook._from(RidgeColors colors, Color color, {Color? solid}) {
    final dark = colors.canvas.computeLuminance() < .2;
    final (l: _, :c, :h) = oklchOf(solid ?? color);
    // A grey stays a grey. The pigments all come out equally strong.
    final strong = c < .05 ? c : c.clamp(.08, .14);
    Color at(double l, double part) => oklch((l: l, c: strong * part, h: h));

    final deep = at(.36, .75);
    final bright = dark || solid != null;
    return IconLook._(
      tile: solid ?? _tile(colors, color, dark: dark),
      main: solid != null
          ? at(.85, .5)
          : dark
          ? at(.74, 1)
          : at(.545, 1),
      deep: deep,
      ink: at(bright ? .52 : .54, 1),
      rule: at(.78, .5),
      stand: bright ? at(.88, .34) : deep,
      onMain: bright ? at(.40, 1) : SubjectPaper.cream,
      bright: bright,
      dark: dark,
    );
  }

  /// A wash that is strong enough for white paper to stand out on it.
  static Color _tile(RidgeColors colors, Color color, {required bool dark}) {
    if (!dark) {
      return Color.alphaBlend(color.withValues(alpha: .28), colors.surface);
    }
    final (l: _, :c, :h) = oklchOf(color);
    final paper = oklchOf(colors.surface);
    // What says something neutral stands on a lighter sheet of the page.
    if (color == colors.link || c < .036) {
      return oklch((l: paper.l + .12, c: .066, h: paper.h));
    }
    final l = paper.l + .13;
    // Green, teal and brown weigh more in the dark than blue and violet do,
    // and dark yellow is olive, so it turns to amber.
    return oklch(switch (h) {
      > 60 && < 112 => (l: l, c: .066, h: 62 + (h - 60) * .5),
      > 130 && < 225 => (l: l, c: .062, h: h),
      _ => (l: l, c: .086, h: h),
    });
  }

  final Color tile;

  /// The pigment as a thing on the tile, and what is dark on it.
  final Color main, deep;

  /// The pigment on paper, and lines of writing there.
  final Color ink, rule;

  /// Thin parts that stand on the tile alone.
  final Color stand;

  /// Marks on [main].
  final Color onMain;

  /// Whether [main] is lighter than the tile: at night, and in full colour.
  final bool bright;
  final bool dark;

  bool has(Color color) =>
      color == main ||
      color == deep ||
      color == ink ||
      color == rule ||
      color == stand ||
      color == onMain && bright;

  @override
  bool operator ==(Object other) =>
      other is IconLook &&
      other.tile == tile &&
      other.main == main &&
      other.dark == dark;

  @override
  int get hashCode => Object.hash(tile, main, dark);
}

/// What the icons are cut from: the paper of the subjects, and a pigment that
/// stands out on the tile.
class IconPaper extends SubjectPaper {
  IconPaper(Canvas canvas, this.look)
    : super(canvas, look.tile, dark: look.dark);

  final IconLook look;

  Color get tile => look.tile;
  Color get main => look.main;
  Color get ink => look.ink;
  Color get stand => look.stand;
  Color get onMain => look.onMain;

  @override
  Color get deep => look.deep;

  /// [main] in its own shade.
  Color get dim => mixed(main, deep, look.bright ? .5 : .85);

  /// Writing that says nothing.
  Color get rule => look.rule;

  /// The pigments are already those of this look.
  @override
  Color own(Color color) => look.has(color) ? color : super.own(color);

  static const cream = SubjectPaper.cream;
  static const linen = SubjectPaper.linen;
  static const straw = SubjectPaper.straw;
  static const navy = SubjectPaper.navy;
  static const slate = SubjectPaper.slate;
  static const sky = SubjectPaper.sky;
  static const leaf = SubjectPaper.leaf;
  static const gold = SubjectPaper.gold;
  static const amber = SubjectPaper.amber;
  static const coral = SubjectPaper.coral;

  double _turn = 0;

  /// A thing may lie as it likes: the light still comes from the upper left.
  @override
  void turned(double x, double y, double degrees, void Function() paint) {
    final before = _turn;
    _turn += degrees * math.pi / 180;
    super.turned(x, y, degrees, paint);
    _turn = before;
  }

  /// Where the shadow falls, to the lower right of the tile.
  Offset _fall(double x, double y) => Offset(
    x * math.cos(_turn) + y * math.sin(_turn),
    y * math.cos(_turn) - x * math.sin(_turn),
  );

  @override
  void cut(Path path, Color color, {double lift = 1}) {
    if (lift > 0) {
      for (final (x, y, strength) in const [(.9, 1.3, .13), (1.7, 2.5, .09)]) {
        canvas.drawPath(
          path.shift(_fall(x, y) * lift),
          Paint()..color = Colors.black.withValues(alpha: strength),
        );
      }
    }
    lay(path, color);
  }

  @override
  void strip(Path path, Color color, double wide, {double lift = 1}) {
    for (final (x, y, strength) in const [(.9, 1.3, .13), (1.7, 2.5, .09)]) {
      canvas.drawPath(
        path.shift(_fall(x, y) * lift),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = wide
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.black.withValues(alpha: strength),
      );
    }
    line(path, color, wide);
  }

  /// A sheet with its corner folded over.
  void sheet(
    double l,
    double t,
    double r,
    double b, {
    Color color = cream,
    double fold = 9,
    Color? corner,
    double lift = 1,
  }) {
    const round = Radius.circular(2.6);
    final path = Path()
      ..moveTo(l + 2.6, t)
      ..lineTo(r - fold, t)
      ..lineTo(r, t + fold)
      ..lineTo(r, b - 2.6)
      ..arcToPoint(Offset(r - 2.6, b), radius: round)
      ..lineTo(l + 2.6, b)
      ..arcToPoint(Offset(l, b - 2.6), radius: round)
      ..lineTo(l, t + 2.6)
      ..arcToPoint(Offset(l + 2.6, t), radius: round)
      ..close();
    cut(path, color, lift: lift);
    if (fold == 0) return;
    lay(
      corners([r - fold, t, r, t + fold, r - fold, t + fold]),
      corner ?? mixed(color, Colors.black, .16),
    );
  }

  /// Lines of writing from [l], one under the other.
  void words(
    double l,
    double t,
    List<double> lengths, {
    double gap = 6.6,
    double wide = 3,
    Color? color,
  }) {
    final path = Path();
    for (final (i, long) in lengths.indexed) {
      path
        ..moveTo(l, t + i * gap)
        ..relativeLineTo(long, 0);
    }
    line(path, color ?? rule, wide);
  }

  void tick(double x, double y, double size, Color color, double wide) => line(
    corners([
      x - size,
      y,
      x - size * .25,
      y + size * .72,
      x + size,
      y - size * .72,
    ], close: false),
    color,
    wide,
  );

  /// Its side away from the light: what of [path] is right of [x].
  void rightSide(Path path, double x, [double strength = .13]) =>
      shade(path, box(x, 0, 60, 60), strength);

  void lowerSide(Path path, double y, [double strength = .13]) =>
      shade(path, box(-30, y, 60, 60), strength);

  /// A pencil with its point down, [turn] degrees from upright.
  void pencil(double x, double y, double turn, Color color) =>
      turned(x, y, turn, () {
        final whole = corners([-3.8, -16, 3.8, -16, 3.8, 9, 0, 17, -3.8, 9]);
        cut(whole, color);
        shade(whole, box(.6, -20, 8, 9), .14);
        lay(box(-3.8, -19.4, 3.8, -13.4, 1.8), coral);
        lay(corners([-3.8, 9, 3.8, 9, 0, 17]), linen);
        lay(corners([-1.6, 13.6, 1.6, 13.6, 0, 17]), navy);
      });

  static const skins = [
    Color(0xFF7A4A33),
    Color(0xFFC58A5E),
    Color(0xFF9A6242),
  ];

  /// Head and shoulders, without a face.
  void person(double x, double y, double s, Color skin, Color shirt) {
    final round = Radius.circular(3 * s);
    final body = Path()
      ..moveTo(x - 14 * s, y + 24 * s)
      ..cubicTo(
        x - 14 * s,
        y + 6 * s,
        x + 14 * s,
        y + 6 * s,
        x + 14 * s,
        y + 24 * s,
      )
      ..lineTo(x + 14 * s, y + 27 * s)
      ..arcToPoint(Offset(x + 11 * s, y + 30 * s), radius: round)
      ..lineTo(x - 11 * s, y + 30 * s)
      ..arcToPoint(Offset(x - 14 * s, y + 27 * s), radius: round)
      ..close();
    cut(body, shirt);
    shade(body, without(body, oval(x - 5 * s, y + 24 * s, 15 * s, 17 * s)));
    lay(
      box(x - 3.2 * s, y + 4 * s, x + 3.2 * s, y + 11.6 * s, 3.2 * s),
      mixed(skin, Colors.black, .13),
    );
    lay(oval(x, y, 7.8 * s), skin);
  }

  /// A round thing seen from the front, with its lower right in the shade.
  void ball(double x, double y, double r, Color color, {double lift = 1}) {
    final whole = oval(x, y, r);
    cut(whole, color, lift: lift);
    shade(whole, without(whole, oval(x - r * .2, y - r * .24, r)), .12);
  }
}

Path without(Path path, Path other) =>
    Path.combine(PathOperation.difference, path, other);
Path both(Path path, Path other) =>
    Path.combine(PathOperation.intersect, path, other);
Path joined(Path path, Path other) =>
    Path.combine(PathOperation.union, path, other);

/// A line through these points.
Path way(List<double> at) => corners(at, close: false);

/// Part of a circle, in degrees from the right, clockwise.
Path bow(double x, double y, double r, double from, double sweep) =>
    Path()..addArc(
      Rect.fromCircle(center: Offset(x, y), radius: r),
      from * math.pi / 180,
      sweep * math.pi / 180,
    );

Path bubble(double l, double t, double r, double b, {required bool left}) {
  final body = Path()
    ..addRRect(RRect.fromLTRBR(l, t, r, b, const Radius.circular(8)));
  final tail = left
      ? corners([l + 7, b - 3, l + 19, b - 3, l + 6, b + 7])
      : corners([r - 7, b - 3, r - 19, b - 3, r - 6, b + 7]);
  return joined(body, tail);
}

Path star(double x, double y, double r, [double inner = .48, int points = 5]) =>
    Path()..addPolygon([
      for (var i = 0; i < points * 2; i++)
        Offset(x, y) +
            Offset.fromDirection(
              (i / points - .5) * math.pi,
              i.isEven ? r : r * inner,
            ),
    ], true);

/// A heart around its middle, [r] to each side.
Path heart(double x, double y, double r) => Path()
  ..moveTo(x, y + r * .92)
  ..cubicTo(x - r * .5, y + r * .5, x - r, y + r * .1, x - r, y - r * .34)
  ..cubicTo(x - r, y - r * .98, x - r * .2, y - r * 1.06, x, y - r * .42)
  ..cubicTo(x + r * .2, y - r * 1.06, x + r, y - r * .98, x + r, y - r * .34)
  ..cubicTo(x + r, y + r * .1, x + r * .5, y + r * .5, x, y + r * .92)
  ..close();
