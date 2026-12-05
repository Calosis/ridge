import 'package:material_ui/material_ui.dart';

import '../data/campus/campus_weather.dart';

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
              ? 'Weather unavailable. Tap to retry.'
              : 'Loading weather'
        : 'Upper Campus, $temperature degrees Celsius'
              '${reading.kind == null ? '' : ', ${reading.kind!.description}'}'
              ', updated ${observed!.hour.toString().padLeft(2, '0')}:'
              '${observed.minute.toString().padLeft(2, '0')} SAST'
              '${controller.failed ? '. Last available reading' : ''}';
    return Semantics(
      label: details,
      excludeSemantics: true,
      child: Tooltip(
        message: details,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: controller.failed && !controller.busy
              ? controller.refresh
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              temperature == null ? '—°' : '$temperature°C',
              style: TextStyle(
                color: color,
                fontSize: 25,
                height: 1.1,
                fontWeight: FontWeight.w500,
                letterSpacing: -.8,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
