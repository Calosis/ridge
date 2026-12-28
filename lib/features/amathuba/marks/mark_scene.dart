import 'dart:math' as math;

import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/landscape/landscape_look.dart';
import '../../../ui/landscape/range/range_art.dart' show lightFromTheRight;
import '../../../ui/ridge_components.dart' show RidgeSkyScope;

/// How large [text] is at the reader's text size.
Size measureText(
  BuildContext context,
  String text,
  TextStyle style, [
  double room = double.infinity,
]) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: room);
  final size = painter.size;
  painter.dispose();
  return size;
}

/// Whether [text] takes no more than [lines] in a column of [width] pixels, and
/// no word of it is wider than that.
bool fitsLines(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
  int lines,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: lines,
  )..layout(maxWidth: width);
  final fits = !painter.didExceedMaxLines && painter.minIntrinsicWidth <= width;
  painter.dispose();
  return fits;
}

/// [text] with lines of about the same length, so that no word is left alone on
/// the last one. It stays one text. Only its box is as narrow as it can be
/// without a further line.
class EvenText extends StatelessWidget {
  const EvenText(
    this.text, {
    super.key,
    required this.style,
    this.centered = false,
  });

  final String text;
  final TextStyle style;
  final bool centered;

  static double _narrow(TextPainter painter, double room) {
    painter.layout(maxWidth: room);
    final height = painter.height;
    var least = painter.minIntrinsicWidth.ceilToDouble();
    if (painter.computeLineMetrics().length < 2 || least >= room) return room;
    var most = room;
    while (most - least > 2) {
      final width = (least + most) / 2;
      painter.layout(maxWidth: width);
      if (painter.height > height) {
        least = width;
      } else {
        most = width;
      }
    }
    return most.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      final width = _narrow(painter, box.maxWidth);
      painter.dispose();
      return Align(
        alignment: centered
            ? Alignment.topCenter
            : AlignmentDirectional.topStart,
        heightFactor: 1,
        child: SizedBox(
          width: math.min(width, box.maxWidth),
          child: Text(
            text,
            textAlign: centered ? TextAlign.center : null,
            style: style,
          ),
        ),
      );
    },
  );
}

/// The hour that the marks stand in, and its sky and light: those of the
/// header, or an early afternoon for whoever has turned that off. Without
/// [clouds] only the light is that of the weather.
({DateTime hour, LandscapeLook look}) markLight(
  BuildContext context, {
  bool clouds = true,
}) {
  final now = ClockScope.now(context);
  final scope = RidgeSkyScope.maybeOf(context);
  final free = scope?.campusLight ?? true;
  final hour = free ? now : DateTime.utc(now.year, now.month, now.day, 13);
  return (
    hour: hour,
    look: LandscapeLook(
      sky: (free ? CampusSky.at(hour) : CampusSky.brand)
          .forAppearance(Theme.of(context).brightness)
          .forWeather(scope?.weather),
      light: lightFromTheRight(hour, scope?.weather),
      canvas: context.rc.surface,
      weather: clouds ? scope?.weather : null,
    ),
  );
}

/// The one big answer over the marks: "72%" with "so far" beside it, and under
/// it what that is about.
@immutable
class MarkAnswer {
  const MarkAnswer({
    this.over = '',
    this.figure,
    this.word = '',
    this.name = '',
    this.air = 0,
  });

  /// A small line above, such as "New mark".
  final String over;

  /// Null while there is no number to say.
  final String? figure;

  /// Beside the figure, or in its place.
  final String word;

  /// A line of its own.
  final String name;

  /// Between the lines.
  final double air;

  String get heard => [
    if (over.isNotEmpty) over,
    if (name.isNotEmpty) name,
    ?figure,
    if (word.isNotEmpty) word,
  ].join(', ');

  static TextStyle _figure(BuildContext context) => context.type.figure(56);

  /// A little smaller under very large text, so that "83.4%" stays on one line.
  static TextStyle _figureIn(BuildContext context, String figure, double room) {
    final style = _figure(context);
    final width = measureText(context, figure, style).width;
    return width <= room
        ? style
        : context.type.figure((56 * room / width).floorToDouble());
  }

  TextStyle _word(BuildContext context) =>
      figure == null ? context.type.title : context.type.heading;

  /// The room it takes when it may be [room] wide.
  Size measure(BuildContext context, double room) {
    final word = this.word.isEmpty
        ? Size.zero
        : measureText(
            context,
            figure == null ? this.word : '\u2002${this.word}',
            _word(context),
            figure == null ? room : double.infinity,
          );
    final number = figure == null
        ? Size.zero
        : measureText(context, figure!, _figure(context));
    Size line(String text, TextStyle style) =>
        text.isEmpty ? Size.zero : measureText(context, text, style, room);
    final over = line(this.over, context.type.micro);
    final name = line(this.name, context.type.lead);
    return Size(
      [number.width + word.width, over.width, name.width].reduce(math.max),
      over.height +
          math.max(number.height, word.height) +
          name.height +
          (over.isEmpty ? 0 : air) +
          (name.isEmpty ? 0 : air),
    );
  }
}

/// [MarkAnswer] in words. It changes in place when another mark comes forward.
class MarkAnswerWords extends StatelessWidget {
  const MarkAnswerWords(this.answer, {super.key, required this.ink});

  final MarkAnswer answer;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final MarkAnswer(:over, :figure, :word, :name) = answer;
    return Semantics(
      container: true,
      // Heard before the mountain, also where it stands under it.
      sortKey: const OrdinalSortKey(0),
      label: answer.heard,
      excludeSemantics: true,
      child: AnimatedSwitcher(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
        layoutBuilder: (current, before) => Stack(
          alignment: AlignmentDirectional.topStart,
          children: [...before, ?current],
        ),
        child: Column(
          key: ValueKey(answer.heard),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (over.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: answer.air),
                child: Text(
                  over,
                  style: context.type.micro.copyWith(color: ink),
                ),
              ),
            LayoutBuilder(
              builder: (context, box) => Text.rich(
                TextSpan(
                  children: [
                    if (figure != null)
                      TextSpan(
                        text: figure,
                        style: MarkAnswer._figureIn(
                          context,
                          figure,
                          box.maxWidth,
                        ).copyWith(color: ink),
                      ),
                    if (word.isNotEmpty)
                      TextSpan(
                        // Under very large text it goes to a line of its own, whole.
                        text: figure == null
                            ? word
                            : '\u2002${word.replaceAll(' ', '\u00A0')}',
                        style: answer._word(context).copyWith(color: ink),
                      ),
                  ],
                ),
              ),
            ),
            if (name.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: answer.air),
                child: EvenText(
                  name,
                  style: context.type.lead.copyWith(color: ink),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
