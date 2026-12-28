import 'package:material_ui/material_ui.dart';

import '../../../data/amathuba/assignment_deadline.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../today/tiles/tile_frame.dart'
    show TileArrow, TilePicture, TileTouch;
import 'work_picture.dart';

/// The next piece of work: how long there is on the wall over the desk, then
/// what it is and when it has to be in.
class WorkLead extends StatelessWidget {
  const WorkLead({
    super.key,
    required this.course,
    required this.sheet,
    required this.until,
    required this.now,
    required this.title,
    required this.when,
    this.place = '',
    this.facts = const [],
    this.spokenFacts = const [],
    this.framed = true,
    this.selected = false,
    required this.onTap,
  });

  /// See [WorkPicture.course].
  final String? course;
  final WorkSheet sheet;

  /// The moment to count to.
  final DateTime until;

  /// Campus time, as ClockScope gives it.
  final DateTime now;
  final String title;

  /// "Due tomorrow, 23:59".
  final String when;

  /// Which course it is for. Empty inside that course.
  final String place;

  /// What else has to be known, one line each, and the same in words.
  final List<Widget> facts;
  final List<String> spokenFacts;
  final bool framed;

  /// Open beside the list.
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final left = timeLeft(until, now);
    final amount = '${left.value} ${left.unit} left';
    return Semantics(
      container: true,
      selected: selected ? true : null,
      child: TileTouch(
        child: RidgeCard(
          padding: EdgeInsets.zero,
          color: selected ? Color.alphaBlend(c.neutralFill, c.surface) : null,
          onTap: onTap,
          semanticLabel: [
            title,
            when,
            amount,
            if (place.isNotEmpty) place,
            ...spokenFacts,
          ].join('. '),
          child: LayoutBuilder(
            builder: (context, box) {
              // On a phone that lies on its side the picture stands beside.
              if (context.window.short && box.maxWidth > 420) {
                return Row(
                  children: [
                    SizedBox(
                      width: box.maxWidth * .42,
                      height: 176,
                      child: TilePicture(child: _picture(.86)),
                    ),
                    Expanded(child: _words(context, left)),
                  ],
                );
              }
              final scale = WorkPicture.scaleFor(box.maxWidth);
              // The wall is for one short line. Large text stands on paper.
              final onWall = MediaQuery.textScalerOf(context).scale(1) <= 1.05;
              final paint = course == null
                  ? c.paint(RidgeHue.kelp)
                  : c.coursePaint(course!);
              // A little smaller on a small phone, to stay clear of the window.
              final count = _count(
                context,
                left,
                (58 * scale).clamp(46, 58),
                paint.onSolid,
              );
              final size = onWall
                  ? measureWords(context, count, width: box.maxWidth - 40)
                  : Size.zero;
              final words = onWall ? 14 + size.height : 26 * scale;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height:
                        words +
                        (framed ? 62 : 34) * scale +
                        WorkPicture.deskFor(box.maxWidth),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        TilePicture(
                          child: _picture(
                            scale,
                            calm: onWall
                                ? Size(20 + size.width, 14 + size.height)
                                : Size.zero,
                          ),
                        ),
                        if (onWall)
                          Positioned(
                            left: 20,
                            top: 14,
                            child: Text.rich(count),
                          ),
                      ],
                    ),
                  ),
                  _words(context, onWall ? null : left),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _picture(double scale, {Size calm = Size.zero}) => WorkPicture(
    course: course,
    sheet: sheet,
    at: until,
    scale: scale,
    calm: calm,
    framed: framed,
  );

  static TextSpan _count(
    BuildContext context,
    ({int value, String unit}) left,
    double size,
    Color ink,
  ) => TextSpan(
    children: [
      TextSpan(
        text: '${left.value}',
        style: context.type.figure(size).copyWith(color: ink),
      ),
      TextSpan(
        text: ' ${left.unit} left',
        style: context.type.heading.copyWith(color: ink),
      ),
    ],
  );

  /// [left] is only given when it doesn't stand on the wall.
  Widget _words(BuildContext context, ({int value, String unit})? left) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (left != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text.rich(
                        _count(context, left, 38, context.rc.ink),
                      ),
                    ),
                  Text(title, style: context.type.heading),
                  const SizedBox(height: 5),
                  Text(when, style: context.type.lead),
                  if (place.isNotEmpty) Text(place, style: context.type.meta),
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: RidgeSpace.s),
                    ...facts,
                  ],
                ],
              ),
            ),
            const SizedBox(width: RidgeSpace.s),
            const TileArrow(),
          ],
        ),
      );
}

/// Nothing to do is a good place to be: the desk is clear.
class WorkClear extends StatelessWidget {
  const WorkClear({
    super.key,
    this.title,
    this.message,
    this.course,
    this.doors = const [],
  });

  /// Null where the page says it already.
  final String? title;
  final String? message;
  final String? course;

  /// Rows that lead to the same thing elsewhere, such as Amathuba's own page.
  final List<Widget> doors;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: LayoutBuilder(
      builder: (context, box) {
        final scale = WorkPicture.scaleFor(box.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: context.window.short
                  ? 130
                  : WorkPicture.deskFor(box.maxWidth) + 92 * scale,
              child: WorkPicture(
                course: course,
                sheet: WorkSheet.clear,
                scale: context.window.short ? .8 : scale,
              ),
            ),
            if (title case final title?)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.type.heading),
                    if (message case final message?) ...[
                      const SizedBox(height: 4),
                      Text(message, style: context.type.meta),
                    ],
                  ],
                ),
              ),
            for (final door in doors) ...[
              Divider(color: context.rc.line.withValues(alpha: .7)),
              door,
            ],
          ],
        );
      },
    ),
  );
}
