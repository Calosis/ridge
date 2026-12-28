import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/oklch.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/range/range_art.dart';
import '../../../ui/landscape/range/range_painters.dart';
import '../../../ui/ridge_components.dart';
import '../learning_course_components.dart' show largeText;
import 'mark_book.dart';
import 'mark_names.dart';
import 'mark_row.dart' show pointsOf, titleOf;
import 'mark_scene.dart';

/// The marks of a course whose weights nobody knows.
///
/// In the sky stands the mark that the student hasn't seen, or else the average
/// of all, and the paper says at once that this isn't a mark for the course.
/// Under it stand a few of the marks as mountains: as high as the mark, with
/// its number above and its name below. They stand side by side because Ridge
/// can't say which of them is worth more. A tap on one puts it in the sky.
class MarksRange extends StatefulWidget {
  const MarksRange({
    super.key,
    required this.book,
    required this.pigment,
    this.course = '',
    this.paper,
  });

  /// With at least one mark that has a percentage.
  final MarkBook book;

  /// The solid of the course's paint.
  final Color pigment;

  /// Its code, which the names of the marks leave out.
  final String course;

  /// What stands under the picture of a page about one mark, whose name is the
  /// title. Without it that is what the marks have in common.
  final Widget? paper;

  @override
  State<MarksRange> createState() => _MarksRangeState();
}

/// Mountains with a narrower foot than those of a year, because there are few.
class _MarksLayout extends RangeLayout {
  const _MarksLayout({
    required super.width,
    required super.high,
    required super.first,
    required super.step,
    super.number,
    required this.reach,
  });

  @override
  final double reach;

  @override
  bool operator ==(Object other) =>
      other is _MarksLayout && other.reach == reach && super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, reach);
}

class _MarksRangeState extends State<MarksRange> with TickerProviderStateMixin {
  late final _rise = AnimationController(vsync: this);
  late final _front = AnimationController(
    vsync: this,
    duration: RidgeMotion.emphasized,
    value: 1,
  );

  RangeArt? _art;
  bool _began = false;

  /// The marks that have a mountain, in the order of the list.
  List<BookMark> _marks = const [];

  /// The id of the mark that was brought forward.
  String? _chosen;
  List<double> _was = const [], _to = const [];

  bool get _alone => widget.paper != null;

  int get _index =>
      _chosen == null ? -1 : _marks.indexWhere((mark) => mark.id == _chosen);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_began) return;
    _began = true;
    _rise.duration = const Duration(milliseconds: 900);
    context.reduceMotion ? _rise.value = 1 : _rise.forward();
  }

  List<double> _wanted() => [
    for (final mark in _marks) mark.id == _chosen ? 1.0 : 0.0,
  ];

  double _forward(int i) =>
      _was[i] + (_to[i] - _was[i]) * RidgeMotion.curve.transform(_front.value);

  void _choose(int index) {
    final id = index < 0 ? null : _marks[index].id;
    if (id == _chosen) return;
    HapticFeedback.selectionClick();
    setState(() {
      _was = [for (var i = 0; i < _marks.length; i++) _forward(i)];
      _chosen = id;
      _to = _wanted();
      context.reduceMotion ? _front.value = 1 : _front.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _art?.dispose();
    _rise.dispose();
    _front.dispose();
    super.dispose();
  }

  MarkAnswer _answer(BookMark mark) => MarkAnswer(
    over: mark.fresh && !_alone ? 'New mark' : '',
    figure: percentText(mark.percentage!),
    word: pointsOf(mark.grade) ?? '',
    name: _alone ? '' : titleOf(mark.grade),
    air: _alone ? 0 : 3,
  );

  /// The colours of one mountain after the other. They belong to one course, so
  /// only the light differs. Beside a new mark the others are bare rock.
  Color _tint(int i, {required bool quiet}) {
    final look = oklchOf(widget.pigment);
    final (light, turn) = const [
      (.0, 0.0),
      (.055, 7.0),
      (-.035, -5.0),
      (.03, 4.0),
      (-.015, 9.0),
    ][i % 5];
    return quiet
        ? oklch((l: .56 + light, c: look.c * .3, h: look.h + turn))
        : oklch((l: look.l + light, c: look.c, h: look.h + turn));
  }

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: LayoutBuilder(
      builder: (context, box) => _card(context, box.maxWidth),
    ),
  );

  /// The marks to draw in a card with [inner] pixels for them, how they are
  /// called, and what they are together.
  ///
  /// Three on a phone, so that each name has a third of the card. If one of
  /// them doesn't fit there whole, two. If that isn't enough either, under very
  /// large text, the mountains are only a picture, and [names] is empty.
  ({List<BookMark> marks, List<String> names, String title}) _pick(
    BuildContext context,
    double inner,
    TextStyle style,
  ) {
    final book = widget.book;
    if (_alone || book.numbers.length < 2) {
      return (marks: book.numbers, names: const [], title: '');
    }
    final short = shortMarkNames([
      for (final mark in book.marks) titleOf(mark.grade),
    ], course: widget.course);
    for (var count = inner > 480 ? 5 : 3; count > 1; count--) {
      if (count > book.numbers.length) continue;
      final (:marks, :title) = book.pick(count);
      final names = [for (final mark in marks) short[book.marks.indexOf(mark)]];
      final width = _step(inner, count) - _between;
      final lines = count == 2 ? 3 : 2;
      if (names.every(
        (name) => fitsLines(context, name, style, width, lines),
      )) {
        return (marks: marks, names: names, title: title);
      }
    }
    return (marks: book.pick(2).marks, names: const [], title: '');
  }

  /// At least so much is free between two names.
  static const _between = 16.0;

  /// From one mountain to the next.
  static double _step(double inner, int count) =>
      math.min(inner / count, count == 1 ? 104 : 150);

  Widget _card(BuildContext context, double width) {
    final type = context.type;
    final (:hour, :look) = markLight(context);
    final inner = width - 32;
    final (:marks, :names, :title) = _pick(
      context,
      inner,
      type.body.copyWith(fontWeight: FontWeight.w600),
    );
    final count = marks.length;
    final step = _step(inner, count);
    if (!listEquals(
      [for (final mark in marks) mark.id],
      [for (final mark in _marks) mark.id],
    )) {
      _marks = marks;
      if (_index < 0) _chosen = null;
      _was = _to = _wanted();
      _front.value = 1;
    } else {
      _marks = marks;
    }

    final index = _index;
    final fresh = _alone || count == 1
        ? -1
        : marks.indexWhere((mark) => mark.id == widget.book.fresh?.id);
    final average = widget.book.average!;
    final whole = count == 1
        ? _answer(marks.first)
        : fresh >= 0
        ? _answer(marks[fresh])
        : MarkAnswer(
            figure: percentText(average.value),
            name: 'average of ${widget.book.counted}',
            air: 3,
          );
    final answer = index < 0 ? whole : _answer(marks[index]);

    final room = width - 32;
    // As much sky as the longest name needs, so that the mountains stay where
    // they are when another one comes forward.
    var words = Size.zero;
    for (final answer in [whole, for (final mark in marks) _answer(mark)]) {
      final size = answer.measure(context, room);
      words = Size(
        math.max(words.width, size.width),
        math.max(words.height, size.height),
      );
    }
    final number = type.figure(20).copyWith(color: look.sky.text);
    final sizes = [
      for (final mark in marks) measureText(context, _figure(mark), number),
    ];
    final under =
        MediaQuery.textScalerOf(context).scale(1) > 1.05 ||
        words.width > room ||
        words.height > 150;
    final high = (width * (count == 1 ? .33 : .36))
        .clamp(100.0, 168.0)
        .roundToDouble();
    // Bonus points go over 100. Then that one is the measure for all.
    final most = marks.map((mark) => mark.percentage!).fold(100.0, math.max);
    final tallest = marks.map((mark) => mark.percentage!).reduce(math.max);
    // The number on the highest one stays under the words.
    final over = names.isEmpty
        ? 0.0
        : sizes.first.height + 6 - high * (1 - math.max(0.0, tallest) / most);
    final caption = title.isEmpty
        ? 0.0
        : measureText(context, title, type.label, room).height + 24;
    final top =
        (!under
            ? 14 + words.height
            : caption > 0
            ? 0
            : 40.0) +
        caption +
        math.max(0.0, over);
    final land = (top + high).roundToDouble();

    final layout = _MarksLayout(
      width: width,
      high: high + _sunk,
      first: (width - step * count) / 2 + step / 2,
      step: step,
      reach: count == 1 ? step * 1.5 : (step * 1.12).clamp(48, high * .9),
      number: names.isEmpty
          ? Size.zero
          : Size(
              sizes.map((size) => size.width).reduce(math.max),
              sizes.first.height,
            ),
    );
    final peaks = [
      for (final (i, mark) in marks.indexed)
        RangePeak(
          seed: titleOf(mark.grade),
          color: _tint(i, quiet: fresh >= 0 && i != fresh),
          // A mark of 0 is level with the edge, and all others count from there.
          height:
              (_sunk + high * math.max(0, mark.percentage!) / most) /
              (high + _sunk),
        ),
    ];
    if (_art?.shows(peaks, layout, look) != true) {
      _art?.dispose();
      _art = RangeArt(peaks, layout, look);
    }
    final art = _art!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Large words have no room in the sky. They still come first.
        if (under)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: MarkAnswerWords(answer, ink: context.rc.ink),
          ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: count == 1 ? null : () => _choose(-1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: land,
                child: Stack(
                  children: [
                    Positioned.fill(
                      bottom: -_sunk,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: RangeSkyPainter(
                            look: look,
                            date: hour,
                            words: under
                                ? Size.zero
                                : Size(16 + words.width, 14 + words.height),
                            art: art,
                          ),
                        ),
                      ),
                    ),
                    if (!under)
                      Positioned(
                        left: 16,
                        right: 16,
                        top: 14,
                        child: MarkAnswerWords(answer, ink: look.sky.text),
                      ),
                    Positioned.fill(
                      bottom: -_sunk,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: RangePainter(
                            art,
                            rise: _rise,
                            front: _front,
                            forward: _forward,
                          ),
                        ),
                      ),
                    ),
                    if (caption > 0)
                      Positioned(
                        left: 16,
                        right: 16,
                        top: top - math.max(0.0, over) - caption + 16,
                        child: EvenText(
                          title,
                          style: type.label.copyWith(color: look.sky.text),
                        ),
                      ),
                    for (final (i, mark) in marks.indexed)
                      if (art.numberOf(i) case final place?)
                        Positioned.fromRect(
                          rect: place.shift(Offset(0, land + _sunk)),
                          child: FadeTransition(
                            opacity: _rise.drive(
                              CurveTween(
                                curve: RangePainter.way(i, count, again: false),
                              ),
                            ),
                            child: ExcludeSemantics(
                              child: Text(
                                _figure(mark),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: number,
                              ),
                            ),
                          ),
                        ),
                    // One mountain has nothing behind it, and those without
                    // names are only a picture.
                    for (final (i, mark) in marks.indexed.take(names.length))
                      Positioned(
                        left: layout.middle(i) - step / 2,
                        width: step,
                        top: top,
                        bottom: 0,
                        child: Semantics(
                          container: true,
                          sortKey: OrdinalSortKey(1 + i / 100),
                          selected: i == index,
                          child: RidgePress(
                            label:
                                '${titleOf(mark.grade)}, '
                                '${percentText(mark.percentage!)}',
                            onTap: () => _choose(i == index ? -1 : i),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (names.isNotEmpty)
                ExcludeSemantics(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      (width - step * count) / 2,
                      14,
                      (width - step * count) / 2,
                      0,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, name) in names.indexed)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: _between / 2,
                              ),
                              child: EvenText(
                                name,
                                centered: true,
                                style: type.body.copyWith(
                                  height: 1.3,
                                  fontWeight:
                                      i == index || index < 0 && i == fresh
                                      ? FontWeight.w600
                                      : null,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            names.isEmpty && fresh < 0 ? 14 : 20,
            16,
            18,
          ),
          child: Semantics(
            container: true,
            sortKey: const OrdinalSortKey(2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.paper ??
                    _Average(widget.book, leads: count > 1 && fresh < 0),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// How far the feet of the mountains lie under the edge of the picture. They
  /// run out flat, and two of those side by side look like a bowl.
  static const _sunk = 22.0;

  static String _figure(BookMark mark) =>
      percentText(mark.percentage!).replaceAll('%', '');
}

/// The average, unless it [leads] in the sky already, and what it isn't.
class _Average extends StatelessWidget {
  const _Average(this.book, {required this.leads});

  final MarkBook book;
  final bool leads;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final (:value, :included) = book.average!;
    if (included == 1) {
      // Its number stands above.
      return Text(
        book.marks.length == 1
            ? 'One mark so far. It isn’t your course mark.'
            : 'The only mark with a number so far. It isn’t your course mark.',
        style: type.meta,
      );
    }
    final note = EvenText(
      included == book.marks.length
          ? 'All marks count equally here, so it isn’t your course mark.'
          : 'They count equally here, so it isn’t your course mark.',
      style: type.meta,
    );
    if (leads) return note;
    final large = largeText(context);
    final figure = Text(percentText(value), style: type.figure(24));
    final title = EvenText('Average of ${book.counted}', style: type.lead);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 18),
        if (large) ...[
          title,
          figure,
        ] else
          Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: RidgeSpace.m),
              figure,
            ],
          ),
        const SizedBox(height: 6),
        note,
      ],
    );
  }
}
