import 'dart:math' as math;

const _degrees = math.pi / 180;
const _latitude = -33.957 * _degrees;

/// The sun's declination in radians and the hour of solar noon, in SAST.
({double declination, double noon}) _solar(DateTime date) {
  final n = date.difference(DateTime.utc(date.year)).inDays + 1;
  final gamma = 2 * math.pi / 365 * (n - 1);
  final eq =
      229.18 *
      (.000075 +
          .001868 * math.cos(gamma) -
          .032077 * math.sin(gamma) -
          .014615 * math.cos(2 * gamma) -
          .040849 * math.sin(2 * gamma));
  final dec =
      .006918 -
      .399912 * math.cos(gamma) +
      .070257 * math.sin(gamma) -
      .006758 * math.cos(2 * gamma) +
      .000907 * math.sin(2 * gamma) -
      .002697 * math.cos(3 * gamma) +
      .00148 * math.sin(3 * gamma);
  return (declination: dec, noon: (720 - 4 * 18.46 - eq + 120) / 60);
}

/// Locally calculated solar times for Cape Town. No location permission needed.
({double rise, double set}) capeTownSun(DateTime date) {
  final (:declination, :noon) = _solar(date);
  final ha =
      math.acos(
        (math.cos(90.833 * _degrees) /
                    (math.cos(_latitude) * math.cos(declination)) -
                math.tan(_latitude) * math.tan(declination))
            .clamp(-1.0, 1.0),
      ) /
      _degrees;
  return (rise: noon - ha / 15, set: noon + ha / 15);
}

/// Where the sun stands over Cape Town: a compass bearing and an altitude, both
/// in degrees. In the southern hemisphere it passes through the north.
({double bearing, double altitude}) capeTownSunPosition(DateTime date) {
  final (:declination, :noon) = _solar(date);
  final hour = date.hour + date.minute / 60;
  final angle = (hour - noon) * 15 * _degrees;
  final up =
      math.sin(_latitude) * math.sin(declination) +
      math.cos(_latitude) * math.cos(declination) * math.cos(angle);
  final east = -math.cos(declination) * math.sin(angle);
  final north =
      math.cos(_latitude) * math.sin(declination) -
      math.sin(_latitude) * math.cos(declination) * math.cos(angle);
  return (
    bearing: math.atan2(east, north) / _degrees % 360,
    altitude: math.asin(up.clamp(-1.0, 1.0)) / _degrees,
  );
}

/// The moon's age as a fraction of its cycle: 0 is new and .5 is full.
double moonPhase(DateTime date) {
  final days =
      date.difference(DateTime.utc(2000, 1, 6, 20, 14)).inMinutes / 1440;
  return days / 29.530588853 % 1;
}
