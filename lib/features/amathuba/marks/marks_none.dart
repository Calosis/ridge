import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/climb/climb_art.dart';
import '../../../ui/landscape/climb/climb_sky.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import 'mark_scene.dart';

/// A course before its first mark: the whole mountain is still ahead, and the
/// bag stands at the foot of it.
class MarksNone extends StatefulWidget {
  const MarksNone({super.key, required this.enabled, required this.pigment});

  /// Whether the course releases marks on Amathuba at all.
  final bool enabled;
  final Color pigment;

  @override
  State<MarksNone> createState() => _MarksNoneState();
}

class _MarksNoneState extends State<MarksNone> {
  static const _still = AlwaysStoppedAnimation(1.0);
  static const _climb = Climb(
    stretches: [ClimbStretch(share: 100)],
    summit: 78,
  );

  ClimbArt? _art;

  @override
  void dispose() {
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: AspectRatio(
            aspectRatio: 2.1,
            child: LayoutBuilder(builder: _picture),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Semantics(
                header: true,
                child: Text(
                  widget.enabled ? 'No marks yet' : 'No marks on Amathuba',
                  style: context.type.heading,
                ),
              ),
              Text(
                widget.enabled
                    ? 'They show up here when your lecturer releases them.'
                    : 'This course doesn’t share marks there.',
                style: context.type.meta,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _picture(BuildContext context, BoxConstraints box) {
    final (:hour, :look) = markLight(context);
    final layout = ClimbLayout(width: box.maxWidth, high: box.maxHeight * .92);
    if (_art?.shows(_climb, layout, look, widget.pigment) != true) {
      _art?.dispose();
      _art = ClimbArt(_climb, layout, look, widget.pigment);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: ClimbSkyPainter(
              look: look,
              date: hour,
              words: Size.zero,
              until: box.maxWidth * .72,
            ),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: ClimbPainter(
              _art!,
              walk: _still,
              front: _still,
              forward: (_) => 0,
              bag: widget.enabled,
            ),
          ),
        ),
      ],
    );
  }
}

/// The shape of marks that are loading.
class MarksSkeleton extends StatelessWidget {
  const MarksSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: RidgeSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 210,
            width: double.infinity,
            child: CustomPaint(
              painter: _QuietSlope(context.rc.neutralFill),
              child: const Align(
                alignment: AlignmentDirectional.topStart,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 22, 16, 0),
                  child: SkeletonBlock(width: 128, height: 44),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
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
    ),
  );
}

class _QuietSlope extends CustomPainter {
  const _QuietSlope(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const line = [
      (.0, .9), (.14, .84), (.27, .7), (.33, .69), (.45, .55), //
      (.56, .48), (.68, .33), (.75, .34), (.88, .2), (1.0, .36),
    ];
    canvas.drawPath(
      Path()..addPolygon([
        for (final (x, y) in line) Offset(x * size.width, y * size.height),
        Offset(size.width, size.height),
        Offset(0, size.height),
      ], true),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_QuietSlope old) => old.color != color;
}
