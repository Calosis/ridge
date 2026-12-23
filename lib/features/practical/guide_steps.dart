import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_shapes.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'guide_blocks.dart';
import 'guide_text.dart';

/// How far a student has come in the steps of one open guide. Belongs to the
/// page, so scrolling a step out of view does not forget it.
class GuideProgress {
  final _done = <String, int>{};

  int operator [](String steps) => _done[steps] ?? 0;
  void operator []=(String steps, int done) => _done[steps] = done;
}

/// Steps as a trail with a station each. The present one stands out, explains
/// itself and has the way on. The others say what to do, and any can be tapped.
class GuideSteps extends StatefulWidget {
  const GuideSteps(
    this.steps, {
    super.key,
    required this.store,
    required this.paint,
    required this.name,
    this.progress,
  });

  final LiveList steps;
  final CampusStore store;
  final RidgePaint paint;

  /// Tells these steps from others on the same page.
  final String name;
  final GuideProgress? progress;

  @override
  State<GuideSteps> createState() => _GuideStepsState();
}

class _GuideStepsState extends State<GuideSteps> {
  final _own = GuideProgress();

  GuideProgress get _progress => widget.progress ?? _own;
  String get _key => '${widget.name}/${widget.steps.items.length}';

  void _go(int done) => setState(() => _progress[_key] = done);

  @override
  Widget build(BuildContext context) {
    final items = widget.steps.items;
    final done = _progress[_key].clamp(0, items.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Trail(done: done, of: items.length, paint: widget.paint),
        const SizedBox(height: RidgeSpace.s),
        for (final (index, item) in items.indexed)
          _Station(
            item,
            number: index + 1,
            of: items.length,
            done: done,
            store: widget.store,
            paint: widget.paint,
            onGo: _go,
          ),
        if (done == items.length)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RidgeButton(
              label: 'Start again',
              icon: PhosphorIconsRegular.arrowCounterClockwise,
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: () => _go(0),
            ),
          ),
      ],
    );
  }
}

/// How much is done and how much is left, before reading any of it.
class _Trail extends StatelessWidget {
  const _Trail({required this.done, required this.of, required this.paint});

  final int done;
  final int of;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      children: [
        Text(
          done == of ? 'All $of done' : 'Step ${done + 1} of $of',
          style: context.type.micro,
        ),
        const SizedBox(width: RidgeSpace.m),
        Expanded(
          child: Row(
            children: [
              for (var step = 0; step < of; step++)
                Expanded(
                  child: AnimatedContainer(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.standard,
                    height: 4,
                    margin: EdgeInsets.only(left: step == 0 ? 0 : 3),
                    decoration: ShapeDecoration(
                      color: step < done ? paint.tone : context.rc.line,
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Station extends StatelessWidget {
  const _Station(
    this.item, {
    required this.number,
    required this.of,
    required this.done,
    required this.store,
    required this.paint,
    required this.onGo,
  });

  final LiveItem item;
  final int number;
  final int of;

  /// How many steps are done.
  final int done;
  final CampusStore store;
  final RidgePaint paint;
  final ValueChanged<int> onGo;

  /// The column with the numbers is a full tap target wide.
  static const _rail = 44.0;

  bool get _past => number <= done;
  bool get _now => number == done + 1;
  bool get _last => number == of;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      if (!_last)
        Positioned(
          left: _rail / 2 - 1 - 6,
          top: _rail / 2,
          bottom: -_rail / 2,
          width: 2,
          child: ColoredBox(color: _past ? paint.tone : context.rc.line),
        ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The numbers line up with the text above them.
          Transform.translate(
            offset: const Offset(-6, 0),
            child: _number(context),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _now ? null : () => onGo(number - 1),
              child: _text(context),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _text(BuildContext context) {
    final sentences = sentenceSpans(item.spans);
    return AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
      curve: RidgeMotion.curve,
      margin: const EdgeInsets.only(bottom: RidgeSpace.xs),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: ShapeDecoration(
        color: _now ? paint.wash : paint.wash.withValues(alpha: 0),
        shape: ridgeShape(RidgeRadius.control),
      ),
      child: RidgeResize(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sentences.isNotEmpty)
              GuideText(
                sentences.first,
                store: store,
                style: context.type.body.copyWith(
                  color: _now ? null : context.rc.ink2,
                ),
              ),
            if (_now) ...[
              for (final sentence in sentences.skip(1))
                Padding(
                  padding: const EdgeInsets.only(top: RidgeSpace.xs),
                  child: GuideText(
                    sentence,
                    store: store,
                    style: context.type.meta,
                  ),
                ),
              if (item.nested case final nested?)
                Padding(
                  padding: const EdgeInsets.only(top: RidgeSpace.s),
                  child: GuideShapes(
                    [shapeOfList(nested, inside: true)],
                    store: store,
                    paint: paint,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.s),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RidgeButton(
                    label: _last ? 'All done' : 'Next step',
                    icon: _last
                        ? PhosphorIconsBold.check
                        : PhosphorIconsBold.arrowDown,
                    small: true,
                    onPressed: () => onGo(number),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _number(BuildContext context) {
    final c = context.rc;
    final state = _past
        ? 'done. Go back to it'
        : _now
        ? 'this is where you are'
        : 'go to it';
    return RidgePress(
      onTap: () => onGo(number - 1),
      label: 'Step $number of $of, $state',
      child: SizedBox.square(
        dimension: _rail,
        child: Center(
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _now ? paint.solid : c.surface,
              border: Border.all(
                color: _now
                    ? paint.solid
                    : _past
                    ? paint.tone
                    : c.ink3,
                width: 1.5,
              ),
            ),
            child: _past
                ? Icon(PhosphorIconsBold.check, size: 14, color: paint.tone)
                : MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: Text(
                      '$number',
                      style: RidgeType.figure(
                        15,
                        color: _now ? paint.onSolid : c.ink2,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
