import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'pin_face.dart';

/// How a pin is drawn.
enum PinForm {
  /// Painted, with the name on it: a course or a Jammie route.
  tile,

  /// An icon with the name under it.
  icon,

  /// An icon with the name beside it, where there is width for that.
  line,
}

/// The painted ones first: they stand on their own, over the pages. The order
/// inside both stays.
List<PinFace> pinOrder(Iterable<PinFace> faces) => [
  for (final face in faces)
    if (face.painted) face,
  for (final face in faces)
    if (!face.painted) face,
];

/// Whether the pin at [index] has a neighbour of its own kind to change places
/// with.
bool pinCanMove(List<PinFace> faces, int index, int by) {
  final to = index + by;
  return index >= 0 &&
      to >= 0 &&
      to < faces.length &&
      faces[to].painted == faces[index].painted;
}

/// How many tiles stand in each row, with at most [most] in one.
///
/// Every row is full. When there are too many for one, the first row has the
/// fewest, so its tiles are the widest.
List<int> tileRows(int count, int most) {
  if (count <= most) return [if (count > 0) count];

  final rows = (count / most).ceil();
  final first = count - most * (rows - 1);
  // One alone over a row of four looks like a mistake.
  final shares = first == 1 && most > 2;
  return [
    if (shares) ...[2, most - 1] else ...[first, most],
    for (var i = 2; i < rows; i++) most,
  ];
}

/// How many columns the pages stand in, with at most [most].
///
/// Phones have rows of four. The last row may have fewer pages than the others,
/// but never one alone: without another way, they stand below each other.
int pageColumns(int count, int most) {
  if (count <= most) return math.max(1, count);
  final even = (count / (count / most).ceil()).ceil();
  for (
    var columns = math.min(most, math.max(4, even));
    columns > 1;
    columns--
  ) {
    if (count % columns != 1) return columns;
  }
  return 1;
}

/// What moving a pin one place is called. A pin that is [alone] in its row has
/// its neighbours above and below.
({String back, String on}) pinMoves({required bool alone}) => alone
    ? (back: 'Move up', on: 'Move down')
    : (back: 'Move left', on: 'Move right');

/// Pins next to each other: how many, from which, and how wide each place is.
typedef PinRow = ({int first, int count, double place, PinForm form});

/// Which pins share a row of a shelf, and how wide their places are.
class PinPlan {
  factory PinPlan({
    required int tiles,
    required int pages,
    required double width,
    required double scale,
  }) {
    double place(int columns) => (width - gap * (columns - 1)) / columns;

    var first = 0;
    final rows = <PinRow>[
      for (final count in tileRows(tiles, _mostTiles(width, scale)))
        (
          first: (first += count) - count,
          count: count,
          place: place(count),
          form: PinForm.tile,
        ),
    ];
    if (pages > 0) {
      final columns = pageColumns(pages, _mostPages(width, scale));
      final form = columns == 1 || place(columns) >= _lineFrom * scale
          ? PinForm.line
          : PinForm.icon;
      for (var i = 0; i < pages; i += columns) {
        rows.add((
          first: tiles + i,
          count: math.min(columns, pages - i),
          place: place(columns),
          form: form,
        ));
      }
    }
    return PinPlan._(rows, width);
  }

  factory PinPlan.of(
    List<PinFace> faces, {
    required double width,
    required double scale,
  }) {
    final tiles = faces.where((face) => face.painted).length;
    return PinPlan(
      tiles: tiles,
      pages: faces.length - tiles,
      width: width,
      scale: scale,
    );
  }

  const PinPlan._(this.rows, this.width);

  /// Between two pins in a row.
  static const gap = 12.0;

  /// An icon belongs to the name under it, so the next row stays well away.
  static const _iconGap = 24.0;

  /// Between the tiles and the pages.
  static const _groupGap = 28.0;

  static const _lineFrom = 128.0;

  final List<PinRow> rows;
  final double width;

  /// Two on every phone, as wide as a course's name needs.
  static int _mostTiles(double width, double scale) {
    int fit(double least) => ((width + gap) / (least + gap)).floor();
    final most = fit(28 + 84 * scale);
    return most <= 2 ? math.max(1, most) : fit(160 * scale).clamp(2, 4);
  }

  /// Four on every phone, fewer with large text.
  static int _mostPages(double width, double scale) => switch (width / scale) {
    < 170 => 1,
    < 200 => 2,
    < 228 => 3,
    final room => ((room + gap) / 88).floor().clamp(4, 8),
  };

  double _above(int row) => row == 0
      ? 0
      : rows[row - 1].form == PinForm.tile && rows[row].form != PinForm.tile
      ? _groupGap
      : rows[row].form == PinForm.icon
      ? _iconGap
      : gap;

  PinRow of(int index) => rows.lastWhere((row) => row.first <= index);

  /// Whether the pin fills its row.
  bool alone(int index) => of(index).place == width;

  /// Whether every pin of its kind fills a row.
  bool listed(int index) {
    final row = of(index);
    return row.form == PinForm.line && row.place == width;
  }
}

/// The place of every pin on a shelf.
class PinLayout {
  PinLayout._(this.plan, this.slots, this.height);

  /// [heights] is how tall every pin wants to be. Next to each other, tiles with
  /// short and with long names are equally tall.
  factory PinLayout(PinPlan plan, List<double> heights) {
    double tallest(Iterable<PinRow> rows) =>
        [for (final row in rows) ...heights.skip(row.first).take(row.count)]
            .fold(48.0, math.max);

    final beside = [
      for (final row in plan.rows)
        if (row.form == PinForm.tile && row.count > 1) row,
    ];
    final slots = <Rect>[];
    var top = 0.0;
    for (final (i, row) in plan.rows.indexed) {
      top += plan._above(i);
      final tall = tallest(beside.contains(row) ? beside : [row]);
      for (var column = 0; column < row.count; column++) {
        slots.add(
          Rect.fromLTWH(
            column * (row.place + PinPlan.gap),
            top,
            row.place,
            tall,
          ),
        );
      }
      top += tall;
    }
    return PinLayout._(plan, slots, top);
  }

  final PinPlan plan;
  final List<Rect> slots;
  final double height;

  PinForm form(int index) => plan.of(index).form;

  /// The place that [point] is over, for a pin that is at [from] now. A tile
  /// stays among the tiles and a page among the pages.
  int nearest(Offset point, {required int from}) {
    final tile = form(from) == PinForm.tile;
    var best = from;
    for (var i = 0; i < slots.length; i++) {
      if ((form(i) == PinForm.tile) == tile &&
          (slots[i].center - point).distanceSquared <
              (slots[best].center - point).distanceSquared) {
        best = i;
      }
    }
    return best;
  }
}
