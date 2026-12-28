import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../mountain_relief.dart';
import '../scene_light.dart';
import 'subject_paper.dart';

export '../scene_light.dart' show lampNear, lampWarm, mixed, paintGlow;
export 'subject_paper.dart' show SubjectPaper, box, corners, oval;

/// What a scene of a course is cut from: the sheets of the small pictures, but
/// in a place, with light from a window, land outside and something to stand
/// on.
///
/// The picture is [edge] units high, from 0 to where the table ends. Above 0
/// the same wall or sky goes on for [above] more, for words, and below [edge]
/// the front of the table is [front] high.
class ScenePaper extends SubjectPaper {
  ScenePaper(
    super.canvas,
    super.ground, {
    required super.dark,
    required this.wide,
    required this.above,
    required this.front,
    required this.crop,
  });

  static const edge = 100.0;

  /// Where the large thing stands, and where the top of the table begins.
  static const stand = 95.0, table = 81.0;

  final double wide, above, front;

  /// 0 to 1, always the same for a course: which part of the ridge it sees,
  /// and how its small things lie.
  final double crop;

  /// The room the other way round: the window at the right, and what stands in
  /// front at the left. Two rooms of a kind then differ at a glance.
  bool flip = false;

  /// Something as wide as [broad], [at] from the side of the window.
  double from(double at, double broad) => flip ? wide - at - broad : at;

  /// Which way the light goes.
  double get sense => flip ? -1 : 1;

  /// The middle of the large thing.
  double get lead {
    final at = math.min(wide * .64, wide - 60);
    return flip ? wide - at : at;
  }

  /// Room for one large thing and little else, as on a cover.
  bool get narrow => wide < 215;

  /// Always the same numbers for a course.
  math.Random random(int more) => math.Random((crop * 97).round() * 31 + more);

  // The small pictures bring a wall and a table of their own.
  @override
  void wall({double? table}) {}

  /// Paper that stands in a room throws less shadow than paper on a wall.
  @override
  void cut(Path path, Color color, {double lift = 1}) =>
      super.cut(path, color, lift: lift * .5);

  @override
  void strip(Path path, Color color, double wide, {double lift = 1}) =>
      super.strip(path, color, wide, lift: lift * .5);

  static const night = Color(0xFF15142B);

  /// In the night look the light is the one after sunset.
  @override
  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF3E2140), .18) : color;

  /// The wall where no light falls on it, dark enough for words.
  late final Color dim = dark
      ? mixed(ground, const Color(0xFF12102C), .18)
      : mixed(ground, Colors.black, .12);

  /// And where it falls on it: the sun by day, the moon at night.
  late final Color lit = dark
      ? mixed(dim, const Color(0xFF9FB6EE), .045)
      : mixed(ground, Colors.black, .02);

  // Outside, as it looks from every window of Ridge.
  List<Color> get _sky => dark
      ? const [Color(0xFF22395F), Color(0xFF6A5E8A), Color(0xFFDE9F80)]
      : const [Color(0xFF9CC6E4), Color(0xFFCFE2EA), Color(0xFFF7E3BD)];
  Color get _rock => dark ? const Color(0xFF454C74) : const Color(0xFF8FA5B8);

  /// Land and leaves outside.
  Color land(Color color) =>
      dark ? mixed(color, const Color(0xFF1B2440), .56) : color;

  static const trim = Color(0xFFF6E9D2);
  static const wood = Color(0xFFC98C5A), woodLight = Color(0xFFEABF8E);
  static const woodDark = Color(0xFF8A5638);

  void fill(double l, double t, double r, double b, Color color) =>
      canvas.drawRect(Rect.fromLTRB(l, t, r, b), Paint()..color = color);
  void area(Path path, Color color) =>
      canvas.drawPath(path, Paint()..color = color);
  void rule(Path path, Color color, double wide) => canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color,
  );
  void slope(Rect rect, List<Color> colors, [List<double>? stops]) =>
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            colors,
            stops,
          ),
      );
  static Color shadeOf(double strength) =>
      Colors.black.withValues(alpha: strength);

  void within(Path path, void Function() paint) {
    canvas
      ..save()
      ..clipPath(path);
    paint();
    canvas.restore();
  }

  /// Paints [paint] with 0, 0 at [x], [y], [size] times as large.
  void at(double x, double y, double size, void Function() paint) {
    canvas
      ..save()
      ..translate(x, y)
      ..scale(size);
    paint();
    canvas.restore();
  }

  /// The wall of the room from the very top, with broad light on it that comes
  /// in at the window side and runs down into the picture. At night that is the
  /// moon, and [lamp] says how warm the room itself is.
  void room({double lamp = .2, double lampAt = 44, Color? glow}) {
    fill(-2, -above - 2, wide + 2, table + 2, dim);
    final reach = above + table;
    for (final (start, broad) in const [(-.42, .34), (.10, .16)]) {
      if (dark && start > 0) continue;
      final x = start * reach;
      area(
        corners([
          for (final (at, y) in [
            (x, -above - 2),
            (x + broad * reach, -above - 2),
            (x + (broad + .86) * reach, table + 2),
            (x + .86 * reach, table + 2),
          ]) ...[flip ? wide - at : at, y],
        ]),
        lit,
      );
    }
    if (dark && lamp > 0) warm(lead, lampAt, 84, glow: glow, strength: lamp);
  }

  /// Light in the air around a lamp or a screen. It stays below the words.
  void warm(
    double x,
    double y,
    double far, {
    Color? glow,
    double strength = .3,
  }) {
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-2, 0, wide + 2, edge + front + 2));
    paintGlow(
      canvas,
      Offset(x, math.max(y, far * .5)),
      far,
      far * .5,
      glow ?? lampWarm,
      strength,
    );
    canvas.restore();
  }

  /// A window with the ridge in it. [across] and [down] count its panes.
  void window(
    double l,
    double t,
    double r,
    double b, {
    int across = 2,
    int down = 2,
    bool arch = false,
    double foot = 14,
    bool sun = true,
    bool city = false,
  }) {
    final half = (r - l) / 2;
    final glass = arch
        ? (Path()
            ..moveTo(l, b)
            ..lineTo(l, t + half)
            ..arcToPoint(Offset(r, t + half), radius: Radius.circular(half))
            ..lineTo(r, b)
            ..close())
        : box(l, t, r, b, .6);
    // The frame stands out from the wall.
    rule(glass.shift(const Offset(1.4, 2.2)), shadeOf(.16), 6);
    rule(glass, own(trim), 6);
    within(glass, () {
      slope(Rect.fromLTRB(l, t, r, b - foot + 2), _sky, const [0, .6, 1]);
      if (sun) {
        final at = sunFrom = sunIn(l, t, r, b);
        canvas
          ..drawCircle(
            at,
            8.4,
            Paint()..color = lampNear.withValues(alpha: dark ? .14 : .4),
          )
          ..drawCircle(
            at,
            4.8,
            Paint()
              ..color = dark
                  ? const Color(0xFFFFE9BF)
                  : const Color(0xFFFFFBEB),
          );
      }
      final long = math.max((r - l) * 1.7, 104.0), tall = long / 5.4;
      ridge(
        l - (long - (r - l)) * (.1 + .8 * crop),
        b - foot,
        long,
        tall,
        _rock,
      );
      slopes(l, r, b - foot, b, lights: dark && !city ? 1 : 0);
      if (city) _city(l, r, b, (b - t) * .5);
    });
    final bars = Path();
    for (var i = 1; i < across; i++) {
      final x = l + (r - l) * i / across;
      bars.addRect(Rect.fromLTRB(x - 1, t, x + 1, b));
    }
    for (var i = 1; i < down; i++) {
      final y = t + (b - t) * i / down;
      bars.addRect(Rect.fromLTRB(l, y - .8, r, y + .8));
    }
    within(glass, () => area(bars, own(trim)));
    // The sill, and what it throws on the wall.
    fill(l - 6, b + 5, r + 7, b + 7.6, shadeOf(.14));
    area(
      box(l - 6.5, b + 1, r + 6.5, b + 5.4, .8),
      own(const Color(0xFFFFF6E3)),
    );
  }

  /// Where the light of the last window comes from.
  late Offset sunFrom = Offset(flip ? wide - 26 : 26, 22);

  /// Where the sun stands in a window.
  Offset sunIn(double l, double t, double r, double b) =>
      Offset(l + (r - l) * (flip ? .73 : .27), t + (b - t) * .27);

  /// Houses of a city, none of them a real one.
  void _city(double l, double r, double b, double high) {
    final some = random(4);
    for (final (part, color) in const [
      (1.0, Color(0xFF8DA3B8)),
      (.68, Color(0xFF66809A)),
    ]) {
      final houses = Path(), panes = Path();
      for (var x = l - some.nextInt(5); x < r;) {
        final broad = 6.0 + some.nextInt(4) * 1.6;
        final top = b - high * part * (.5 + some.nextDouble() * .5);
        houses.addRect(Rect.fromLTRB(x, top, x + broad, b + 1));
        for (var y = top + 2.4; y < b - 2; y += 3.4) {
          for (var at = x + 1.4; at < x + broad - 1.6; at += 2.4) {
            if (some.nextDouble() > (dark ? .45 : .2)) {
              panes.addRect(Rect.fromLTWH(at, y, 1.1, 1.7));
            }
          }
        }
        x += broad + (some.nextInt(3) == 0 ? 2.4 : .5);
      }
      area(houses, dark ? mixed(color, const Color(0xFF1B2440), .7) : color);
      area(
        panes,
        dark
            ? const Color(0xFFFFD993).withValues(alpha: .8)
            : Colors.white.withValues(alpha: .36),
      );
    }
  }

  /// Green slopes between [l] and [r], and with [lights] the city on them.
  void slopes(double l, double r, double t, double b, {double lights = 0}) {
    final wide = r - l;
    for (final (rise, bow, color) in [
      (3.0, 3.4, const Color(0xFF7FA58C)),
      (-4.0, -2.6, const Color(0xFF55836F)),
    ]) {
      final y = t - rise;
      area(
        Path()
          ..moveTo(l, y)
          ..cubicTo(
            l + wide * .3,
            y - bow,
            l + wide * .6,
            y + bow,
            r,
            y - bow * .4,
          )
          ..lineTo(r, b + 1)
          ..lineTo(l, b + 1)
          ..close(),
        land(color),
      );
    }
    if (lights <= 0) return;
    final some = random(9);
    final points = Path();
    for (var i = 0; i < wide * .5; i++) {
      points.addOval(
        Rect.fromCircle(
          center: Offset(
            l + some.nextDouble() * wide,
            t + 1 + some.nextDouble() * (b - t),
          ),
          radius: .5 + some.nextDouble() * .4,
        ),
      );
    }
    area(points, const Color(0xFFFFD993).withValues(alpha: lights));
  }

  void ridge(double x, double foot, double long, double tall, Color color) {
    canvas
      ..save()
      ..translate(x, foot - tall)
      ..scale(long / MountainRelief.width, tall / MountainRelief.height)
      ..drawPicture(MountainRelief.on(color).bright)
      ..restore();
  }

  /// The light that a window at [l] to [r] throws over the table.
  void lightOnTable(double l, double r, {int panes = 2}) {
    final broad = (r - l) / panes;
    for (var i = 0; i < panes; i++) {
      final x = l + i * broad + 16 * sense;
      area(
        corners([
          x,
          table + 1.6,
          x + broad - 3,
          table + 1.6,
          x + broad + 17 * sense,
          edge - 2.4,
          x + 20 * sense,
          edge - 2.4,
        ]),
        dark
            ? const Color(0xFFB9CBFF).withValues(alpha: .07)
            : lampNear.withValues(alpha: .26),
      );
    }
  }

  /// The top of a table, its edge in the light, and the front in the shade.
  void desk({Color top = wood, Color light = woodLight, Color? body}) {
    fill(-2, table, wide + 2, edge + 1, own(top));
    fill(-2, table, wide + 2, table + 1.5, own(mixed(top, Colors.black, .16)));
    fill(-2, edge - 2.4, wide + 2, edge + .6, own(light));
    frontOf(body ?? mixed(woodDark, ground, .3));
  }

  /// What is under the edge: a front with drawers, dark enough for words.
  void frontOf(Color body) {
    if (front <= 0) return;
    final color = own(mixed(body, Colors.black, .26));
    fill(-2, edge + .6, wide + 2, edge + front + 2, color);
    slope(Rect.fromLTRB(-2, edge + .6, wide + 2, edge + 7), [
      shadeOf(.34),
      shadeOf(0),
    ]);
  }

  /// What something from [l] to [r] throws on the table, away from the window.
  void shadow(double l, double r, [double y = 0, double long = 22]) {
    final far = long * sense;
    area(
      corners([l + 1, y, r - 1, y, r + far, y - 7.4, l + far + 3, y - 7.4]),
      (dark ? const Color(0xFF0B0A1C) : const Color(0xFF3A2414)).withValues(
        alpha: .24,
      ),
    );
  }

  /// Sets the table: [thing] large in front, and [small] things around it, the
  /// first of them between it and the window. None comes twice, so that a very
  /// wide table has room on it.
  void setOut(
    SceneThing thing,
    List<SceneThing> small, {
    double foot = stand,
    double size = 1,
    double beyond = 0,
  }) {
    final some = random(1), left = small.toList();
    double at(double x) => flip ? wide - x : x;
    final x = at(lead);
    // Everything here is measured from the side of the window.
    var free = x - thing.wide / 2 - 4;
    while (left.isNotEmpty && free > 16) {
      final next = left.first;
      final middle = math.max(free - next.wide / 2, next.wide / 2 + 5);
      // On a cover the first one may stand a little before the large one.
      if (middle + next.wide / 2 > free + next.wide * .32) break;
      left.removeAt(0);
      _put(next, at(middle), 90.0 + some.nextInt(3) * 3);
      free = middle - next.wide / 2 - 9 - some.nextInt(9);
    }
    free = x + thing.wide / 2 + 9 + beyond;
    while (left.isNotEmpty && free + left.first.wide < wide + 4) {
      final next = left.removeAt(0);
      _put(next, at(free + next.wide / 2), 90.0 + some.nextInt(3) * 3);
      free += next.wide + 12 + some.nextInt(16);
    }
    this.at(lead, foot, size, () => thing.paint(this));
  }

  void _put(SceneThing thing, double middle, double foot) => at(
    middle - (thing.right - thing.left) / 2,
    foot,
    1,
    () => thing.paint(this),
  );
}

/// Something that stands at 0, 0 and reaches [left] and [right] from there.
class SceneThing {
  const SceneThing(this.left, this.right, this.paint);

  /// A small picture of a subject, larger, with its table where this one is.
  SceneThing.of(
    void Function(SubjectPaper p) small, {
    double size = 1.6,
    double foot = 52.6,
    double half = 25,
    double middle = 30,
    double shadow = 0,
  }) : this(half * size, half * size, (p) {
         if (shadow > 0) p.shadow(-shadow, shadow);
         p.at(-middle * size, -foot * size, size, () => small(p));
       });

  /// A sheet or a board of the small pictures on an easel that stands on the
  /// table. Its middle is that of the picture.
  SceneThing.onEasel(
    void Function(SubjectPaper p) small, {
    double size = 1.2,
    Color board = ScenePaper.woodLight,
  }) : this(38, 38, (p) {
         p
           ..shadow(-34, 34)
           ..cut(corners([-4, -88, 4, -88, 5, -70, -5, -70]), ScenePaper.wood)
           ..cut(corners([-24, -22, -18, -22, -27, 0, -33, 0]), ScenePaper.wood)
           ..cut(corners([24, -22, 18, -22, 27, 0, 33, 0]), ScenePaper.wood)
           ..cut(box(-36, -82, 36, -14, 1.6), board, lift: 1.4)
           ..at(-30 * size, -49 - 30 * size, size, () => small(p))
           ..cut(box(-38, -16.6, 38, -11.6, 1.2), ScenePaper.wood);
       });

  /// One that leans on a low stand, as a book that lies open.
  SceneThing.onStand(
    void Function(SubjectPaper p) small, {
    double size = 1.35,
    double foot = 53,
  }) : this(38, 38, (p) {
         p
           ..shadow(-34, 34, 0, 26)
           ..cut(corners([-25, -46, 25, -46, 32, -4, -32, -4]), ScenePaper.wood)
           ..at(-30 * size, -6 - foot * size, size, () => small(p))
           ..cut(box(-37, -7.4, 37, .6, 1.6), ScenePaper.woodLight)
           ..shade(box(-37, -7.4, 37, .6, 1.6), box(-37, -2, 37, 1), .14);
       });

  final double left, right;
  final void Function(ScenePaper p) paint;

  double get wide => left + right;
}
