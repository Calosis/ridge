import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/portal/student_models.dart';

/// A single SAST clock, independent of the device's timezone.
class CampusClock extends ValueNotifier<DateTime> with WidgetsBindingObserver {
  CampusClock() : super(uctTime(DateTime.now())) {
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) _start();
  }

  Timer? _timer;

  void _start() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => tick());
  }

  void tick() => value = uctTime(DateTime.now());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      tick();
      _start();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class ClockScope extends InheritedNotifier<CampusClock> {
  const ClockScope({
    super.key,
    required CampusClock clock,
    required super.child,
  }) : super(notifier: clock);

  static DateTime now(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ClockScope>()
          ?.notifier
          ?.value ??
      uctTime(DateTime.now());
}

String campusGreeting(DateTime now) => switch (now.hour) {
  < 5 => 'Still up',
  < 12 => 'Good morning',
  < 17 => 'Good afternoon',
  < 21 => 'Good evening',
  _ => 'Good night',
};

const campusMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const campusDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String campusDate(DateTime now) =>
    '${campusDays[now.weekday - 1]}, ${now.day} ${campusMonths[now.month - 1]}';
