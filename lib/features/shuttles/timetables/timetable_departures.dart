import 'package:material_ui/material_ui.dart';

import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../theme/ridge_theme.dart';

class NextShuttleDeparture extends StatelessWidget {
  const NextShuttleDeparture({
    super.key,
    required this.departure,
    required this.now,
    required this.today,
    required this.route,
    required this.onCopy,
  });

  final ShuttleDeparture departure;
  final DateTime now;
  final bool today;
  final ShuttleRoute route;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final minutes = (departure.at.difference(now).inSeconds / 60).ceil();
    final wait = !today
        ? 'Scheduled'
        : minutes <= 0
        ? 'Due now'
        : minutes < 60
        ? 'In $minutes min'
        : 'In ${minutes ~/ 60}h ${minutes % 60}m';
    final arrive = departure.at.subtract(const Duration(minutes: 10));
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: RidgeColors.peakNavy,
        borderRadius: BorderRadius.circular(24),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(fontFamily: 'Geist', color: RidgeColors.cream),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 14,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.directions_bus_outlined,
                      size: 19,
                      color: Color(0xFFC6DECF),
                    ),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Next scheduled',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  wait,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFC6DECF),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              children: [
                Text(
                  departure.time,
                  style: RidgeType.mono(
                    size: 52,
                    color: RidgeColors.cream,
                  ).copyWith(height: 1.1, letterSpacing: -2),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    'SAST',
                    style: TextStyle(fontSize: 12, color: Color(0xFFC5CFD9)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'From ${shuttleStopName(departure.stop)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Text(
              departure.pattern,
              style: const TextStyle(
                fontSize: 12,
                height: 1.6,
                color: Color(0xFFC5CFD9),
              ),
            ),
            const SizedBox(height: 18),
            const Divider(color: Color(0xFF35516D), height: 1),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Be at your stop by ${shuttleTime(arrive)}${shuttleDay(arrive) != shuttleDay(departure.at) ? ' the day before' : ''}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFFC6DECF),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: RidgeColors.cream,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: onCopy,
                  icon: const Icon(Icons.copy_outlined, size: 15),
                  label: const Text('Copy trip'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ShuttleDepartureRow extends StatelessWidget {
  const ShuttleDepartureRow({
    super.key,
    required this.departure,
    required this.past,
    required this.highlighted,
    required this.onTap,
  });

  final ShuttleDeparture departure;
  final bool past;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
    leading: Text(
      departure.time,
      style: RidgeType.mono(
        size: 20,
        color: past ? context.rc.ink3 : context.rc.ink,
      ),
    ),
    title: Text(
      highlighted
          ? 'Next scheduled departure'
          : past
          ? 'Earlier departure'
          : 'Scheduled departure',
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: highlighted ? FontWeight.w600 : FontWeight.w400,
        color: highlighted ? context.rc.fynbos : context.rc.ink2,
      ),
    ),
    subtitle: Text(
      departure.pattern,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11.5, color: context.rc.ink2),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
    onTap: onTap,
  );
}
