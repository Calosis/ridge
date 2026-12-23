import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/jammie_scene.dart';
import '../../../ui/landscape/scene_light.dart';
import '../today_jammie.dart';
import 'tile_frame.dart';

/// The next bus from the student's stop, over it the stop itself. The bus is
/// the closer the sooner it leaves: a picture of the published time.
class JammieTile extends StatelessWidget {
  const JammieTile({
    super.key,
    required this.jammie,
    required this.light,
    required this.onTap,
  });

  final JammieToday jammie;
  final SceneLight light;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TileFrame(
    name: jammie.name,
    spoken: jammie.spoken,
    onTap: onTap,
    above: _JammieScene(jammie, light),
    child: jammie.time == null
        ? TileWords(jammie.title, detail: jammie.detail)
        : _NextOne(jammie),
  );
}

/// The time with its day or the wait right beside it, so that neither is ever
/// pushed away by a long destination, which has a line of its own.
class _NextOne extends StatelessWidget {
  const _NextOne(this.jammie);

  final JammieToday jammie;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: jammie.time,
              style: context.type.figure(24, tabular: true),
            ),
            // "in 12 min" moves to the next line as a whole.
            TextSpan(
              text: '  ${jammie.when.replaceAll(' ', '\u00A0')}',
              style: context.type.lead,
            ),
          ],
        ),
      ),
      Text(jammie.title, style: context.type.lead),
      if (jammie.detail.isNotEmpty)
        Text(jammie.detail, style: context.type.meta),
    ],
  );
}

class _JammieScene extends StatelessWidget {
  const _JammieScene(this.jammie, this.light);

  final JammieToday jammie;
  final SceneLight light;

  /// How far it still rolls when the tile comes into view.
  static const _arrival = 64.0;

  @override
  Widget build(BuildContext context) {
    final minutes = jammie.minutes;
    final coming = jammie.scene == JammieStopState.coming && minutes != null;
    return ExcludeSemantics(
      child: SizedBox(
        height: JammieRoad.height,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  painter: JammieRoadPainter(light, jammie.scene),
                ),
              ),
              if (coming)
                // Another bus arrives anew.
                TileDrawing(
                  key: ValueKey(jammie.at),
                  duration: const Duration(milliseconds: 1600),
                  curve: Curves.easeOutCubic,
                  builder: (context, arrived) => TweenAnimationBuilder(
                    tween: Tween(end: JammieRoad.front(minutes, box.maxWidth)),
                    duration: context.reduceMotion
                        ? Duration.zero
                        : RidgeMotion.sky,
                    curve: Curves.easeInOutCubic,
                    builder: (context, front, _) => CustomPaint(
                      painter: JammieBusPainter(
                        light,
                        front: front - _arrival * (1 - arrived),
                      ),
                    ),
                  ),
                )
              else if (jammie.scene == JammieStopState.parked)
                RepaintBoundary(
                  child: CustomPaint(
                    painter: JammieBusPainter(
                      light,
                      front: JammieRoad.bay(box.maxWidth),
                      inService: false,
                    ),
                  ),
                ),
              RepaintBoundary(
                child: CustomPaint(painter: JammieNearPainter(light)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
