import 'package:material_ui/material_ui.dart';

import '../data/campus/campus_weather.dart';
import '../theme/ridge_theme.dart';
import 'landscape/campus_landscape_painter.dart';
import 'landscape/campus_sky.dart';
import 'landscape/landscape_clock.dart';
import 'landscape/landscape_look.dart';
import 'landscape/landscape_view.dart';

export 'landscape/campus_sky.dart';
export 'landscape/landscape_view.dart';
export 'landscape/ridge_line.dart';
export 'landscape/ridge_loader.dart';

/// Table Mountain from across the bay, at this hour and in this weather.
class CampusLandscape extends StatefulWidget {
  const CampusLandscape({
    super.key,
    required this.date,
    required this.child,
    this.height = 340,
    this.parallax = 0,
    this.campusLight = true,
    this.pull = 0,
    this.stretch = 0,
    this.weather,
    this.view = LandscapeView.today,
    this.words = const [],
    this.trees = true,
  });

  final DateTime date;
  final Widget child;
  final double height;

  /// How far the page has scrolled, from 0 to 200.
  final double parallax;

  /// How far a pull to refresh has come, from 0 to 100. Lifts the sun.
  final double pull;

  /// Extra sky above the header, filling the space revealed by a pull-down.
  final double stretch;

  /// Follow the real hour, or keep a fixed navy sky.
  final bool campusLight;

  final CampusWeatherKind? weather;

  /// Which part of the panorama to look at. A change pans across.
  final LandscapeView view;

  /// Where the text and buttons in front of the sky are, measured from the top
  /// left of the unscrolled landscape. The sun, the moon and the stars keep
  /// clear of them. Without any, only the usual place of a greeting is kept
  /// free of stars.
  final List<Rect> words;

  /// Whether trees stand in front. Not where a page draws land of its own.
  final bool trees;

  @override
  State<CampusLandscape> createState() => _CampusLandscapeState();
}

class _CampusLandscapeState extends State<CampusLandscape>
    with TickerProviderStateMixin {
  late final AnimationController _pan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: 1,
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: RidgeMotion.sky,
    value: 1,
  );

  late LandscapeView _fromView = widget.view;
  LandscapeLook? _from;
  LandscapeLook? _look;

  DateTime get _date => widget.campusLight
      ? widget.date
      : DateTime.utc(widget.date.year, widget.date.month, widget.date.day, 13);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateLook();
  }

  @override
  void didUpdateWidget(CampusLandscape old) {
    super.didUpdateWidget(old);
    if (old.view != widget.view) {
      _fromView = LandscapePan(_fromView, old.view, _pan.value).at(0);
      context.reduceMotion ? _pan.value = 1 : _pan.forward(from: 0);
    }
    if (old.date != widget.date ||
        old.weather != widget.weather ||
        old.campusLight != widget.campusLight) {
      _updateLook();
    }
  }

  void _updateLook() {
    final sky =
        (widget.campusLight ? CampusSky.at(widget.date) : CampusSky.brand)
            .forAppearance(Theme.of(context).brightness)
            .forWeather(widget.weather);
    final look = LandscapeLook(
      sky: sky,
      light: MountainLight.at(_date, widget.weather),
      canvas: context.rc.canvas,
      weather: widget.weather,
    );
    final previous = _look;
    if (look == previous) return;
    _look = look;
    // The clock moves the colours by less than anyone can see, so only a real
    // change (the weather, the theme) takes time to blend.
    final visible =
        previous != null &&
        (previous.weather != look.weather ||
            previous.canvas != look.canvas ||
            _distance(previous.sky.mid, sky.mid) > .04);
    if (context.motion(RidgeMotion.sky) == Duration.zero) {
      _from = look;
      _fade.value = 1;
    } else if (visible) {
      _from = LandscapeLook.lerp(_from ?? previous, previous, _fade.value);
      _fade.forward(from: 0);
    } else if (!_fade.isAnimating) {
      _from = look;
    }
  }

  static double _distance(Color a, Color b) =>
      (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();

  @override
  void dispose() {
    _pan.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    final alive = !still && TickerMode.valuesOf(context).enabled;
    final clock = alive ? LandscapeClock.instance : null;
    return SizedBox(
      height: widget.height,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -widget.stretch,
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_pan, _fade]),
                  builder: (context, _) {
                    final scene = LandscapeScene(
                      look: LandscapeLook.lerp(
                        _from ?? _look!,
                        _look!,
                        Curves.easeInOut.transform(_fade.value),
                      ),
                      date: _date,
                      height: widget.height,
                      pan: LandscapePan(_fromView, widget.view, _pan.value),
                      parallax: still ? 0 : widget.parallax,
                      pull: widget.pull,
                      words: widget.words,
                      trees: widget.trees,
                    );
                    // Each layer keeps its own drawing, so a drifting cloud
                    // never repaints the mountain in front of it.
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final painter in [
                          SkyPainter(scene),
                          CloudPainter(scene, clock: clock),
                          MountainPainter(scene),
                          ForegroundPainter(scene, clock: clock),
                        ])
                          RepaintBoundary(child: CustomPaint(painter: painter)),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}
