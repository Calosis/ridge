import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart';
import '../../data/study/uct_marks.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/landscape/landscape_look.dart';
import '../../ui/landscape/range/range_art.dart';
import '../../ui/landscape/range/range_painters.dart';
import '../../ui/results_summary.dart' show numericGrade, resultBand;
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'results_chart.dart';

/// One year of marks as a range of mountains: every course is a peak in its own
/// pigment, as high as its mark, under the sky of this minute.
///
/// In the sky stands the average. A tap on a peak, or a finger that moves along
/// them, brings one forward, and its mark stands there instead.
///
/// The average counts numeric marks only and gives each course the same weight,
/// so the paper under the range says so. UCT classifies courses, not this
/// average, so the class it would fall in is called a range. Heights start at
/// zero and mean the same in every year, so nothing is made to look worse or
/// better than it is. The place of a course without a mark yet stays
/// empty.
///
/// The card has another side for those who would rather see a chart, and the
/// phone remembers which one a student looked at last.
class ResultsRange extends StatefulWidget {
  const ResultsRange({
    super.key,
    required this.results,
    this.chosen,
    this.onChosen,
  });

  /// One year, in the order of the list under it.
  final List<CourseResult> results;

  /// The code of the course that stands in front. Without [onChosen] the range
  /// keeps that itself.
  final String? chosen;
  final ValueChanged<String?>? onChosen;

  /// Whether there is anything to draw. A result without a number, such as
  /// "PA", has no height, so a year of nothing else is only a list.
  static bool shows(List<CourseResult> results) => results.any(_stands);

  static bool _stands(CourseResult result) =>
      result.finalGrade.isEmpty || numericGrade(result.finalGrade) != null;

  /// The average of the numeric marks. Cut, not rounded: 74.96 must not read as
  /// 75 beside "Upper second range".
  static double? average(List<CourseResult> results) {
    final marks = [for (final r in results) ?numericGrade(r.finalGrade)];
    if (marks.isEmpty) return null;
    final sum = marks.reduce((a, b) => a + b);
    // 64.1 times ten is a hair less than 641 for a computer.
    return (sum / marks.length * 10 + 1e-6).floorToDouble() / 10;
  }

  @override
  State<ResultsRange> createState() => _ResultsRangeState();
}

/// Where the average falls, worded so that it does not read as a result.
String _rangeWords(double average) => switch (resultBand(average)) {
  'First' => 'First-class range',
  'Third' => 'Third-class range',
  'Fail' => 'Below a pass',
  final band => '$band range',
};

String _nameOf(CourseResult course) =>
    course.title.isEmpty ? course.code : course.title;

String _number(double mark) =>
    mark.toStringAsFixed(mark == mark.roundToDouble() ? 0 : 1);

/// "CSC" and "2042S", which stand on two lines.
List<String> _parts(String code) {
  final match = RegExp(r'^([A-Za-z]+)[\s-]*(\d.*)$').firstMatch(code.trim());
  return match == null ? [code.trim()] : [match[1]!, match[2]!];
}

/// The one big answer: the average, or the mark of the course in front.
typedef _Answer = ({double? mark, String word, String? name});

String _heard(_Answer answer) => [
  ?answer.name,
  if (answer.name == null) answer.word,
  if (answer.mark case final mark?) _number(mark),
  if (answer.name != null) answer.word,
].join(', ');

class _ResultsRangeState extends State<ResultsRange>
    with TickerProviderStateMixin {
  late final _rise = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _forget();
    });
  late final _front = AnimationController(
    vsync: this,
    duration: RidgeMotion.emphasized,
    value: 1,
  );
  final _scroll = ScrollController();

  /// Which side is up: 0 is the mountains and 1 the chart.
  late final _turned = AnimationController(vsync: this)
    ..addListener(_changeSides)
    ..addStatusListener((status) {
      if (!status.isAnimating) _picture.allowSnapshotting = false;
    });

  /// While the card turns, only a picture of it does.
  final _picture = SnapshotController();
  bool _chart = false;

  /// Whether the chart has been needed yet. From then on both sides are kept,
  /// so that nothing has to be built in the middle of a turn.
  bool _both = false;

  late List<CourseResult> _courses = _standing();
  String? _own;
  bool _began = false;

  /// The mountains as they stand, and those of the year before this one, which
  /// go down first.
  RangeArt? _art, _last;

  /// How far each peak has come forward, before and after this change.
  late List<double> _was = _wanted();
  late List<double> _to = _wanted();

  String? get _chosen => widget.onChosen == null ? _own : widget.chosen;

  int get _index => _chosen == null
      ? -1
      : _courses.indexWhere((course) => course.code == _chosen);

  @override
  void initState() {
    super.initState();
    _recall();
  }

  static const _side = 'results.chart';

  Future<void> _recall() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getBool(_side);
      if (saved != true || !mounted || _both) return;
      _both = true;
      _turned.value = 1;
    } catch (_) {
      // Then it starts with the mountains.
    }
  }

  Future<void> _remember(bool chart) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_side, chart);
    } catch (_) {
      // Only the next visit would have been different.
    }
  }

  void _turnOver() {
    if (_turned.isAnimating || _picture.allowSnapshotting) return;
    final chart = !_chart;
    HapticFeedback.selectionClick();
    _rise.value = 1;
    _turned.duration = context.reduceMotion
        ? RidgeMotion.standard
        : const Duration(milliseconds: 460);
    setState(() => _both = true);
    _picture.allowSnapshotting = true;
    // The first frame builds the other side, and then it starts to move.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) chart ? _turned.forward() : _turned.reverse();
    });
    _remember(chart);
  }

  /// Nobody sees it, because the card stands on its edge just then.
  void _changeSides() {
    final chart = _turned.value >= .5;
    if (chart == _chart) return;
    setState(() => _chart = chart);
    _picture.clear();
  }

  List<CourseResult> _standing() =>
      widget.results.where(ResultsRange._stands).toList();

  List<double> _wanted() => [
    for (var i = 0; i < _courses.length; i++) i == _index ? 1.0 : 0.0,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_began) return;
    _began = true;
    _grow();
  }

  void _grow() {
    _rise.duration = Duration(
      milliseconds:
          (_last == null ? 700 : 900) + 60 * _courses.length.clamp(0, 9),
    );
    if (context.reduceMotion) {
      _rise.value = 1;
      _forget();
    } else {
      _rise.forward(from: 0);
    }
  }

  void _forget() {
    _last?.dispose();
    _last = null;
  }

  @override
  void didUpdateWidget(ResultsRange old) {
    super.didUpdateWidget(old);
    final before = _courses;
    _courses = _standing();
    if (_same(before, _courses)) return _turn();

    if (_index < 0) _own = null;
    _was = _to = _wanted();
    _front.value = 1;
    _forget();
    _last = _art;
    _art = null;
    _afterwards(() => _scroll.jumpTo(0));
    _grow();
  }

  static bool _same(List<CourseResult> a, List<CourseResult> b) => listEquals(
    [for (final r in a) (r.code, r.finalGrade)],
    [for (final r in b) (r.code, r.finalGrade)],
  );

  void _turn() {
    final to = _wanted();
    if (listEquals(to, _to)) return;
    _was = [for (var i = 0; i < _courses.length; i++) _forward(i)];
    _to = to;
    context.reduceMotion ? _front.value = 1 : _front.forward(from: 0);
    if (_index >= 0) _afterwards(() => _reveal(_index));
  }

  /// Lists may not move while the page is being built.
  void _afterwards(VoidCallback move) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) move();
      });

  /// Moves a range that is wider than the card, until all of a mountain shows.
  void _reveal(int index) {
    final layout = _art?.layout;
    if (layout == null || index < 0) return;
    final position = _scroll.position;
    // With half of each neighbour, or in the middle where that doesn't fit.
    final middle = layout.middle(index) - position.viewportDimension / 2;
    final room = math.max(0, position.viewportDimension / 2 - layout.step);
    final to = position.pixels
        .clamp(middle - room, middle + room)
        .clamp(0.0, position.maxScrollExtent);
    if (to == position.pixels) return;
    context.reduceMotion
        ? _scroll.jumpTo(to)
        : _scroll.animateTo(
            to,
            duration: RidgeMotion.emphasized,
            curve: RidgeMotion.curve,
          );
  }

  double _forward(int i) =>
      _was[i] + (_to[i] - _was[i]) * RidgeMotion.curve.transform(_front.value);

  /// Brings one course forward, or with null the average back.
  void _choose(int? index) {
    final code = index == null ? null : _courses[index].code;
    if (code == _chosen) return;
    HapticFeedback.selectionClick();
    if (widget.onChosen case final onChosen?) return onChosen(code);
    setState(() {
      _own = code;
      _turn();
    });
  }

  @override
  void dispose() {
    _art?.dispose();
    _forget();
    _rise.dispose();
    _front.dispose();
    _turned.dispose();
    _picture.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_courses.isEmpty) return const SizedBox.shrink();
    final still = context.reduceMotion;
    return AnimatedBuilder(
      animation: _turned,
      builder: (context, sides) {
        final t = Curves.easeInOutCubic.transform(_turned.value);
        // How much of the card is turned away.
        final away = math.sin(t * math.pi);
        final turn = Matrix4.identity();
        if (!still && _turned.isAnimating) {
          turn
            ..setEntry(3, 2, .0007)
            ..rotateY(math.pi * (t < .5 ? t : t - 1));
        }
        return IgnorePointer(
          ignoring: _turned.isAnimating,
          child: Transform(
            alignment: Alignment.center,
            transform: turn,
            child: RidgeCard(
              padding: EdgeInsets.zero,
              child: Stack(
                children: [
                  Opacity(opacity: still ? 1 - away : 1, child: sides),
                  if (!still && _turned.isAnimating)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black.withValues(alpha: .22 * away),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
      child: SnapshotWidget(
        controller: _picture,
        mode: SnapshotMode.permissive,
        child: LayoutBuilder(
          builder: (context, box) => _card(context, box.maxWidth),
        ),
      ),
    );
  }

  LandscapeLook _look(BuildContext context, DateTime hour) {
    final scope = RidgeSkyScope.maybeOf(context);
    final free = scope?.campusLight ?? true;
    return LandscapeLook(
      sky: (free ? CampusSky.at(hour) : CampusSky.brand)
          .forAppearance(Theme.of(context).brightness)
          .forWeather(scope?.weather),
      light: lightFromTheRight(hour, scope?.weather),
      canvas: context.rc.surface,
      weather: scope?.weather,
    );
  }

  Widget _card(BuildContext context, double width) {
    final c = context.rc;
    final type = context.type;
    final now = ClockScope.now(context);
    final free = RidgeSkyScope.maybeOf(context)?.campusLight ?? true;
    final hour = free ? now : DateTime.utc(now.year, now.month, now.day, 13);
    final look = _look(context, hour);

    final average = ResultsRange.average(_courses);
    final index = _index;
    final chosen = index < 0 ? null : _courses[index];
    final mark = chosen == null ? average : numericGrade(chosen.finalGrade);
    final _Answer answer = (
      mark: mark,
      word: chosen == null
          ? (average == null ? 'No marks yet' : 'Average')
          : (mark == null ? 'Not released yet' : resultBand(mark)),
      name: chosen == null ? null : _nameOf(chosen),
    );

    final scaler = MediaQuery.textScalerOf(context);
    Size measure(String text, TextStyle style, [double wide = 1000]) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: wide);
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final figure = type.figure(width < 300 ? 50 : 58);
    final lines = [
      for (final (mark, word) in [
        if (average != null) (average, 'Average'),
        for (final course in _courses)
          if (numericGrade(course.finalGrade) case final mark?)
            (mark, resultBand(mark)),
      ])
        measure(_number(mark), figure).width +
            measure('\u2002$word', type.heading).width,
      if (average == null) measure('Not released yet', type.title).width,
    ];
    final longest = lines.reduce(math.max);
    // Larger words, or a second line of them, would lie over the mountains.
    // They stand under them.
    final under = scaler.scale(1) > 1.05 || longest > width - 32;
    // As much sky as the longest name of this year needs, so that the range
    // stays where it is when another peak is chosen.
    final names = under
        ? 0.0
        : [
            for (final course in _courses)
              measure(_nameOf(course), type.lead, width - 32).height,
          ].reduce(math.max);
    // Over each summit stands its mark, while the average is in the sky.
    final numbers = type.figure(16).copyWith(color: look.sky.text);
    final marks = [
      for (final course in _courses)
        if (numericGrade(course.finalGrade) case final mark?)
          measure(_number(mark), numbers),
    ];
    final double words = under
        ? (52 + (marks.isEmpty ? 0 : marks.first.height)).roundToDouble()
        : (12 + measure('0', figure).height + names + 4).roundToDouble();
    final high = (width * .37).clamp(108.0, 156.0).roundToDouble();
    final land = words + high;

    final labels = [
      for (final course in _courses)
        for (final part in _parts(course.code)) measure(part, type.micro),
    ];
    final foot = (labels.first.height * 2 + 18).roundToDouble();
    final least = math.max(
      44.0,
      [...labels, ...marks].map((size) => size.width).reduce(math.max) + 8,
    );
    const side = 6.0;
    final count = _courses.length;
    var step = (width - side * 2) / count;
    final slides = step < least;
    // Half a mountain at the edge says that there are more.
    if (slides) {
      final room = width - side;
      step = room / math.max((room / least - .5).floor() + .5, 1.5);
    }
    step = math.min(step, 104);
    final span = slides ? side * 2 + step * count : width;
    final layout = RangeLayout(
      width: span,
      high: high,
      first: (span - step * count) / 2 + step / 2,
      step: step,
      // One mark is the average itself.
      number: marks.length < 2
          ? Size.zero
          : Size(
              marks.map((size) => size.width).reduce(math.max),
              marks.first.height,
            ),
    );
    final peaks = [
      for (final course in _courses)
        RangePeak(
          seed: course.code,
          color: c.coursePaint(course.code).solid,
          height: switch (numericGrade(course.finalGrade)) {
            final mark? => mark.clamp(0, 100) / 100,
            null => null,
          },
        ),
    ];
    if (_art?.shows(peaks, layout, look) != true) {
      _art?.dispose();
      _art = RangeArt(peaks, layout, look);
    }

    final peaksRow = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => _choose(null),
      // A finger along the range meets one peak after the other.
      onHorizontalDragUpdate: slides
          ? null
          : (drag) {
              final at = (drag.localPosition.dx - layout.first) / step;
              _choose(at.round().clamp(0, count - 1));
            },
      child: SizedBox(
        width: span,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: land,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: RangePainter(
                    _art!,
                    last: _last,
                    rise: _rise,
                    front: _front,
                    forward: _forward,
                  ),
                ),
              ),
            ),
            if (!layout.number.isEmpty)
              for (final (i, course) in _courses.indexed)
                if (_art!.numberOf(i) case final place?)
                  Positioned(
                    left: place.left,
                    width: place.width,
                    top: land + place.top,
                    height: place.height,
                    child: FadeTransition(
                      opacity: _rise.drive(
                        CurveTween(
                          curve: RangePainter.way(
                            i,
                            count,
                            again: _last != null,
                          ),
                        ),
                      ),
                      child: AnimatedOpacity(
                        opacity: index < 0 ? 1 : 0,
                        duration: context.reduceMotion
                            ? Duration.zero
                            : RidgeMotion.standard,
                        child: ExcludeSemantics(
                          child: Text(
                            _number(numericGrade(course.finalGrade)!),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                            style: numbers,
                          ),
                        ),
                      ),
                    ),
                  ),
            for (final (i, course) in _courses.indexed)
              Positioned(
                left: layout.middle(i) - step / 2,
                width: step,
                top: words,
                bottom: 0,
                child: Semantics(
                  container: true,
                  selected: i == index,
                  child: RidgePress(
                    label: _spoken(course),
                    onTap: () => _choose(i == index ? null : i),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: _PeakName(course.code, chosen: i == index),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final mountains = SizedBox(
      height: land + foot,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: land,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: RangeSkyPainter(
                  look: look,
                  date: hour,
                  words: under ? Size.zero : Size(16 + longest, words),
                  art: _art,
                ),
              ),
            ),
          ),
          if (!under)
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: _AnswerWords(answer, figure: figure, ink: look.sky.text),
            ),
          Positioned.fill(
            child: Semantics(
              sortKey: const OrdinalSortKey(1),
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                physics: slides ? null : const NeverScrollableScrollPhysics(),
                child: peaksRow,
              ),
            ),
          ),
        ],
      ),
    );
    final marked = average != null;
    // The button has the corner beside the words, or under large ones.
    final beside = marked && !under ? 68.0 : 16.0;
    final room = width - 16 - beside;

    final basis = _basis(under: under);
    final range = average == null ? '' : _rangeWords(average);
    String about(CourseResult course) => numericGrade(course.finalGrade) == null
        ? '${course.code} · Not released yet'
        : '${course.code} · Average ${_number(average!)}';
    // Both sides are as high, whichever course is in front.
    var lowest = marked ? 44.0 : 0.0;
    if (marked && !under) {
      double high(String lead, List<String> lines) => [
        measure(lead, type.lead, room).height,
        for (final line in lines) measure(line, type.meta, room).height,
      ].reduce((a, b) => a + b);
      lowest = [
        lowest,
        high(range, basis),
        for (final course in _courses) high(_nameOf(course), [about(course)]),
      ].reduce(math.max).ceilToDouble();
    }

    Widget paper(List<Widget> children) => Padding(
      padding: EdgeInsets.fromLTRB(16, 6, beside, marked && under ? 64 : 16),
      child: RidgeResize(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: lowest),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
    Widget last(List<Widget> children) => Semantics(
      container: true,
      sortKey: const OrdinalSortKey(2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    final below = [
      if (under) ...[
        _AnswerWords(answer, figure: figure, ink: c.ink),
        if (chosen != null) const SizedBox(height: RidgeSpace.m),
      ],
    ];
    final averaged = 'Average ${average == null ? '' : _number(average)}';
    final whole = '$averaged · $range';
    final said = [
      if (marked)
        Text(
          // With a course in front it would seem to be about that.
          chosen == null
              ? range
              : under || measure(whole, type.lead).width <= room
              ? whole
              : averaged,
          style: type.lead,
        ),
      for (final line in basis) Text(line, style: type.meta),
    ];

    final front = Column(
      key: const ValueKey('mountains'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        mountains,
        paper([...below, last(said)]),
      ],
    );
    if (!marked) return front;

    Widget back() {
      final marks = _marks(context);
      final bands = ResultsChart.groups(marks);
      final box = Size(width - 24, land + foot - 20);
      final counts = bands.values.toList();
      var ring = RingLayout.fit(box, counts, [
        for (final band in bands.keys)
          measure(ResultsChart.wordFor(band), ResultsChart.words(context)),
      ]);
      // A ring without its marks says little, so the words give way first.
      if (!ring.holds(
        measure(marks.first.number, ResultsChart.number(context, ring)),
      )) {
        ring = RingLayout.fit(box, counts, const []);
      }
      final alone = ring.words.isEmpty;
      final shown = mark ?? average;
      return Column(
        key: const ValueKey('chart'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: land + foot,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: ResultsChart(
                marks: marks,
                layout: ring,
                answer: under
                    ? null
                    : _RingAnswer(
                        _heard(answer),
                        mark: shown,
                        word: mark == null ? 'Average' : answer.word,
                        room: ring.hole * 2 - 14,
                      ),
                open: _rise,
                front: _front,
                forward: _forward,
                chosen: index,
                onChoose: _choose,
              ),
            ),
          ),
          paper([
            ...below,
            last([
              // Where the ring has no room for them, the marks stand here.
              if (alone) ...[
                for (final band in bands.keys)
                  Wrap(
                    spacing: RidgeSpace.m,
                    children: [
                      Text(band, style: type.lead),
                      Text(
                        [
                          for (final mark in marks)
                            if (mark.band == band) mark.number,
                        ].join(', '),
                        style: type.lead,
                      ),
                    ],
                  ),
                const SizedBox(height: RidgeSpace.s),
              ],
              if (chosen == null || under)
                ...said
              else ...[
                Text(_nameOf(chosen), style: type.lead),
                Text(about(chosen), style: type.meta),
              ],
            ]),
          ]),
        ],
      );
    }

    return Stack(
      children: [
        Offstage(key: const ValueKey('front'), offstage: _chart, child: front),
        if (_both)
          Offstage(
            key: const ValueKey('back'),
            offstage: !_chart,
            child: back(),
          ),
        Positioned(
          key: const ValueKey('turn'),
          right: 12,
          bottom: 12,
          child: Semantics(
            sortKey: const OrdinalSortKey(3),
            child: RidgeRoundButton(
              icon: _chart
                  ? PhosphorIconsRegular.mountains
                  : PhosphorIconsRegular.chartDonut,
              label: _chart ? 'Show as mountains' : 'Show as a chart',
              background: c.sunk,
              onTap: _turnOver,
            ),
          ),
        ),
      ],
    );
  }

  /// The marks for the chart: the best class first, and in each the order of
  /// the list.
  List<ChartMark> _marks(BuildContext context) {
    final marks = [
      for (final (i, course) in _courses.indexed)
        if (numericGrade(course.finalGrade) case final mark?)
          (
            index: i,
            number: _number(mark),
            letters: _parts(course.code).first,
            band: resultBand(mark),
            spoken: _spoken(course),
            paint: context.rc.coursePaint(course.code),
          ),
    ];
    return [
      for (final band in UctClass.values)
        for (final mark in marks)
          if (mark.band == resultBand(band.from.toDouble())) mark,
    ];
  }

  /// What the average is made of, and what is missing from it. Lines of their
  /// own are easier to read when the text is large.
  List<String> _basis({required bool under}) {
    final marks = _courses.where((r) => r.finalGrade.isNotEmpty).length;
    final pending = _courses.length - marks;
    final others = widget.results.length - _courses.length;
    final missing = [
      if (pending > 0) '$pending not released yet',
      if (others > 0) '$others without a number',
    ];
    return [
      if (marks > 0)
        marks == 1 ? 'Of 1 mark' : 'Of $marks marks, all counted equally',
      if (under) ...missing else if (missing.isNotEmpty) missing.join(', '),
    ];
  }

  static String _spoken(CourseResult course) {
    final mark = numericGrade(course.finalGrade);
    return [
      _nameOf(course),
      if (course.title.isNotEmpty) course.code,
      if (mark == null)
        'Not released yet'
      else ...[
        course.finalGrade,
        resultBand(mark),
      ],
    ].join(', ');
  }
}

/// "84 First" and under it "Business intelligence". The number counts to the
/// next one.
class _AnswerWords extends StatelessWidget {
  const _AnswerWords(this.answer, {required this.figure, required this.ink});

  final _Answer answer;
  final TextStyle figure;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final still = context.reduceMotion;
    final (:mark, :word, :name) = answer;
    final heading = type.heading.copyWith(color: ink);
    return Semantics(
      container: true,
      // Heard before the peaks, also where it stands under them.
      sortKey: const OrdinalSortKey(0),
      label: _heard(answer),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mark == null)
            Text(word, style: type.title.copyWith(color: ink))
          else
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: mark),
              duration: still
                  ? Duration.zero
                  : const Duration(milliseconds: 700),
              curve: RidgeMotion.enter,
              builder: (context, t, _) => Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: t.toStringAsFixed(
                        mark == mark.roundToDouble() ? 0 : 1,
                      ),
                      style: figure.copyWith(color: ink),
                    ),
                    TextSpan(text: '\u2002$word', style: heading),
                  ],
                ),
              ),
            ),
          if (name != null) Text(name, style: type.lead.copyWith(color: ink)),
        ],
      ),
    );
  }
}

/// The same answer in the middle of the ring.
class _RingAnswer extends StatelessWidget {
  const _RingAnswer(
    this.heard, {
    required this.mark,
    required this.word,
    required this.room,
  });

  final String heard;
  final double mark;
  final String word;

  /// How wide the middle is.
  final double room;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    sortKey: const OrdinalSortKey(0),
    label: heard,
    excludeSemantics: true,
    child: SizedBox(
      width: room * .86,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            // It counts from one answer to the next, but not from nothing: the
            // card brings it along when it turns.
            tween: Tween(begin: mark, end: mark),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 500),
            curve: RidgeMotion.enter,
            builder: (context, t, _) => Text(
              t.toStringAsFixed(mark == mark.roundToDouble() ? 0 : 1),
              maxLines: 1,
              softWrap: false,
              style: context.type.figure((room * .34).clamp(24, 46)),
            ),
          ),
          Text(word, textAlign: TextAlign.center, style: context.type.label),
        ],
      ),
    ),
  );
}

class _PeakName extends StatelessWidget {
  const _PeakName(this.code, {required this.chosen});

  final String code;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final parts = _parts(code);
    final wash = c.coursePaint(code).wash;
    return AnimatedContainer(
      duration: context.motion(RidgeMotion.standard),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: ShapeDecoration(
        color: chosen ? wash : wash.withValues(alpha: 0),
        shape: ridgeShape(RidgeRadius.tile),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, part) in parts.indexed)
            Text(
              part,
              maxLines: 1,
              softWrap: false,
              style: context.type.micro.copyWith(
                color: i == 0 && parts.length > 1 ? c.course(code) : c.ink,
              ),
            ),
        ],
      ),
    );
  }
}

/// The shape of a year that is loading: a mountain that belongs to nobody yet.
class ResultsRangeSkeleton extends StatelessWidget implements RidgeStandIn {
  const ResultsRangeSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: LayoutBuilder(
      builder: (context, box) {
        final high = (box.maxWidth * .37).clamp(108.0, 156.0).roundToDouble();
        return RidgeSkeleton(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: high + 96,
                child: CustomPaint(
                  painter: _QuietMountain(context.rc.neutralFill, high * .8),
                  child: const Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 22, 16, 0),
                      child: SkeletonBlock(width: 128, height: 44),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 6; i++)
                      const SkeletonBlock(width: 34, height: 26),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 9,
                  children: [
                    SkeletonBlock(width: 132, height: 15),
                    SkeletonBlock(width: 200),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _QuietMountain extends CustomPainter {
  const _QuietMountain(this.color, this.high);

  final Color color;
  final double high;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = mountainContour()
      ..lineTo(400, 100)
      ..lineTo(0, 100)
      ..close();
    final box = outline.getBounds();
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(-size.width * .08, size.height - high)
      ..scale(size.width * 1.16 / 400, high / (100 - box.top))
      ..translate(0, -box.top)
      ..drawPath(outline, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_QuietMountain old) =>
      old.color != color || old.high != high;
}
