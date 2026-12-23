import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/campus/campus_weather.dart';
import '../data/portal/student_models.dart' show clockTime;
import '../theme/ridge_theme.dart';
import 'components/ridge_press.dart';
import 'landscape/celestial.dart' show capeTownSun;

/// Whether the sun is up in the middle of the hour of [time], which says more
/// about that hour than its beginning.
bool isLight(DateTime time) {
  final sun = capeTownSun(time);
  final at = time.hour + .5;
  return at > sun.rise && at < sun.set;
}

/// The sky in a word or two. Null when nobody says.
String? skyWords(CampusWeatherKind? kind, DateTime time) =>
    kind?.describe(light: isLight(time));

/// Conditions live in the landscape; the foreground only needs a temperature.
class CampusWeather extends StatelessWidget {
  const CampusWeather({
    super.key,
    required this.controller,
    required this.color,
  });

  final CampusWeatherController controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final reading = controller.reading;
    final temperature = reading?.temperature;
    final observed = reading?.observedAt;
    final details = reading == null
        ? controller.failed
              ? 'No weather right now. Tap to try again.'
              : 'Loading weather'
        : '${controller.campus.title}, $temperature '
              'degrees${reading.kind == null ? '' : ', ${skyWords(reading.kind, observed!)}'}, '
              'updated at '
              '${clockTime(observed!)}${controller.failed ? '. It may have changed since' : ''}';
    final retry = controller.failed && !controller.busy;
    final face = ConstrainedBox(
      constraints: BoxConstraints(minHeight: retry ? 44 : 0),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
          child: temperature != null
              ? Text(
                  '$temperature°C',
                  key: ValueKey(temperature),
                  style: RidgeType.figure(24, color: color),
                )
              : controller.failed
              ? Icon(PhosphorIconsRegular.cloudSlash, size: 22, color: color)
              : const SizedBox.shrink(),
        ),
      ),
    );
    return Tooltip(
      message: details,
      excludeFromSemantics: true,
      child: retry
          ? RidgePress(label: details, onTap: controller.refresh, child: face)
          : Semantics(label: details, excludeSemantics: true, child: face),
    );
  }
}
