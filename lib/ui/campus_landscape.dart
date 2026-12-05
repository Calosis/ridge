import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/campus/campus_weather.dart';
import '../theme/ridge_theme.dart';
import 'landscape/campus_landscape_painter.dart';
import 'landscape/campus_sky.dart';

export 'landscape/campus_sky.dart';
export 'landscape/ridge_line.dart';
export 'landscape/ridge_loader.dart';

class CampusLandscape extends StatelessWidget {
  const CampusLandscape({
    super.key,
    required this.date,
    required this.child,
    this.height = 340,
    this.parallax = 0,
    this.campusLight = true,
    this.welcome = false,
    this.pull = 0,
    this.stretch = 0,
    this.weather,
  });

  final DateTime date;
  final Widget child;
  final double height;
  final double parallax;
  final double pull;

  /// Extra sky above the header, filling the space revealed by a pull-down.
  final double stretch;
  final bool campusLight;
  final bool welcome;
  final CampusWeatherKind? weather;

  @override
  Widget build(BuildContext context) {
    final baseSky = campusLight ? CampusSky.at(date) : CampusSky.brand;
    final sky = baseSky
        .forAppearance(Theme.of(context).brightness)
        .forWeather(weather);
    final reduceMotion = context.reduceMotion;
    final sceneDate = campusLight
        ? date
        : DateTime.utc(date.year, date.month, date.day, 13);
    final canvas = context.rc.canvas;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -stretch,
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(
              child: TweenAnimationBuilder<CampusSky>(
                tween: _SkyTween(begin: sky, end: sky),
                duration: reduceMotion ? Duration.zero : RidgeMotion.sky,
                curve: Curves.easeInOut,
                builder: (context, animatedSky, _) {
                  Widget scene(double rise) => CustomPaint(
                    painter: CampusLandscapePainter(
                      sky: animatedSky,
                      weather: weather,
                      date: sceneDate,
                      canvas: canvas,
                      parallax: reduceMotion ? 0 : parallax,
                      rise: rise,
                      pull: pull,
                    ),
                  );

                  if (!welcome || reduceMotion) return scene(1);

                  return TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 2400),
                    curve: Curves.easeOutCubic,
                    builder: (context, rise, _) => scene(rise),
                  );
                },
              ),
            ),
          ),
          if (sky.stars > .02)
            Positioned(
              top: -stretch,
              left: 0,
              right: 0,
              bottom: 0,
              child: _TwinklingStars(opacity: sky.stars),
            ),
          child,
        ],
      ),
    );
  }
}

class _SkyTween extends Tween<CampusSky> {
  _SkyTween({required CampusSky begin, required CampusSky end})
    : super(begin: begin, end: end);

  @override
  CampusSky lerp(double t) => CampusSky.mix(begin!, end!, t);
}

class _TwinklingStars extends StatefulWidget {
  const _TwinklingStars({required this.opacity});

  final double opacity;

  @override
  State<_TwinklingStars> createState() => _TwinklingStarsState();
}

class _TwinklingStarsState extends State<_TwinklingStars> {
  Timer? timer;
  bool bright = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    timer?.cancel();
    if (!context.reduceMotion && TickerMode.valuesOf(context).enabled) {
      timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (mounted) setState(() => bright = !bright);
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(
          begin: .5,
          end: context.reduceMotion
              ? .65
              : bright
              ? 1
              : .35,
        ),
        duration: context.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 1800),
        builder: (context, t, _) =>
            CustomPaint(painter: _StarsPainter(widget.opacity, t)),
      ),
    ),
  );
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter(this.opacity, this.phase);

  final double opacity;
  final double phase;

  @override
  void paint(Canvas c, Size s) {
    const stars = [
      Offset(.08, .12),
      Offset(.18, .30),
      Offset(.27, .09),
      Offset(.36, .22),
      Offset(.44, .06),
      Offset(.52, .34),
      Offset(.61, .14),
      Offset(.7, .27),
      Offset(.78, .08),
      Offset(.86, .2),
      Offset(.93, .33),
      Offset(.13, .44),
      Offset(.66, .4),
    ];
    for (var i = 0; i < stars.length; i++) {
      final alpha = opacity * (i.isEven ? phase : 1 - phase * .6);
      c.drawCircle(
        Offset(stars[i].dx * s.width, stars[i].dy * s.height),
        i % 3 == 0 ? 1.15 : .7,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StarsPainter old) =>
      old.opacity != opacity || old.phase != phase;
}
