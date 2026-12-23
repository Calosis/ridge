import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import '../../theme/ridge_theme.dart';

/// The day on screen, and the movement to it from the day before.
///
/// The agenda and the week strip both follow this one value, so the selection
/// glides along the strip while a finger moves the day.
class DayTravel extends ChangeNotifier {
  DayTravel(TickerProvider vsync, this._day)
    : _offset = AnimationController.unbounded(vsync: vsync) {
    _offset.addListener(notifyListeners);
  }

  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 240,
  );
  static final _epoch = DateTime.utc(2000);

  static double number(DateTime day) =>
      day.difference(_epoch).inDays.toDouble();

  /// How many days one page holds: 1, or 7 where the whole week is on show.
  int stride = 1;

  /// The first day of the page that [day] is on.
  DateTime pageOf(DateTime day) =>
      stride == 1 ? day : day.subtract(Duration(days: day.weekday - 1));

  final AnimationController _offset;
  DateTime _day;
  DateTime? _other;

  DateTime get day => _day;

  /// The day sliding in or out next to [day]. Null at rest.
  DateTime? get other => _other;

  /// Where [day] sits, in page widths. Positive while it is still to the right.
  double get offset => _offset.value;

  /// Where the selection sits on the week strip, as a day number. A jump of a
  /// week or more moves with the strip's own page instead of flying across it.
  double get selection {
    final at = number(_day);
    if (_other == null) return at;

    final distance = number(_other!) - at;
    return distance.abs() >= 7 ? at : at + distance * offset.abs();
  }

  /// Slides to the page with [day]. Later days arrive from the right.
  void show(DateTime day, {required bool animate}) {
    if (day == _day) return;

    final from = _day;
    _day = day;
    if (!animate || pageOf(from) == pageOf(day)) {
      _other = null;
      _offset
        ..stop()
        ..value = 0;
      return;
    }
    _other = from;
    _offset.value = day.isAfter(from) ? 1 : -1;
    _offset
        .animateTo(
          0,
          duration: RidgeMotion.emphasized,
          curve: RidgeMotion.enter,
        )
        .then((_) => _arrive());
  }

  void grab() => _offset.stop();

  /// Moves by a fraction of the page width, with the finger.
  void drag(double fraction) {
    final next = (offset + fraction).clamp(-1.0, 1.0);
    _other = next == 0
        ? null
        : _day.add(Duration(days: next < 0 ? stride : -stride));
    _offset.value = next;
  }

  /// Lets go at [velocity] page widths per second. Returns the day it lands on.
  DateTime release(double velocity) {
    final other = _other;
    final flicked = velocity.abs() > .7;
    final onward =
        other != null &&
        (flicked ? velocity.sign == offset.sign : offset.abs() > .4);
    if (onward) {
      _other = _day;
      _day = other;
      _offset.value = offset - offset.sign;
    }
    _offset
        .animateWith(
          SpringSimulation(
            _spring,
            offset,
            0,
            velocity,
            tolerance: const Tolerance(distance: .001, velocity: .02),
          ),
        )
        .then((_) => _arrive());
    return _day;
  }

  void _arrive() {
    _other = null;
    _offset.value = 0;
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }
}
