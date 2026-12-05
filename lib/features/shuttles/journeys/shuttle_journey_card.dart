import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/common.dart';
import 'journey_directions.dart';

class ShuttleJourneyCard extends StatelessWidget {
  const ShuttleJourneyCard({
    super.key,
    required this.journey,
    required this.stops,
    required this.origin,
    required this.destination,
    required this.now,
  });

  final ShuttleJourney journey;
  final List<JourneyStop> stops;
  final JourneyPlace origin;
  final JourneyPlace destination;
  final DateTime now;

  JourneyStop? stop(String id) => stops.where((s) => s.id == id).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final first = journey.legs.first, last = journey.legs.last;
    final boarding = stop(first.board.stop), alighting = stop(last.alight.stop);
    final duration = journey.arrival.difference(journey.departure).inMinutes;
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          key: ValueKey(journey.signature),
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          title: Text(
            '${shuttleTime(journey.departure)} → ${shuttleTime(journey.arrival)}',
            style: RidgeType.mono(size: 21, color: context.rc.ink),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${journey.changes == 0 ? 'Direct' : '1 change'} · $duration min between stops\n${shuttleStopName(first.board.stop)} → ${shuttleStopName(last.alight.stop)}',
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: context.rc.ink2,
              ),
            ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(height: 24),
            Text(
              'Route ${journey.legs.map((l) => l.run.route.number).join(' → ')} · ${shortDate(journey.departure)} · SAST',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                color: context.rc.fynbos,
              ),
            ),
            const SizedBox(height: 14),
            if (boarding?.point != null &&
                origin.stopId == null &&
                origin.point != null)
              TextButton.icon(
                onPressed: () => openLink(
                  context,
                  walkingUrl(origin.point!, boarding!.point!),
                ),
                icon: const Icon(Icons.directions_walk_rounded, size: 17),
                label: const Text('Walk to the boarding area'),
              ),
            if (boarding?.locationNote != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  boarding!.locationNote!,
                  style: TextStyle(
                    color: context.rc.ink2,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            for (final (index, leg) in journey.legs.indexed) ...[
              if (index > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Change at ${shuttleStopName(leg.board.stop)} · ${leg.board.at.difference(journey.legs[index - 1].alight.at).inMinutes} min between buses',
                    style: TextStyle(
                      color: context.rc.fynbos,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                ),
              Text(
                'Take route ${leg.run.route.number} · ${leg.run.route.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              _JourneyStep(
                icon: Icons.directions_bus_outlined,
                title: 'Board at ${shuttleStopName(leg.board.stop)}',
                time: shuttleTime(leg.board.at),
              ),
              _JourneyStep(
                icon: Icons.place_outlined,
                title: 'Get off at ${shuttleStopName(leg.alight.stop)}',
                time:
                    '${shuttleTime(leg.alight.at)}${shuttleDay(leg.alight.at) != shuttleDay(journey.departure) ? ' next day' : ''}',
              ),
              Text(
                'Via ${leg.run.calls.sublist(leg.boardIndex, leg.alightIndex + 1).map((c) => shuttleStopName(c.stop)).join(' → ')}',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: context.rc.ink2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${shuttleFreshness(leg.run.route.checkedAt, now)} · ${leg.run.table.label}',
                style: TextStyle(fontSize: 11.5, color: context.rc.ink2),
              ),
              if (leg.run.route.notice.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    leg.run.route.notice,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: context.rc.ink2,
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: () => openLink(context, leg.run.route.sourceUrl),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: Text('Route ${leg.run.route.number} timetable'),
              ),
            ],
            if (destination.stopId == null &&
                alighting?.point != null &&
                destination.point != null) ...[
              const Divider(height: 24),
              Text(
                'Continue to ${destination.name}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${directDistance(alighting!.point!.distanceTo(destination.point!))} straight-line distance${alighting.landmark ? ' from a nearby landmark' : ' from the mapped stop'}. Check the walking route; this is not a walking-time estimate.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: context.rc.ink2,
                ),
              ),
              if (alighting.locationNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    alighting.locationNote!,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.rc.ink2,
                      height: 1.5,
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: () => openLink(
                  context,
                  walkingUrl(alighting.point!, destination.point!),
                ),
                icon: const Icon(Icons.directions_walk_rounded, size: 17),
                label: const Text('Walking directions to destination'),
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final lines = [
                  'Jammie trip: ${origin.name} → ${destination.name}',
                  '${shortDate(journey.departure)} · SAST',
                  for (final leg in journey.legs)
                    'Route ${leg.run.route.number}: ${shuttleStopName(leg.board.stop)} ${shuttleTime(leg.board.at)} → ${shuttleStopName(leg.alight.stop)} ${shortDate(leg.alight.at)} ${shuttleTime(leg.alight.at)}',
                  'Published schedule. Allow time to walk and board.',
                  ...journey.legs.map((l) => l.run.route.sourceUrl).toSet(),
                ];
                await Clipboard.setData(ClipboardData(text: lines.join('\n')));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Journey copied.')),
                  );
                }
              },
              icon: const Icon(Icons.copy_outlined, size: 17),
              label: const Text('Copy journey'),
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneyStep extends StatelessWidget {
  const _JourneyStep({
    required this.icon,
    required this.title,
    required this.time,
  });

  final IconData icon;
  final String title;
  final String time;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: context.rc.fynbos),
        const SizedBox(width: 10),
        Expanded(
          child: Text(title, style: const TextStyle(fontSize: 13, height: 1.5)),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            time,
            textAlign: TextAlign.end,
            style: RidgeType.mono(size: 13, color: context.rc.ink),
          ),
        ),
      ],
    ),
  );
}
