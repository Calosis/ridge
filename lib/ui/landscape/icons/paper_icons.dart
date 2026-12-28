import 'package:material_ui/material_ui.dart';

import 'icon_paper.dart';

// What is read, written, sent and kept.

const _cream = IconPaper.cream, _linen = IconPaper.linen;
const _straw = IconPaper.straw, _navy = IconPaper.navy;
const _gold = IconPaper.gold, _coral = IconPaper.coral;

void paintEnvelope(IconPaper p) {
  final body = box(6, 13, 54, 48, 4.4);
  p
    ..cut(body, _cream)
    ..line(way([8.4, 45.6, 24, 32]), _straw, 1.8)
    ..line(way([51.6, 45.6, 36, 32]), _straw, 1.8)
    ..cut(
      Path()
        ..moveTo(6, 17.4)
        ..arcToPoint(const Offset(10.4, 13), radius: const Radius.circular(4.4))
        ..lineTo(49.6, 13)
        ..arcToPoint(const Offset(54, 17.4), radius: const Radius.circular(4.4))
        ..lineTo(33.4, 34)
        ..quadraticBezierTo(30, 36.8, 26.6, 34)
        ..close(),
      p.main,
      lift: .8,
    );
}

void paintOpenEnvelope(IconPaper p) {
  final front = Path()
    ..moveTo(6, 27)
    ..lineTo(30, 41)
    ..lineTo(54, 27)
    ..lineTo(54, 47.6)
    ..arcToPoint(const Offset(49.6, 52), radius: const Radius.circular(4.4))
    ..lineTo(10.4, 52)
    ..arcToPoint(const Offset(6, 47.6), radius: const Radius.circular(4.4))
    ..close();
  p
    ..cut(corners([6, 27, 30, 8, 54, 27, 54, 46, 6, 46]), p.main)
    ..lay(corners([10, 28, 30, 12, 50, 28]), p.deep)
    ..cut(box(13, 10, 47, 44, 2.6), _cream, lift: .6)
    ..words(19.4, 18, const [12], color: p.ink, wide: 3.6)
    ..words(19.4, 25.4, const [21, 15], gap: 6.4)
    ..cut(front, p.main, lift: .5)
    ..shade(front, corners([54, 27, 54, 52, 8, 52]), .1);
}

void paintScroll(IconPaper p) => p
  ..cut(box(15, 11, 45, 49), _cream)
  ..words(21, 23.4, const [18, 11], gap: 7, color: p.ink, wide: 3.6)
  ..words(21, 37.4, const [18])
  ..cut(box(9, 7, 46, 16, 4.5), _linen, lift: .6)
  ..lay(oval(12.6, 11.5, 2.2, 2.6), _straw)
  ..cut(box(14, 43.6, 51, 52.6, 4.5), _linen, lift: .6)
  ..lay(oval(47.4, 48.1, 2.2, 2.6), _straw)
  ..lay(box(25, 42.6, 36, 53.6, 1), p.main);

void paintCertificate(IconPaper p) => p
  ..cut(box(6, 9, 54, 44, 3.4), _cream)
  ..words(14, 18.4, const [26], color: p.ink, wide: 4)
  ..words(14, 26, const [17, 11], gap: 7)
  ..cut(corners([35, 38, 41, 38, 40, 54.6, 36.4, 51.4, 32, 52.6]), p.main)
  ..cut(corners([43, 38, 49, 38, 52, 52.6, 47.6, 51.4, 44, 54.6]), p.main)
  ..cut(star(42, 35.6, 11, .85, 10), _gold, lift: .5)
  ..lay(oval(42, 35.6, 5), _cream);

void paintReceipt(IconPaper p) => p.turned(30, 30, 4, () {
  final slip = Path()
    ..moveTo(-15, -23)
    ..lineTo(15, -23)
    ..lineTo(15, 20);
  for (var i = 0; i < 6; i++) {
    slip
      ..lineTo(12.5 - i * 5, 24)
      ..lineTo(10.0 - i * 5, 20);
  }
  p
    ..cut(slip..close(), _cream)
    ..words(-9, -15, const [18], color: p.ink, wide: 4.4);
  for (final (i, long) in const [7.0, 9.6, 7.0].indexed) {
    final y = -5.6 + i * 6.8;
    p
      ..words(-9, y, [long])
      ..words(5.6, y, const [3.4], color: p.ink);
  }
  p.lay(box(-10.6, 12, 10.6, 17, 2), p.ink);
});

void paintNewspaper(IconPaper p) => p
  ..turned(33, 31, 6, () => p.cut(box(-21, -20, 21, 20, 3), _linen))
  ..turned(29, 31, -3, () {
    p
      ..cut(box(-21, -20, 21, 20, 3), _cream)
      ..lay(box(-16, -15.4, 16, -8.6, 1.4), p.ink)
      ..lay(box(-16, -4, 0, 9, 1.6), p.main)
      ..lay(
        corners([-16, 7, -9, -.6, -4.6, 3.6, -2.4, 2, 0, 4.4, 0, 9, -16, 9]),
        p.deep,
      )
      ..words(5.4, -2.4, const [9, 9, 7], gap: 5.4)
      ..words(-14.6, 14.4, const [29]);
  });

void paintBrowser(IconPaper p) {
  final window = box(6, 10, 54, 50, 5);
  p
    ..cut(window, _cream)
    ..lay(both(window, box(6, 10, 54, 20.6)), p.main);
  for (final x in const [13.0, 19.4, 25.8]) {
    p.dot(x, 15.3, 2, p.onMain);
  }
  p
    ..lay(box(12, 26.6, 28, 43.6, 2), p.ink)
    ..lay(corners([15, 40.6, 20, 32, 25, 40.6]), _cream)
    ..words(34.4, 28.4, const [13, 13, 8], gap: 6.8);
}

void paintChecklist(IconPaper p) => p.turned(30, 30, -4, () {
  p.sheet(-18, -23, 18, 23, fold: 10);
  for (var i = 0; i < 3; i++) {
    final y = -8.6 + i * 10.6;
    p
      ..tick(-8, y, 4, p.ink, 3.6)
      ..words(1.4, y, [i == 1 ? 7 : 10]);
  }
});

void paintList(IconPaper p) => p.turned(30, 30, -4, () {
  p.sheet(-18, -23, 18, 23, fold: 10);
  for (var i = 0; i < 3; i++) {
    final y = -8.6 + i * 10.6;
    p
      ..dot(-9.6, y, 4.2, p.ink)
      ..words(-1, y, [i == 1 ? 8 : 12], wide: 3.8);
  }
});

void paintBookmark(IconPaper p) {
  final ribbon = corners([31, 6, 46, 6, 46, 37, 38.5, 30.6, 31, 37]);
  p
    ..turned(28, 32, -4, () {
      p
        ..cut(box(-18, -20, 18, 21, 3.4), _cream)
        ..words(-11, -9, const [9, 9], gap: 7)
        ..words(-11, 6, const [22, 16], gap: 7);
    })
    ..cut(ribbon, p.main)
    ..rightSide(ribbon, 38.5);
}

void paintNotebook(IconPaper p) => p.turned(30, 30, -4, () {
  final cover = box(-19, -23, 19, 23, 4.4);
  p
    ..cut(box(-16, -21, 21.6, 25, 3), _cream)
    ..cut(cover, p.main, lift: .4)
    ..shade(cover, box(-19, -23, -11.6, 23), .2)
    ..lay(box(-6, -14.6, 9, -3.4, 2), _cream)
    ..words(-2.2, -9, const [7.6], color: p.ink, wide: 3.4)
    ..lay(box(12.4, -23, 16, 23), _gold);
});

void paintOpenBook(IconPaper p) {
  p.cut(
    Path()
      ..moveTo(5, 18)
      ..lineTo(55, 18)
      ..lineTo(55, 50)
      ..lineTo(34, 50)
      ..quadraticBezierTo(30, 54, 26, 50)
      ..lineTo(5, 50)
      ..close(),
    p.main,
  );
  for (final side in const [-1.0, 1.0]) {
    final page = Path()
      ..moveTo(30, 47.6)
      ..cubicTo(30 + side * 6, 43, 30 + side * 14, 43, 30 + side * 21.6, 45.4)
      ..lineTo(30 + side * 21.6, 12.4)
      ..cubicTo(30 + side * 14, 9.6, 30 + side * 6, 10, 30, 15)
      ..close();
    p.lay(page, _cream);
    if (side > 0) p.shade(page, box(30, 0, 34, 60), .1);
    for (var i = 0; i < 4; i++) {
      final first = i == 0 && side < 0, y = 20.6 + i * 6.4;
      p.line(
        Path()
          ..moveTo(30 + side * 5.6, y + 1)
          ..quadraticBezierTo(
            30 + side * 11,
            y - 2,
            30 + side * (i == 3 ? 12 : 16.6),
            y - 1,
          ),
        first ? p.ink : p.rule,
        first ? 3.6 : 2.8,
      );
    }
  }
}

void paintBooks(IconPaper p) {
  final tall = box(9, 9, 20.4, 50, 2.4), wide = box(21.2, 16, 33.6, 50, 2.4);
  p
    ..cut(tall, p.main)
    ..lay(box(9, 15, 20.4, 18.6), _cream)
    ..rightSide(tall, 16.4)
    ..cut(wide, _cream)
    ..lay(box(24.4, 22, 30.4, 33, 1.4), p.ink)
    ..rightSide(wide, 29.6, .09)
    ..turned(43.4, 32.4, -14, () {
      final leaning = box(-5.6, -18.6, 5.6, 18, 2.4);
      p
        ..cut(leaning, _gold)
        ..shade(leaning, box(1.8, -20, 8, 20));
    })
    ..lay(box(5, 48.8, 55, 53, 2), p.stand);
}

void paintPaperclip(IconPaper p) => p
  ..turned(33, 33, 5, () {
    p
      ..sheet(-17, -19, 17, 20, fold: 0)
      ..words(-6, 1, const [16, 16, 9], gap: 7);
  })
  ..turned(21, 25, -8, () {
    p.strip(
      Path()
        ..moveTo(5, 3)
        ..lineTo(5, -10.4)
        ..arcToPoint(
          const Offset(-7, -10.4),
          radius: const Radius.circular(6),
          clockwise: false,
        )
        ..lineTo(-7, 9)
        ..arcToPoint(
          const Offset(.4, 9),
          radius: const Radius.circular(3.7),
          clockwise: false,
        )
        ..lineTo(.4, -7),
      p.main,
      4,
      lift: .6,
    );
  });

void paintSignature(IconPaper p) => p
  ..turned(29, 34, -4, () {
    p
      ..cut(box(-22, -15, 22, 17, 3), _cream)
      ..line(way([-15, 10, 15, 10]), p.rule, 2.8)
      ..line(
        Path()
          ..moveTo(-15, 4)
          ..cubicTo(-9, -14, -4, -10, -9, 2)
          ..cubicTo(-10, 6, -3, -4, 0, -2)
          ..cubicTo(2, 0, -2, 5, 2, 4)
          ..quadraticBezierTo(6, 3, 8, 1),
        p.ink,
        3.2,
      );
  })
  ..pencil(44, 22, 34, p.main);

void paintNib(IconPaper p) => p
  ..line(
    Path()
      ..moveTo(8, 49)
      ..cubicTo(16, 42, 20, 55, 28, 49.6),
    p.stand,
    3.8,
  )
  ..turned(33, 27, 45, () {
    final nib = Path()
      ..moveTo(-8, -4)
      ..cubicTo(-10, 6, -5, 14, 0, 25)
      ..cubicTo(5, 14, 10, 6, 8, -4)
      ..close();
    final holder = box(-9, -23, 9, -3, 3);
    p
      ..cut(nib, _gold)
      ..shade(nib, box(0, -10, 14, 30))
      ..line(way([0, 8, 0, 22]), _navy, 1.8)
      ..dot(0, 6.6, 2.6, _navy)
      ..cut(holder, p.main, lift: .5)
      ..rightSide(holder, 2);
  });

void paintQuote(IconPaper p) {
  p.cut(bubble(7, 10, 53, 44, left: true), _cream);
  for (final x in const [22.0, 38.0]) {
    p
      ..dot(x, 24.4, 5, p.ink)
      ..line(
        Path()
          ..moveTo(x + 3.2, 25)
          ..quadraticBezierTo(x + 3, 32, x - 3, 34.4),
        p.ink,
        3.6,
      );
  }
}

void paintCopy(IconPaper p) => p
  ..cut(box(9, 8, 39, 40, 4.4), p.main)
  ..cut(box(20, 19, 51, 52, 4.4), _cream)
  ..words(27, 29, const [10], color: p.ink, wide: 3.6)
  ..words(27, 36.6, const [17, 12], gap: 6.8);

void paintTicket(IconPaper p) => p.turned(30, 30, -14, () {
  final ticket = without(
    without(box(-24, -14, 24, 14, 3.4), oval(9, -14, 4)),
    oval(9, 14, 4),
  );
  p
    ..cut(ticket, p.main)
    ..lowerSide(ticket, 4, .1);
  for (var y = -6.4; y < 9; y += 6.4) {
    p.lay(box(7.8, y - 1.8, 10.2, y + 1.8, 1), p.onMain);
  }
  p
    ..lay(star(-8, .4, 9), _gold)
    ..line(way([16.4, -5, 16.4, 5]), p.onMain, 3);
});

/// The number that somebody is known by.
void paintHash(IconPaper p) => p
  ..strip(way([24, 10, 19, 50]), p.main, 6.6)
  ..strip(way([41, 10, 36, 50]), p.main, 6.6)
  ..strip(way([12, 22, 50, 22]), _cream, 6.6, lift: .7)
  ..strip(way([10, 38, 48, 38]), _cream, 6.6, lift: .7);

extension on IconPaper {
  /// A small picture of somebody, on a card.
  void _withPortrait(Rect frame) {
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(frame, const Radius.circular(1.8)));
    lay(Path()..addRect(frame), rule);
    person(frame.center.dx, frame.top + 7.6, .64, IconPaper.skins[0], ink);
    canvas.restore();
  }
}

void paintBadge(IconPaper p) => p
  ..line(way([19, 5, 30, 18, 41, 5]), _coral, 5)
  ..cut(box(12, 14, 48, 54, 4.6), _cream)
  ..lay(box(24, 17.6, 36, 21, 1.7), p.stand)
  .._withPortrait(const Rect.fromLTRB(20.4, 25, 39.6, 43.4))
  ..words(21.6, 48.4, const [17]);

void paintIdCard(IconPaper p) {
  final card = box(5, 12, 55, 49, 4.6);
  p
    ..cut(card, _cream)
    ..lay(both(card, box(5, 12, 55, 21)), p.main)
    .._withPortrait(const Rect.fromLTRB(10, 25, 28.4, 44))
    ..words(34, 28, const [14], color: p.ink, wide: 3.6)
    ..words(34, 35.4, const [15, 9], gap: 6.8);
}
