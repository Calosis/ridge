import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/jammie_bus.dart';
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
        ? TileWords(jammie.title, detail: jammie.detail, leads: true)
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
              style: context.type.figure(28, tabular: true),
            ),
            // "in 12 min" moves to the next line as a whole.
            TextSpan(
              text: '  ${jammie.when.replaceAll(' ', '\u00A0')}',
              style: context.type.lead,
            ),
          ],
        ),
      ),
      const SizedBox(height: TileFrame.beside),
      TileWords(jammie.title, detail: jammie.detail),
    ],
  );
}

class _JammieScene extends StatelessWidget {
  const _JammieScene(this.jammie, this.light);

  final JammieToday jammie;
  final SceneLight light;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TileScene(
      height: JammieRoad.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: JammieRoadPainter(light, jammie.scene)),
          ),
          LayoutBuilder(
            builder: (context, box) => _Bus(jammie, light, width: box.maxWidth),
          ),
          RepaintBoundary(
            child: CustomPaint(painter: JammieNearPainter(light)),
          ),
        ],
      ),
    ),
  );
}

/// The bus that goes with the published time. It rolls in when the tile comes
/// into view, and a little closer with every minute. When its time is over
/// while the tile is open, it drives off, and the next one comes after it.
class _Bus extends StatefulWidget {
  const _Bus(this.jammie, this.light, {required this.width});

  final JammieToday jammie;
  final SceneLight light;

  /// Of the road.
  final double width;

  @override
  State<_Bus> createState() => _BusState();
}

class _BusState extends State<_Bus> with SingleTickerProviderStateMixin {
  late final _leaves =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2400),
      )..addStatusListener((status) {
        if (status.isCompleted) setState(() {});
      });

  /// How far it still rolls when the tile comes into view.
  static const _arrival = 64.0;
  static const _length = JammieBusArt.length * JammieRoad.scale;

  @override
  void didUpdateWidget(_Bus old) {
    super.didUpdateWidget(old);
    final last = old.jammie, next = widget.jammie;
    // The next one at the same stop, and the last one was due. Anything else is
    // another stop, or a phone that was put away for a while.
    if (last.at != next.at &&
        last.name == next.name &&
        (last.minutes ?? 9) <= 1 &&
        !context.reduceMotion) {
      _leaves.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _leaves.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _Bus(:jammie, :light, :width) = widget;
    if (_leaves.isAnimating) {
      final stop = JammieRoad.front(0, width);
      return RepaintBoundary(
        child: AnimatedBuilder(
          animation: _leaves,
          builder: (context, _) => CustomPaint(
            painter: JammieBusPainter(
              light,
              front:
                  stop +
                  (width + _length - stop) *
                      Curves.easeInCubic.transform(_leaves.value),
            ),
          ),
        ),
      );
    }
    final minutes = jammie.minutes;
    if (jammie.scene == JammieStopState.coming && minutes != null) {
      // Another bus arrives anew.
      return TileDrawing(
        key: ValueKey(jammie.at),
        duration: const Duration(milliseconds: 1600),
        curve: Curves.easeOutCubic,
        builder: (context, arrived) => TweenAnimationBuilder(
          tween: Tween(end: JammieRoad.front(minutes, width)),
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.sky,
          curve: Curves.easeInOutCubic,
          builder: (context, front, _) => CustomPaint(
            painter: JammieBusPainter(
              light,
              front: front - _arrival * (1 - arrived),
            ),
          ),
        ),
      );
    }
    if (jammie.scene != JammieStopState.parked) return const SizedBox.shrink();
    return RepaintBoundary(
      child: CustomPaint(
        painter: JammieBusPainter(
          light,
          front: JammieRoad.bay(width),
          inService: false,
        ),
      ),
    );
  }
}
