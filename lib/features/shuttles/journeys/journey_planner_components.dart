import 'package:material_ui/material_ui.dart';

import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'journey_directions.dart';

class JourneyPlaceField extends StatelessWidget {
  const JourneyPlaceField({
    super.key,
    required this.label,
    required this.place,
    required this.hint,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String hint;
  final JourneyPlace? place;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      child: Row(
        children: [
          Icon(icon, color: context.rc.fynbos, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11.5, color: context.rc.ink2),
                ),
                const SizedBox(height: 5),
                Text(
                  place?.name ?? hint,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: place == null
                        ? FontWeight.w400
                        : FontWeight.w600,
                    color: place == null ? context.rc.ink2 : context.rc.ink,
                  ),
                ),
                if (place != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      place!.detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: context.rc.ink2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: context.rc.ink2, size: 19),
        ],
      ),
    ),
  );
}

class JourneyPlannerMessage extends StatelessWidget {
  const JourneyPlannerMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: context.rc.fynbos, size: 25),
        const SizedBox(height: 14),
        Text(title, style: RidgeType.display(24, color: context.rc.ink)),
        const SizedBox(height: 8),
        Text(
          message,
          style: TextStyle(fontSize: 13, height: 1.6, color: context.rc.ink2),
        ),
        if (action != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: action!),
      ],
    ),
  );
}

class JourneyNearbyNote extends StatelessWidget {
  const JourneyNearbyNote({
    super.key,
    required this.label,
    required this.candidates,
    required this.stops,
  });

  final String label;
  final Map<String, double> candidates;
  final List<JourneyStop> stops;

  @override
  Widget build(BuildContext context) {
    final ids = candidates.keys.toList()
      ..sort((a, b) => candidates[a]!.compareTo(candidates[b]!));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        '$label: ${ids.take(3).map((id) {
          final stop = stops.firstWhere((s) => s.id == id);
          return '${stop.name} (${directDistance(candidates[id]!)}${stop.landmark ? ' to nearby landmark' : ''})';
        }).join(' · ')}. Distances are straight-line; check walking access.',
        style: TextStyle(fontSize: 12, height: 1.6, color: context.rc.ink2),
      ),
    );
  }
}
