import 'dart:async';

import 'package:flutter/widgets.dart';

/// Slow time for the clouds, the stars and the cable car.
///
/// It ticks a few times a second instead of running with the display: nothing
/// up there moves more than a fraction of a pixel per tick, and between ticks
/// the screen can rest. (Tests that wait for the app to settle rely on that.)
/// All landscapes share one timer, which only runs while something listens and
/// Ridge is on the screen.
class LandscapeClock extends ChangeNotifier {
  LandscapeClock._() : _still = null;

  /// A clock that stands still, for looking at one moment.
  LandscapeClock.at(double seconds) : _still = seconds;

  static final instance = LandscapeClock._();
  static const _tick = Duration(milliseconds: 200);

  final double? _still;
  Timer? _timer;
  int _ticks = 0;

  /// Kept for good: others rest at the same moment, and a listener that goes
  /// while the news goes round is still told.
  AppLifecycleListener? _app;
  bool _shown = true;

  /// Seconds since the first landscape came to life.
  double get seconds => _still ?? _ticks * _tick.inMilliseconds / 1000;

  @visibleForTesting
  bool get runs => _timer != null;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_still != null) return;
    if (_app == null) {
      _shown = switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.inactive || AppLifecycleState.resumed => true,
        _ => false,
      };
      _app = AppLifecycleListener(
        onShow: () => _show(true),
        onHide: () => _show(false),
      );
    }
    _update();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _update();
  }

  void _show(bool shown) {
    _shown = shown;
    _update();
  }

  void _update() {
    if (_shown && hasListeners && _still == null) {
      _timer ??= Timer.periodic(_tick, (_) {
        _ticks++;
        notifyListeners();
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }
}
