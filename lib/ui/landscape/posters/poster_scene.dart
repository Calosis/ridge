import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../campus_sky.dart';
import '../landscape_look.dart';
import '../mountain_relief.dart';
import '../scene_light.dart';

/// What a poster shows.
enum PosterKind {
  /// Christmas, and the day after it.
  festive,
  newYear,

  /// Freedom Day, Workers' Day, Family Day and Heritage Day.
  flag,
  tools,
  picnic,
  braai,

  /// The other public holidays.
  holiday,
  talk,
  course,

  /// A class test, and an exam.
  test,
  exam,
  concert,
  fair,
  exhibition,
  sport,

  /// Orientation, registration, the first day of lectures.
  term,

  /// The last day for something.
  closing,

  /// Nobody can tell what it is.
  plain;

  /// How many pictures there are of it, for two in a row.
  int get variants => switch (this) {
    course => 3,
    plain => 2,
    _ => 1,
  };
}

/// Everything that a poster depends on. The same one is painted only once.
@immutable
class Poster {
  const Poster(
    this.kind, {
    required this.at,
    this.timed = false,
    this.variant = 0,
  });

  final PosterKind kind;

  /// The campus day of what it is about, and with [timed] also the hour.
  final DateTime at;
  final bool timed;

  /// From 0 to [PosterKind.variants].
  final int variant;

  /// Whether it begins after dark. Only for what is painted outside.
  bool get late => timed && MountainLight.at(at, null).city > .4;

  /// Two posters with the same look share one picture.
  Object look({required bool dark}) => (
    kind,
    variant,
    dark,
    late,
    switch (kind) {
      PosterKind.test ||
      PosterKind.exam when timed => at.hour % 12 * 60 + at.minute,
      PosterKind.test || PosterKind.exam => -1,
      PosterKind.closing => at.year * 400 + at.month * 32 + at.day,
      _ => 0,
    },
  );

  @override
  bool operator ==(Object other) =>
      other is Poster &&
      other.kind == kind &&
      other.at == at &&
      other.timed == timed &&
      other.variant == variant;

  @override
  int get hashCode => Object.hash(kind, at, timed, variant);
}

/// The height that every scene is painted for.
const posterHeight = 150.0;

final posterShadow = Paint()..color = Colors.black.withValues(alpha: .18);

/// One picture, [posterHeight] high and as wide as it is given. Its upper left
/// is calm, for the date.
abstract class PosterScene {
  const PosterScene(this.poster, {required this.dark});

  final Poster poster;

  /// Ridge's night look.
  final bool dark;

  DateTime get at => poster.at;
  bool get late => poster.late;

  /// Whether the words on it are navy, in the day look. At night none is.
  bool get light => false;

  /// [m] is the middle of what it shows, right of the date.
  void paint(Canvas c, double w, double m);

  Color own(Color color) =>
      dark ? mixed(color, const Color(0xFF0E1A2C), .24) : color;
  Paint fill(Color color) => Paint()..color = own(color);

  /// A lamp keeps its strength in the night look.
  Paint lit(Color color) => Paint()..color = color;

  Paint line(Color color, double wide) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = wide
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = own(color);

  /// Whether something there would be behind the date.
  bool underDate(Offset at) =>
      at.dx < 152 && at.dy > 6 && at.dy < (at.dx < 106 ? 72 : 32);

  /// [m], but on a narrow poster further right, for what is as high as the date.
  double clear(double m) => math.max(m, 134);

  /// Small stars, none of them between the words.
  void stars(Canvas c, Iterable<Offset> places, double wide, double strength) =>
      c.drawPoints(
        ui.PointMode.points,
        [
          for (final at in places)
            if (!underDate(at)) at,
        ],
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wide
          ..color = Colors.white.withValues(alpha: strength),
      );

  Color wallTop(Color color) =>
      own(mixed(color, Colors.black, light && !dark ? 0 : .14));

  /// A wall, a little darker towards the top.
  void wall(Canvas c, double w, Color color, [double to = posterHeight]) =>
      c.drawRect(
        Rect.fromLTRB(0, 0, w, to),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, to), [
            wallTop(color),
            own(mixed(color, Colors.white, .06)),
          ]),
      );

  /// The mountain, [high] over its [foot], a little wider than the poster.
  void mountain(Canvas c, double w, double foot, double high, Color color) {
    final wide = math.max(w * .84, high * 6.2);
    c
      ..save()
      ..translate(w > 300 ? w - wide + 10 : (w - wide) * .5, foot - high)
      ..scale(wide / MountainRelief.width, high / MountainRelief.height)
      ..drawPicture(MountainRelief.on(own(_evening(color, .4))).bright)
      ..restore();
  }

  /// The sky outside, from above to where the land begins at [to]: a clear
  /// morning, or the evening for what begins late and in the night look.
  void sky(Canvas c, double w, double to, {List<Color>? day}) => c.drawRect(
    Rect.fromLTRB(0, 0, w, to),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, to),
        dark || late
            ? const [Color(0xFF1B3355), Color(0xFF5A5480), Color(0xFFD99A7E)]
            : day ??
                  const [
                    Color(0xFFBFD9E6),
                    Color(0xFFF4DDBB),
                    Color(0xFFF6C894),
                  ],
        const [0, .62, 1],
      ),
  );

  /// The light on trees and houses outside.
  SceneLight get outside => SceneLight(
    CampusSky.at(DateTime.utc(at.year, 10, 20, late ? 19 : 8))
        .forAppearance(dark || late ? Brightness.dark : Brightness.light),
    late ? .8 : 0,
  );

  /// Land that is lit less in the evening.
  Paint land(Color color) => fill(_evening(color, .46));

  Color _evening(Color color, double by) =>
      late ? mixed(color, const Color(0xFF14253C), by) : color;

  /// Soft land from edge to edge, with [y] at the left and right.
  void hill(Canvas c, double w, double y, double bow, Color color) =>
      c.drawPath(
        Path()
          ..moveTo(0, y)
          ..cubicTo(w * .3, y - bow, w * .55, y + bow, w, y - bow * .4)
          ..lineTo(w, posterHeight)
          ..lineTo(0, posterHeight)
          ..close(),
        land(color),
      );

  void shape(Canvas c, List<Offset> points, Paint paint) =>
      c.drawPath(Path()..addPolygon(points, true), paint);
}
