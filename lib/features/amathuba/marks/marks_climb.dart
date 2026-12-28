import 'dart:math' as math;

import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/study/mark_outlook.dart';
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/climb/climb_art.dart';
import '../../../ui/landscape/climb/climb_sky.dart';
import '../../../ui/ridge_components.dart';
import 'mark_scene.dart';

/// Where a course stands, as the way up its own mountain.
///
/// Every part of the course is a stretch as long as its weight and as steep as
/// its mark, so the bag stands as high as the points that are earned. What is
/// still open lies ahead, up to the mark that the student wants to finish on.
///
/// Only for a course whose weights are known. They are the student's own, so
/// the number is an estimate, and the paper says so.
class MarksClimb extends StatefulWidget {
  const MarksClimb({
    super.key,
    required this.outlook,
    required this.target,
    required this.pigment,
  });

  final MarkOutlook outlook;
  final int target;

  /// The solid of the course's paint.
  final Color pigment;

  @override
  State<MarksClimb> createState() => _MarksClimbState();
}

/// One stretch in words.
class _Leg {
  _Leg(PartOutlook this.part) : share = part.share;
  _Leg.unknown(this.share) : part = null;

  /// Null for the weight that nobody has described yet.
  final PartOutlook? part;
  final double share;

  double? get mark => part?.mark;
  String get name => part?.part.name ?? 'Not in your weights yet';

  /// As the student typed it, even when all of them add up to more than 100.
  String get counts =>
      'Counts ${markText(_tidy(part?.part.weight ?? share))} '
      'of the course';

  static double _tidy(double value) => double.parse(value.toStringAsFixed(1));

  String get detail {
    final part = this.part;
    if (part == null) return 'Add it under What do I need?';
    final mark = part.mark;
    if (mark == null) return 'Still to come';
    return [
      'Gives ${_points(mark * share / 100)} of ${_points(share)} points',
      if (part.origin == MarkOrigin.typed) 'you typed this mark',
      if (part.counted > 1) 'average of ${part.counted}',
    ].join(', ');
  }

  static String _points(double value) =>
      markText(_tidy(value)).replaceAll('%', '');

  MarkAnswer get answer => mark == null
      ? MarkAnswer(word: name)
      : MarkAnswer(figure: markText(_tidy(mark!)), name: name);
}

class _MarksClimbState extends State<MarksClimb> with TickerProviderStateMixin {
  late final _walk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final _way = CurvedAnimation(
    parent: _walk,
    curve: Curves.easeInOutCubic,
  );
  late final _front = AnimationController(
    vsync: this,
    duration: RidgeMotion.emphasized,
    value: 1,
  );

  ClimbArt? _art;
  bool _began = false;
  int _chosen = -1;
  late List<double> _was, _to;
  late List<_Leg> _legs = _all();

  List<_Leg> _all() {
    final outlook = widget.outlook;
    return [
      for (final part in outlook.parts)
        if (part.hasShare && part.mark != null) _Leg(part),
      for (final part in outlook.pending) _Leg(part),
      if (outlook.missing > 0) _Leg.unknown(outlook.missing),
    ];
  }

  Climb get _climb {
    final outlook = widget.outlook;
    final need = outlook.need(widget.target);
    return Climb(
      stretches: [
        for (final leg in _legs)
          ClimbStretch(
            share: leg.share,
            mark: leg.mark == null ? null : leg.mark! / 100,
          ),
      ],
      summit: need is NeedMark ? widget.target.toDouble() : outlook.best,
      goal: need is NeedMark,
    );
  }

  @override
  void initState() {
    super.initState();
    _was = _to = _wanted();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_began) return;
    _began = true;
    context.reduceMotion ? _walk.value = 1 : _walk.forward();
  }

  @override
  void didUpdateWidget(MarksClimb old) {
    super.didUpdateWidget(old);
    final many = _legs.length;
    _legs = _all();
    if (_legs.length != many) {
      _chosen = -1;
      _was = _to = _wanted();
      _front.value = 1;
    }
  }

  List<double> _wanted() => [
    for (var i = 0; i < _legs.length; i++) i == _chosen ? 1.0 : 0.0,
  ];

  double _forward(int i) =>
      _was[i] + (_to[i] - _was[i]) * RidgeMotion.curve.transform(_front.value);

  void _choose(int index) {
    if (index == _chosen) return;
    HapticFeedback.selectionClick();
    setState(() {
      _was = [for (var i = 0; i < _legs.length; i++) _forward(i)];
      _chosen = index;
      _to = _wanted();
      context.reduceMotion ? _front.value = 1 : _front.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _art?.dispose();
    _way.dispose();
    _walk.dispose();
    _front.dispose();
    super.dispose();
  }

  MarkAnswer get _whole {
    final outlook = widget.outlook;
    return switch (outlook.soFar) {
      null => const MarkAnswer(word: 'No marks yet'),
      _ when outlook.settled => MarkAnswer(
        figure: estimateText(outlook.earned),
        word: 'overall',
      ),
      final soFar => MarkAnswer(figure: estimateText(soFar), word: 'so far'),
    };
  }

  String get _marked {
    final outlook = widget.outlook;
    if (outlook.settled) return 'All of the course is marked';
    if (outlook.soFar == null) return 'All of the course is still open';
    return '${markText(_Leg._tidy(outlook.marked))} of the course is marked';
  }

  String get _basis {
    final outlook = widget.outlook;
    return [
      if (!outlook.settled && outlook.soFar != null)
        '${markText(_Leg._tidy(outlook.ahead))} is still open.',
      if (outlook.over)
        'Your weights add up to ${markText(_Leg._tidy(outlook.total))}.',
      if (outlook.soFar != null) 'This is an estimate from your weights.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: LayoutBuilder(builder: (context, box) => _card(context, box)),
  );

  Widget _card(BuildContext context, BoxConstraints box) {
    final width = box.maxWidth, type = context.type;
    final (:hour, :look) = markLight(context);
    final chosen = _chosen < 0 ? null : _legs[_chosen];
    final answer = chosen?.answer ?? _whole;

    final climb = _climb;
    final layout = ClimbLayout(
      width: width,
      high: (width * .4).clamp(112.0, 190.0).roundToDouble(),
      top: math.max(100, climb.highest),
    );
    if (_art?.shows(climb, layout, look, widget.pigment) != true) {
      _art?.dispose();
      _art = ClimbArt(climb, layout, look, widget.pigment);
    }
    final art = _art!;

    // The way starts low, so the words have the sky over its beginning. They
    // go under the picture when they would come near the mountain.
    final room = width * .7;
    var words = Size.zero;
    for (final answer in [_whole, for (final leg in _legs) leg.answer]) {
      final size = answer.measure(context, room);
      words = Size(
        math.max(words.width, size.width),
        math.max(words.height, size.height),
      );
    }
    final number = type.figure(16).copyWith(color: look.sky.text);
    final digit = measureText(context, '00', number);
    final least = -art.nodes.last.dy + ClimbArt.flagHigh + 20;
    final needed =
        12 + words.height + 6 - art.skyline(20 + words.width) + digit.height;
    final under =
        MediaQuery.textScalerOf(context).scale(1) > 1.05 ||
        words.width > room ||
        needed > least * 1.32;
    final land = (under ? least : math.max(least, needed)).roundToDouble();

    final bag = _bag(art);
    final flag = climb.goal
        ? switch (measureText(context, '${widget.target}%', number)) {
            // Beside the pole, on the way up.
            final size => _place(
              size,
              art.nodes.last.translate(
                -size.width / 2 - 6,
                -ClimbArt.flagHigh + 16,
              ),
            ),
          }
        : null;
    final taken = [bag, ?flag];
    final numbers = <int, Rect>{};
    // The heaviest first: where two would touch, that one is worth more.
    final heavy = [for (var i = 0; i < climb.behind; i++) i]
      ..sort((a, b) => _legs[b].share.compareTo(_legs[a].share));
    for (final i in heavy) {
      final from = art.nodes[i], to = art.nodes[i + 1];
      final x = (from.dx + to.dx) / 2;
      final size = measureText(context, _short(i), number);
      final high = [
        for (var at = -size.width / 2; at <= size.width / 2; at += 4)
          art.skyline(x + at),
      ].reduce(math.min);
      final rect = _place(size, Offset(x, high - 2));
      if (rect.left < 6 || taken.any(rect.inflate(3).overlaps)) continue;
      taken.add(numbers[i] = rect);
    }

    final picture = SizedBox(
      height: land,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: ClimbSkyPainter(
                  look: look,
                  date: hour,
                  // Down to the lowest number the sky stays calm enough to
                  // read on.
                  words: Size(
                    under ? 0 : 16 + words.width,
                    numbers.values
                        .map((rect) => rect.bottom + land)
                        .fold(under ? 0 : 12 + words.height, math.max),
                  ),
                  until: flag?.left ?? art.nodes.last.dx - 20,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: ClimbPainter(
                  art,
                  walk: _way,
                  front: _front,
                  forward: _forward,
                ),
              ),
            ),
          ),
          for (final MapEntry(key: i, value: rect) in numbers.entries)
            Positioned.fromRect(
              rect: rect.shift(Offset(0, land)),
              child: ExcludeSemantics(
                child: AnimatedOpacity(
                  opacity: _chosen < 0 ? 1 : 0,
                  duration: context.reduceMotion
                      ? Duration.zero
                      : RidgeMotion.standard,
                  child: FadeTransition(
                    opacity: _walk.drive(
                      CurveTween(
                        curve: Interval(
                          .15 + .6 * i / climb.behind,
                          .4 + .6 * i / climb.behind,
                        ),
                      ),
                    ),
                    child: Text(
                      _short(i),
                      maxLines: 1,
                      softWrap: false,
                      style: number,
                    ),
                  ),
                ),
              ),
            ),
          if (flag != null)
            Positioned.fromRect(
              rect: flag.shift(Offset(0, land)),
              child: Semantics(
                label: 'You want to finish on ${widget.target}%',
                excludeSemantics: true,
                child: Text(
                  '${widget.target}%',
                  maxLines: 1,
                  softWrap: false,
                  style: number,
                ),
              ),
            ),
          if (!under)
            Positioned(
              left: 16,
              top: 12,
              width: room,
              child: MarkAnswerWords(answer, ink: look.sky.text),
            ),
          Positioned.fill(
            child: Semantics(
              sortKey: const OrdinalSortKey(1),
              child: _touch(art, land),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        picture,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Semantics(
            container: true,
            sortKey: const OrdinalSortKey(2),
            child: RidgeResize(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (under) ...[
                    MarkAnswerWords(answer, ink: context.rc.ink),
                    const SizedBox(height: RidgeSpace.m),
                  ],
                  Text(chosen?.counts ?? _marked, style: type.lead),
                  if (chosen?.detail ?? _basis case final line
                      when line.isNotEmpty)
                    Text(line, style: type.meta),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _short(int i) =>
      markText(_Leg._tidy(_legs[i].mark!)).replaceAll('%', '');

  /// Something of [size] that stands on [foot].
  static Rect _place(Size size, Offset foot) => Rect.fromLTWH(
    foot.dx - size.width / 2,
    foot.dy - size.height,
    size.width,
    size.height,
  );

  Rect _bag(ClimbArt art) {
    final at = art.nodes[art.climb.behind];
    return Rect.fromLTRB(at.dx - 13, at.dy - 26, at.dx + 13, at.dy);
  }

  /// A tap brings one stretch forward. A finger that moves sideways belongs to
  /// the sections of the course.
  Widget _touch(ClimbArt art, double land) {
    int at(double x) {
      for (var i = 0; i < _legs.length; i++) {
        if (x < art.nodes[i + 1].dx) return i;
      }
      return _legs.length - 1;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapUp: (tap) {
        final point = tap.localPosition;
        // The sky belongs to all of them.
        final sky = point.dy - land < art.skyline(point.dx) - 44;
        final index = at(point.dx);
        _choose(sky || index == _chosen ? -1 : index);
      },
      child: Stack(
        children: [
          for (final (i, leg) in _legs.indexed)
            Positioned(
              left: art.nodes[i].dx,
              width: math.max(1, art.nodes[i + 1].dx - art.nodes[i].dx),
              top: land * .35,
              bottom: 0,
              child: Semantics(
                container: true,
                button: true,
                selected: i == _chosen,
                label: [
                  leg.name,
                  if (leg.mark case final mark?) markText(_Leg._tidy(mark)),
                  leg.counts,
                  if (leg.mark == null) 'Still to come',
                ].join(', '),
                onTap: () => _choose(i == _chosen ? -1 : i),
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }
}
