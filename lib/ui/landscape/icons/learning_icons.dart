import 'package:material_ui/material_ui.dart';

import 'icon_paper.dart';

const _cream = IconPaper.cream;
const _gold = IconPaper.gold;
const _coral = IconPaper.coral, _navy = IconPaper.navy;

void paintMegaphone(IconPaper p) => p.turned(26, 30, -16, () {
  final cone = corners([-15, -7.6, 13, -19, 13, 19, -15, 7.6]);
  p
    ..turned(-6, 14, 10, () => p.cut(box(-4, -9, 4, 11, 3), p.stand))
    ..cut(box(-23, -8, -12, 8, 3.6), _cream)
    ..cut(cone, p.main)
    ..lowerSide(cone, 2, .16)
    ..lay(oval(13, 0, 6.4, 19), _cream)
    ..lay(oval(13.8, 0, 4.2, 14.4), p.deep)
    ..line(
      Path()
        ..moveTo(23.4, -6.6)
        ..lineTo(28, -8.8)
        ..moveTo(23.4, 6.6)
        ..lineTo(28, 8.8),
      _gold,
      4.6,
    );
});

void paintSheets(IconPaper p) {
  p
    ..turned(33, 29, 8, () => p.cut(box(-16, -20, 16, 20, 2.6), p.main))
    ..turned(28, 31, -5, () {
      p
        ..sheet(-16.5, -21, 16.5, 21, fold: 11, corner: p.rule)
        ..words(-10.4, -11.6, const [11], color: p.ink, wide: 3.8)
        ..words(-10.4, -3, const [21, 21, 13], gap: 7);
    });
}

void paintSheet(IconPaper p) => p.turned(30, 30, -4, () {
  p
    ..sheet(-17, -22, 17, 22, fold: 13, corner: p.main)
    ..words(-10.4, -10, const [9], color: p.ink, wide: 4.4)
    ..words(-10.4, 0, const [21, 13], gap: 8, wide: 3.6);
});

void paintAnswerSheet(IconPaper p) {
  p.turned(27, 30, -4, () {
    p.sheet(-17, -22, 17, 22);
    for (var i = 0; i < 3; i++) {
      final y = -9.0 + i * 10.5;
      p
        ..dot(-9.4, y, 4.2, p.ink)
        ..words(-2, y, [i == 0 ? 7 : 12]);
      if (i != 1) p.dot(-9.4, y, 1.9, _cream);
    }
  });
  p.pencil(43, 37, 24, _gold);
}

void paintBars(IconPaper p) {
  for (final (x, top, color) in [
    (9.0, 31.0, _gold),
    (24.0, 9.0, p.main),
    (39.0, 21.0, _cream),
  ]) {
    final bar = box(x, top, x + 12, 50, 2.6);
    p
      ..cut(bar, color)
      ..rightSide(bar, x + 7.6);
  }
  p.lay(box(6, 48, 54, 52.4, 2.2), p.stand);
}

void paintTalk(IconPaper p) {
  p
    ..cut(bubble(6, 8, 42, 34, left: true), p.main)
    ..words(14, 17, const [18], color: p.onMain, wide: 3.2)
    ..cut(bubble(19, 22, 54, 46, left: false), _cream);
  for (var i = 0; i < 3; i++) {
    p.dot(28.0 + i * 8.6, 34, 2.8, p.ink);
  }
}

void paintBubble(IconPaper p) {
  p.cut(bubble(7, 11, 53, 44, left: true), p.main);
  for (var i = 0; i < 3; i++) {
    p.dot(19.0 + i * 11, 27.6, 3.6, p.onMain);
  }
}

void _hair(IconPaper p, Path head, Path hair) => p.lay(both(head, hair), _navy);

void paintPeople(IconPaper p) {
  // A bun, short hair, and a round cloud of curls in front.
  p.dot(16, 11.6, 3.6, _navy);
  p.person(16, 21, .86, IconPaper.skins[1], _gold);
  _hair(p, oval(16, 21, 6.9), box(0, 0, 30, 18.4));
  p.person(44, 21, .86, IconPaper.skins[2], _cream);
  _hair(p, oval(44, 21, 6.9), box(30, 0, 60, 17.8));
  p.cut(oval(30, 17.4, 10.6, 10), _navy, lift: .5);
  p.person(30, 21, 1.04, IconPaper.skins[0], p.main);
}

void paintClipboard(IconPaper p) => p.turned(30, 31, -3, () {
  p
    ..cut(box(-19, -21, 19, 23, 4.4), p.main)
    ..lay(box(-14.4, -15.6, 14.4, 18.6, 1.6), _cream)
    ..words(-8.6, -4.6, const [17, 17, 10], gap: 7.4)
    ..cut(box(-8.4, -25.4, 8.4, -15.4, 3), _gold, lift: .6);
});

void paintHandIn(IconPaper p) {
  p.turned(28, 30, -4, () {
    p
      ..cut(box(-19, -21, 17, 22, 4), p.main)
      ..lay(box(-12, -21, 17, 22, 3), _cream)
      ..words(-6, -11, const [15, 15, 9], gap: 7.6);
    for (var i = 0; i < 4; i++) {
      p.line(
        corners([-21, -14.0 + i * 10, -14, -14.0 + i * 10], close: false),
        p.stand,
        2.8,
      );
    }
  });
  p.pencil(43, 35, 28, _coral);
}

enum DayMark { none, days, tick, cross, star, plus }

void paintCalendar(IconPaper p, [DayMark mark = DayMark.none]) {
  final sheet = box(9, 12, 51, 52, 5);
  p
    ..cut(sheet, _cream)
    ..canvas.save()
    ..canvas.clipPath(sheet)
    ..lay(box(9, 12, 51, 24, 0), p.main)
    ..canvas.restore();
  for (final x in const [20.0, 40.0]) {
    p.lay(box(x - 2.4, 7, x + 2.4, 17.6, 2.4), p.stand);
  }
  switch (mark) {
    case DayMark.none:
      for (var i = 0; i < 6; i++) {
        final x = 19.0 + i % 3 * 11, y = 33.0 + i ~/ 3 * 10;
        p.lay(
          box(x - 3.4, y - 3, x + 3.4, y + 3, 1.6),
          i == 4 ? _gold : p.rule,
        );
      }
    case DayMark.days:
      for (var i = 0; i < 8; i++) {
        p.dot(16.8 + i % 4 * 8.8, 33.4 + i ~/ 4 * 9.6, 2.8, p.ink);
      }
    case DayMark.tick:
      p.tick(30, 38, 9, p.ink, 5);
    case DayMark.cross:
      p.line(
        Path()
          ..moveTo(23, 31)
          ..lineTo(37, 45)
          ..moveTo(37, 31)
          ..lineTo(23, 45),
        _coral,
        5,
      );
    case DayMark.star:
      p.lay(star(30, 38.4, 10.6), _gold);
    case DayMark.plus:
      p.line(
        Path()
          ..moveTo(30, 30)
          ..lineTo(30, 46)
          ..moveTo(22, 38)
          ..lineTo(38, 38),
        p.ink,
        5,
      );
  }
}

void paintLink(IconPaper p) => p.turned(30, 30, -42, () {
  final one = box(-25, -8.4, 5, 8.4, 8.4), two = box(-5, -8.4, 25, 8.4, 8.4);
  p
    ..strip(one, _cream, 6)
    ..strip(two, p.main, 6);
  // The first lies over the second on one side.
  p.canvas
    ..save()
    ..clipRect(const Rect.fromLTRB(-6, -14, 12, 0));
  p
    ..line(one, _cream, 6)
    ..canvas.restore();
});

void paintPhoto(IconPaper p) => p.turned(30, 30, -5, () {
  const frame = Rect.fromLTRB(-18, -14, 18, 13);
  p
    ..cut(box(-22, -18, 22, 18, 3.4), _cream)
    ..canvas.save()
    ..canvas.clipRect(frame)
    ..lay(Path()..addRect(frame), const Color(0xFFBFDDEA))
    ..dot(9, -6, 4.4, _gold)
    ..lay(
      corners([
        -20,
        14,
        -20,
        3,
        -13,
        -2.6,
        -11,
        -4,
        3,
        -4,
        6,
        -1,
        12,
        5,
        20,
        8,
        20,
        14,
      ]),
      p.main,
    )
    ..lay(corners([-20, 14, -20, 9, 0, 6, 20, 11, 20, 14]), p.deep)
    ..canvas.restore();
});

void paintPdf(IconPaper p) => p.turned(30, 30, -3, () {
  p
    ..sheet(-17, -23, 17, 23, fold: 10)
    ..words(-10.4, -14, const [9])
    ..words(-10.4, 16.4, const [21])
    ..cut(box(-23, -7.4, 21, 9.6, 3), p.main, lift: .7);
  // Drawn, so that it needs no font.
  final letters = Path()
    ..moveTo(-15.4, 5.4)
    ..lineTo(-15.4, -3.2)
    ..lineTo(-12.4, -3.2)
    ..arcToPoint(const Offset(-12.4, 2), radius: const Radius.circular(2.6))
    ..lineTo(-15.4, 2)
    ..moveTo(-3.6, -3.2)
    ..lineTo(-3.6, 5.4)
    ..lineTo(-1.6, 5.4)
    ..arcToPoint(
      const Offset(-1.6, -3.2),
      radius: const Radius.circular(4.3),
      clockwise: false,
    )
    ..close()
    ..moveTo(13.4, -3.2)
    ..lineTo(8.2, -3.2)
    ..lineTo(8.2, 5.4)
    ..moveTo(8.2, 1.2)
    ..lineTo(12.4, 1.2);
  p.line(letters, p.onMain, 2.7);
});

void paintDocument(IconPaper p) => p.turned(30, 30, -3, () {
  p
    ..sheet(-18, -23, 18, 23, fold: 10)
    ..words(-11, -13.4, const [13], color: p.ink, wide: 4.4)
    ..lay(box(-12.6, -5.6, -1.4, 5.6, 1.8), p.ink)
    ..words(4.4, -3.6, const [7, 7], gap: 7)
    ..words(-11, 11, const [22, 14], gap: 6.4);
});

void paintTable(IconPaper p) => p.turned(30, 30, -3, () {
  final table = box(-20, -20, 20, 21, 4);
  p
    ..cut(table, _cream)
    ..canvas.save()
    ..canvas.clipPath(table)
    ..lay(box(-20, -20, 20, -9), p.main)
    ..lay(box(-20, -9, -8, 21), p.rule)
    ..lay(box(6, 1, 20, 11), p.rule);
  final grid = Path();
  for (final y in const [-9.0, 1.0, 11.0]) {
    grid
      ..moveTo(-20, y)
      ..lineTo(20, y);
  }
  for (final x in const [-8.0, 6.0]) {
    grid
      ..moveTo(x, -20)
      ..lineTo(x, 21);
  }
  p
    ..line(grid, p.deep, 1.7)
    ..canvas.restore();
});

void paintSlides(IconPaper p) {
  p
    ..line(corners([30, 40, 20, 53], close: false), p.stand, 3.4)
    ..line(corners([30, 40, 40, 53], close: false), p.stand, 3.4)
    ..cut(box(8, 11, 52, 43, 2.4), _cream)
    ..cut(box(5, 7.6, 55, 14, 3), p.main, lift: .5)
    ..dot(23, 28.4, 9.6, p.ink)
    ..lay(
      Path()
        ..moveTo(24.4, 27)
        ..lineTo(24.4, 16.8)
        ..arcToPoint(
          const Offset(34.6, 27),
          radius: const Radius.circular(10.2),
        )
        ..close(),
      _gold,
    )
    ..words(39.4, 24, const [6, 6, 6], gap: 6.4);
}

void paintZip(IconPaper p) {
  final body = box(9, 14, 51, 51, 5);
  p
    ..cut(joined(body, box(9, 9, 29, 24, 4)), p.main)
    ..rightSide(body, 36, .10)
    ..lay(box(26, 14, 34, 51), p.deep);
  for (var i = 0; i < 6; i++) {
    final y = 17.0 + i * 5.6;
    p.lay(box(i.isEven ? 26 : 30, y, i.isEven ? 30 : 34, y + 3.4, .6), _cream);
  }
  p
    ..cut(box(25, 31, 35, 45, 3), _cream, lift: .6)
    ..lay(box(28.4, 37, 31.6, 42, 1.4), p.deep);
}

void paintCode(IconPaper p) => p.turned(30, 30, -3, () {
  p
    ..sheet(-18, -23, 18, 23, color: _navy, fold: 10)
    ..words(-11, -13.4, const [10], color: _coral)
    ..line(
      Path()
        ..addPolygon(const [
          Offset(-5, -4),
          Offset(-12, 3),
          Offset(-5, 10),
        ], false)
        ..addPolygon(const [
          Offset(5, -4),
          Offset(12, 3),
          Offset(5, 10),
        ], false),
      _cream,
      3.6,
    )
    ..words(-11, 17, const [16], color: p.rule);
});
