import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/start/start_task.dart';
import '../campus_hall.dart';
import '../icons/icon_paper.dart';
import '../jammie_bus.dart';
import '../scene_light.dart';

/// The paper of the subjects and icons, outside in the light of the hour.
class StartPaper extends SubjectPaper {
  StartPaper(Canvas canvas, this.hour)
    : super(canvas, hour.on(stone), dark: hour.sky.isDark);

  final SceneLight hour;

  static const stone = Color(0xFFF6EAD3);
  static const cream = SubjectPaper.cream, linen = SubjectPaper.linen;
  static const navy = SubjectPaper.navy, slate = SubjectPaper.slate;
  static const gold = SubjectPaper.gold, amber = SubjectPaper.amber;
  static const leaf = SubjectPaper.leaf, sky = SubjectPaper.sky;
  static const blue = Color(0xFF2F74B8);
  static const coral = Color(0xFFDD5F45), brick = Color(0xFFA83F30);

  @override
  Color own(Color color) => hour.on(color);

  /// Something that has a light of its own once the lamps are lit.
  void glow(Path path, Color day, Color night) => canvas.drawPath(
    path,
    Paint()..color = mixed(own(day), night, hour.lamps),
  );

  /// The side of [path] away from the sun.
  void side(Path path, double x, [double strength = .13]) =>
      shade(path, box(x, -120, 160, 40), strength);

  /// What it throws on the ground, to the right of it.
  void shadow(double from, double to, [double y = 0]) => canvas.drawPath(
    corners([from + 2, y, to, y, to + 13, y + 5.2, from + 13, y + 5.2]),
    Paint()
      ..color = mixed(hour.sky.shade, Colors.black, .4).withValues(alpha: .24),
  );

  void lines(double l, double t, List<double> long, Color color, double wide) {
    for (final (i, length) in long.indexed) {
      line(way([l, t + i * 5.2, l + length, t + i * 5.2]), color, wide);
    }
  }
}

/// The bag that goes along through all of it. It stands on 0, 0 and is 30 high.
void paintBackpack(StartPaper p) {
  final body = Path()
    ..moveTo(-11, 0)
    ..cubicTo(-13.4, -10, -13, -27.4, 0, -27.4)
    ..cubicTo(13, -27.4, 13.4, -10, 11, 0)
    ..close();
  p
    ..shadow(-10, 11)
    // The handle, and the straps that show at the sides.
    ..line(bow(0, -27, 3.8, 180, 180), StartPaper.brick, 2)
    ..line(bow(-10.4, -9, 5.4, 100, 160), StartPaper.brick, 2.2)
    ..line(bow(10.4, -9, 5.4, -80, 160), StartPaper.brick, 2.2)
    ..cut(body, StartPaper.coral, lift: .5)
    ..side(body, 4.6)
    ..line(bow(0, -13.4, 9.6, 200, 140), StartPaper.brick, 1.1);
  final pocket = box(-8, -12.6, 8, -2, 3);
  p
    ..cut(pocket, const Color(0xFFF08A66), lift: .4)
    ..side(pocket, 3.6)
    ..line(way([-5.4, -9.6, 5.4, -9.6]), StartPaper.brick, 1)
    ..lay(box(2.6, -9.6, 4.4, -5.4, .8), StartPaper.gold);
}

/// The thing that stands for [task], on 0, 0. About 56 high, and as far to each
/// side as [startThingReach] says.
void paintStartThing(StartPaper p, StartTask task) => switch (task) {
  StartTask.account => _laptop(p),
  StartTask.preRegister => _passport(p),
  StartTask.fees => _bill(p),
  StartTask.arrive => _bus(p),
  StartTask.orientation => _signpost(p),
  StartTask.register => _form(p),
  StartTask.card => _card(p),
  StartTask.wifi => _phone(p),
  StartTask.parking => _car(p),
  StartTask.lectures => _hall(p),
};

/// Whether it stands on a road instead of the steps.
bool isOnRoad(StartTask task) =>
    task == StartTask.arrive || task == StartTask.parking;

void _laptop(StartPaper p) {
  final lid = box(-33, -50, 33, -5, 3.4);
  final glass = box(-29.6, -46.6, 29.6, -8.4, 1.4);
  p
    ..shadow(-38, 40)
    ..cut(lid, StartPaper.navy, lift: .6)
    ..glow(glass, const Color(0xFFEAF3FA), const Color(0xFFF7F3E4))
    ..canvas.save()
    ..canvas.clipPath(glass)
    ..lay(box(-30, -47, 30, -39.4), StartPaper.blue)
    ..canvas.restore()
    ..dot(-25, -43.1, 1.4, StartPaper.cream)
    ..dot(-20.6, -43.1, 1.4, StartPaper.cream)
    // Who it is, and the password as dots.
    ..lay(oval(0, -31.4, 5.2), const Color(0xFFB9D3EA))
    ..dot(0, -32.8, 1.9, StartPaper.blue)
    ..lay(both(oval(0, -31.4, 5.2), oval(0, -26, 4.6, 4)), StartPaper.blue)
    ..lay(box(-16, -22.4, 16, -14.6, 2.4), Colors.white)
    ..line(box(-16, -22.4, 16, -14.6, 2.4), const Color(0xFF9DBBD6), .9);
  for (var i = 0; i < 5; i++) {
    p.dot(-11 + i * 4.4, -18.5, 1.3, StartPaper.navy);
  }
  final base = corners([-37, -5, 37, -5, 41, 0, -41, 0]);
  p
    ..cut(base, const Color(0xFF8C9BB0), lift: .3)
    ..light(base, box(-41, -5, 41, -3.6), .35)
    ..lay(box(-7, -5, 7, -3.4, .8), StartPaper.slate);
  // The lock that keeps it.
  p.turned(29, -13, 8, () {
    final body = box(-8.4, -5, 8.4, 9, 2.4);
    p
      ..line(bow(0, -5.4, 5.2, 180, 180), const Color(0xFFB8C3D0), 2.8)
      ..cut(body, StartPaper.gold, lift: .6)
      ..side(body, 3)
      ..dot(0, .6, 1.9, StartPaper.navy)
      ..line(way([0, 1, 0, 4.4]), StartPaper.navy, 1.7);
  });
}

void _passport(StartPaper p) {
  p.shadow(-26, 30);
  // The page with the visa, and the stamp on it.
  p.turned(12, -26, 9, () {
    final page = box(-17, -25, 17, 25, 2);
    p
      ..cut(page, StartPaper.cream, lift: .8)
      ..lines(-11, -18, const [20, 14], const Color(0xFFC9BC9C), 1.8)
      ..line(oval(3, 5, 9.4), StartPaper.coral, 1.7)
      ..line(oval(3, 5, 6), StartPaper.coral, .9)
      ..line(way([-3, 5, 9, 5]), StartPaper.coral, 2.2);
  });
  p.turned(-10, -26, -7, () {
    final cover = box(-18, -25.6, 18, 25.6, 3);
    p
      ..cut(cover, const Color(0xFF2F6B56))
      ..side(cover, 8, .1)
      ..lay(box(-18, -25.6, -14.8, 25.6, 1.4), const Color(0xFF245443))
      ..line(oval(1.4, -5, 8.4), StartPaper.gold, 1.5)
      ..line(oval(1.4, -5, 3.4, 8.4), StartPaper.gold, 1.1)
      ..line(way([-7, -5, 9.8, -5]), StartPaper.gold, 1.1)
      ..line(way([-6, 10.6, 9, 10.6]), StartPaper.gold, 2)
      ..line(way([-2.6, 15.4, 5.4, 15.4]), StartPaper.gold, 1.6);
  });
}

void _bill(StartPaper p) {
  p.shadow(-22, 32);
  p.turned(-4, 0, -3, () {
    const from = -21.0, to = 21.0;
    final sheet = Path()
      ..moveTo(from, -54)
      ..lineTo(to, -54)
      ..lineTo(to, 0);
    for (var x = to; x > from; x -= 6) {
      sheet
        ..lineTo(x - 3, -3)
        ..lineTo(x - 6, 0);
    }
    sheet.close();
    p
      ..cut(sheet, StartPaper.cream, lift: .8)
      ..lay(box(-16, -49, 3, -45, 1), StartPaper.blue);
    for (final (i, long) in const [15.0, 11.0, 17.0, 9.0].indexed) {
      final y = -38.0 + i * 6.6;
      p
        ..line(way([-15, y, -15 + long, y]), const Color(0xFFC9BC9C), 2)
        ..line(way([9, y, 15, y]), StartPaper.slate, 2);
    }
    p
      ..line(way([-15, -12, 15, -12]), const Color(0xFFC9BC9C), .9)
      ..line(way([4, -7.4, 15, -7.4]), StartPaper.coral, 2.8);
  });
  // Coins beside it.
  void pile(double x, int many) {
    for (var i = 0; i < many; i++) {
      final y = -1.8 - i * 3.3;
      p
        ..lay(
          Path()..addRRect(
            RRect.fromLTRBR(
              x - 7.4,
              y - 1.7,
              x + 7.4,
              y + 1.8,
              const Radius.circular(1.7),
            ),
          ),
          i.isEven ? StartPaper.amber : StartPaper.gold,
        )
        ..lay(
          oval(x, y - 1.8, 7.4, 2),
          i == many - 1 ? const Color(0xFFFFD983) : StartPaper.gold,
        );
    }
  }

  pile(27, 5);
  pile(39, 2);
}

void _bus(StartPaper p) => p.canvas
  ..save()
  ..translate(46, 1)
  ..scale(1.14)
  ..drawPicture(JammieBusArt.of(p.hour).picture)
  ..restore();

void _signpost(StartPaper p) {
  p.canvas
    ..save()
    ..scale(.96);
  p.shadow(-2, 3);
  final pole = box(-2, -58, 2, 0, 1.4);
  p
    ..cut(pole, const Color(0xFF8A6A4E), lift: .4)
    ..side(pole, .4)
    ..dot(0, -59, 3, StartPaper.gold);
  void board(double y, double long, Color color, {required bool left}) {
    final s = left ? -1.0 : 1.0;
    final path = corners([
      -9 * s, y - 5.4, //
      long * s, y - 5.4,
      (long + 6.4) * s, y,
      long * s, y + 5.4,
      -9 * s, y + 5.4,
    ]);
    p
      ..cut(path, color, lift: .7)
      ..light(path, box(-60, y - 5.4, 60, y - 3.8), .22)
      ..line(
        way([(-3) * s, y, (long - 4) * s, y]),
        color == StartPaper.gold ? StartPaper.navy : StartPaper.cream,
        2,
      );
  }

  board(-46, 27, StartPaper.coral, left: false);
  board(-33, 24, StartPaper.gold, left: true);
  board(-20, 21, StartPaper.blue, left: false);
  p.canvas.restore();
}

/// Flags on a line over the whole picture, [w] wide.
void paintBunting(StartPaper p, double w, double y, {double sag = 15}) {
  const colors = [
    StartPaper.coral,
    StartPaper.gold,
    StartPaper.cream,
    StartPaper.blue,
  ];
  Offset at(double t) =>
      Offset(w * t, y + sag * 4 * t * (1 - t) - 4 * math.sin(t * math.pi));
  final rope = Path()..moveTo(0, at(0).dy);
  for (var i = 1; i <= 24; i++) {
    rope.lineTo(at(i / 24).dx, at(i / 24).dy);
  }
  p.line(rope, StartPaper.slate, .8);
  final many = (w / 15).round();
  for (var i = 0; i < many; i++) {
    final a = at((i + .16) / many), b = at((i + .84) / many);
    final flag = corners([
      a.dx, a.dy, b.dx, b.dy, //
      (a.dx + b.dx) / 2 + 1, (a.dy + b.dy) / 2 + 11,
    ]);
    p
      ..cut(flag, colors[i % colors.length], lift: .5)
      ..side(flag, (a.dx + b.dx) / 2 + 1, .1);
  }
}

void _form(StartPaper p) {
  p.shadow(-24, 27);
  p.turned(0, 0, -2, () {
    final board = box(-24, -57, 24, 0, 3.4);
    final sheet = box(-19.6, -51, 19.6, -4, 1.4);
    p
      ..cut(board, const Color(0xFF9A6A43), lift: .8)
      ..side(board, 18, .1)
      ..cut(sheet, StartPaper.cream, lift: .4)
      ..lay(box(-15, -46, 7, -42, 1), StartPaper.blue);
    for (final (i, long) in const [20.0, 15.0, 18.0].indexed) {
      final y = -34.0 + i * 10;
      final square = box(-15.4, y - 3.6, -8.2, y + 3.6, 1.4);
      if (i < 2) {
        p
          ..lay(square, StartPaper.leaf)
          ..line(
            way([-13.8, y, -12.2, y + 1.7, -9.7, y - 1.8]),
            Colors.white,
            1.5,
          );
      } else {
        p.line(square, const Color(0xFF9DBBD6), 1.3);
      }
      p.line(way([-4, y, -4 + long, y]), const Color(0xFFC9BC9C), 2);
    }
    final clip = box(-8, -61, 8, -53.4, 2);
    p
      ..cut(clip, const Color(0xFFB8C3D0), lift: .4)
      ..line(way([-4, -56.6, 4, -56.6]), StartPaper.slate, 1.4);
  });
  // The pen that is about to tick the last one.
  p.turned(17, -26, 34, () {
    final pen = corners([-2.6, -23, 2.6, -23, 2.6, 9, 0, 15.6, -2.6, 9]);
    p
      ..cut(pen, StartPaper.gold, lift: .9)
      ..side(pen, .6)
      ..lay(corners([-2.6, 9, 2.6, 9, 0, 15.6]), StartPaper.navy)
      ..lay(box(-2.6, -23, 2.6, -17.6, .8), StartPaper.coral);
  });
}

void _card(StartPaper p) {
  p.shadow(-30, 31);
  // The band it hangs on, laid over the edge of the step.
  final band = Path()
    ..moveTo(-3, -46)
    ..cubicTo(-26, -66, -48, -40, -40, -12)
    ..cubicTo(-37, 0, -42, 4, -46, 11);
  p
    ..strip(band, StartPaper.coral, 4.2, lift: .5)
    ..line(band, const Color(0xFFF2937A), .9);
  p.turned(0, -22, -5, () {
    final card = box(-31, -20, 31, 21, 3.6);
    p
      ..cut(card, StartPaper.cream)
      ..lay(both(card, box(-31, -20, 31, -9.4)), StartPaper.blue)
      ..line(way([-3, -15, 5, -15]), StartPaper.cream, 2.6)
      ..lay(box(-6, -21.6, 6, -18, 1.6), const Color(0xFFB8C3D0));
    // Somebody, without a face.
    final photo = box(-25.6, -5, -5.6, 16, 1.8);
    p
      ..lay(photo, const Color(0xFFBFD6E8))
      ..lay(both(photo, oval(-15.6, 17, 8.6, 8.4)), StartPaper.gold)
      ..lay(box(-17.6, 5, -13.6, 11, 1.6), const Color(0xFF6E422E))
      ..lay(oval(-15.6, 3.4, 4.9, 5.4), const Color(0xFF85523A))
      ..lay(
        both(oval(-15.6, 1.4, 5.7, 5.6), box(-22, -5, -9, 1.4)),
        StartPaper.navy,
      )
      ..line(way([1.4, -1, 21, -1]), StartPaper.navy, 2.8)
      ..line(way([1.4, 5, 16, 5]), const Color(0xFFC9BC9C), 2.2);
    for (final (i, wide) in const [1.2, 2.2, 1, 1.8, 1, 2.4, 1.4, 1].indexed) {
      p.line(
        way([2 + i * 3.0, 10.4, 2 + i * 3.0, 15.8]),
        StartPaper.navy,
        wide.toDouble(),
        round: false,
      );
    }
  });
}

void _phone(StartPaper p) {
  p.shadow(-14, 16);
  for (final (i, r) in const [13.0, 21.0, 29.0].indexed) {
    p.strip(
      bow(0, -33, r, 222, 96),
      [StartPaper.gold, const Color(0xFFF08A66), StartPaper.coral][i],
      4.4,
      lift: .5,
    );
  }
  p.turned(0, 0, 0, () {
    final body = box(-14.4, -38, 14.4, 0, 4);
    final glass = box(-12, -35.4, 12, -2.6, 2.4);
    p
      ..cut(body, StartPaper.navy, lift: .7)
      ..glow(glass, const Color(0xFF7FB4DF), const Color(0xFFF3D9A6))
      ..canvas.save()
      ..canvas.clipPath(glass)
      ..lay(
        Path()
          ..moveTo(-13, -14)
          ..lineTo(-7, -21)
          ..lineTo(5, -21.6)
          ..lineTo(9, -17)
          ..lineTo(13, -19)
          ..lineTo(13, 0)
          ..lineTo(-13, 0)
          ..close(),
        const Color(0xFF3C6E8E),
      )
      ..lay(
        Path()
          ..moveTo(-13, -8)
          ..quadraticBezierTo(0, -13, 13, -8)
          ..lineTo(13, 0)
          ..lineTo(-13, 0)
          ..close(),
        StartPaper.leaf,
      )
      ..canvas.restore()
      ..line(way([-3.4, -33, 3.4, -33]), StartPaper.navy, 2.2);
  });
}

void _car(StartPaper p) {
  const paint = Color(0xFFF0B84A);
  p.canvas
    ..save()
    ..scale(1.1);
  p.shadow(-28, 29);
  for (final x in const [-22.0, 22.0]) {
    p.lay(box(x - 5, -10, x + 5, 0, 2.6), const Color(0xFF1C2433));
  }
  final cabin = corners([-17, -42, 17, -42, 23.4, -25, -23.4, -25]);
  final roof = Path()..addPath(cabin, Offset.zero);
  final glass = corners([-15, -39.4, 15, -39.4, 19.8, -26, -19.8, -26]);
  final body = box(-28.6, -26.4, 28.6, -5.4, 5.4);
  p
    ..cut(roof, paint, lift: .5)
    ..line(roof, paint, 3)
    ..lay(glass, const Color(0xFF37506F))
    ..light(glass, corners([-10, -40, -2, -40, -8, -25, -17, -25]), .22)
    ..lay(box(-31.6, -29.4, -25.6, -25, 1.8), paint)
    ..lay(box(25.6, -29.4, 31.6, -25, 1.8), paint)
    // The disc behind the glass.
    ..lay(oval(12.6, -30.6, 3.7), StartPaper.cream)
    ..lay(oval(12.6, -30.6, 2.9), const Color(0xFF1E7FD0))
    ..cut(body, paint, lift: .4)
    ..light(body, box(-29, -27, 29, -23.6), .3)
    ..shade(body, box(-29, -11, 29, -5), .16)
    ..lay(box(-11, -19, 11, -14.6, 2), StartPaper.slate)
    ..lay(box(-9, -11.6, 9, -7.2, 1), StartPaper.cream);
  for (final x in const [-20.0, 20.0]) {
    p
      ..lay(oval(x, -17, 4.8), const Color(0xFFB9862E))
      ..glow(oval(x, -17, 3.7), const Color(0xFFFDF6E2), lampNear);
  }
  p.canvas.restore();
}

void _hall(StartPaper p) {
  p.canvas
    ..save()
    ..scale(1.05);
  final late = p.hour.lamps > .5;
  CampusHall.house(
    p.canvas,
    0,
    -14,
    land: (color) => Paint()..color = p.own(color),
    pane: Paint()
      ..color = late ? const Color(0xFFFFD58C) : p.own(const Color(0xFF55708A)),
    ivy: (corner, inwards) {
      final random = math.Random(inwards > 0 ? 9 : 4);
      for (final color in const [Color(0xFF4E8A63), Color(0xFF67A072)]) {
        for (var i = 0; i < 16; i++) {
          final across = random.nextDouble();
          p.dot(
            corner.dx + inwards * across * 18,
            corner.dy - random.nextDouble() * 32 * (1 - across * .6),
            2.6,
            color,
          );
        }
      }
    },
  );
  CampusHall.steps(
    p.canvas,
    0,
    -14,
    land: (color) => Paint()..color = p.own(color),
    count: 4,
  );
  p.canvas.restore();
}
