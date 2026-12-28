import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_journeys.dart' show shuttleStopId;
import '../../../data/shuttles/shuttle_stops.dart' show shuttlePlaceName;
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../next_jammie.dart';
import '../shuttle_components.dart';

/// One trip, stop by stop, under its time. Touching a stop moves the student
/// there.
class TripStops extends StatefulWidget {
  const TripStops({
    super.key,
    required this.trip,
    required this.paint,
    required this.wait,
    required this.onStop,
    required this.onCopy,
  });

  final JammieTrip trip;
  final RidgePaint paint;

  /// "20 min", until it leaves. Null when that is not today.
  final String? wait;
  final void Function(String stop, {DateTime? at}) onStop;
  final VoidCallback onCopy;

  @override
  State<TripStops> createState() => _TripStopsState();
}

class _TripStopsState extends State<TripStops> {
  /// Whether the stops before the student's own are there too. They only say
  /// where the bus comes from.
  bool before = false;

  String? get _leaves => switch (widget.wait) {
    null => null,
    'Due now' => 'due now',
    final wait => 'in $wait',
  };

  @override
  Widget build(BuildContext context) {
    final TripStops(:trip, :paint, :onStop, :onCopy) = widget;
    final calls = trip.calls;
    final board = trip.boardIndex;
    final timed = {for (final call in calls) call.stopId};
    final section = trip.departure.section;
    final column = trip.departure.column;
    final row = section.rows.firstWhere(
      (row) => row.length > column && row[column].padLeft(5, '0') == trip.time,
    );
    final untimed = {
      for (final index in section.stopColumns)
        if (index >= row.length || !isDeparture(row[index]))
          shuttleStopId(section.headers[index]),
    }.difference(timed).difference(trip.goesOnTo);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TransitLine(
            key: ValueKey((trip.route.id, trip.stopId)),
            paint: paint,
            stops: [
              for (final (index, call) in calls.indexed)
                if (before || index >= board)
                  LineStop(
                    name: call.name,
                    time: call.time,
                    mark: index == board,
                    end: index == calls.length - 1 && trip.goesOnTo.isEmpty,
                    ahead: index >= board,
                    note: index == board
                        ? ['Your stop', ?_leaves].join(', ')
                        : null,
                    tapLabel: '${call.time}, ${call.name}. Board here instead',
                    onTap: index == board
                        ? null
                        : () => onStop(call.stopId, at: call.at),
                  ),
              if (shuttlePlaceName(trip.goesOnTo) case final name?)
                LineStop(
                  name: name,
                  end: true,
                  note: jammieUntimed(trip.goesOnTo, trip.nextRound),
                ),
            ],
          ),
          if (untimed.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
              child: Text(
                'UCT lists no time for '
                '${untimed.map(shuttleStopName).join(', ')} on this trip.',
                style: context.type.meta,
              ),
            ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: RidgeSpace.xl,
            children: [
              RidgeButton(
                label: 'Copy trip',
                icon: PhosphorIconsRegular.copy,
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: onCopy,
              ),
              if (board > 0)
                RidgeButton(
                  label: before ? 'Fewer stops' : 'All stops',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: () => setState(() => before = !before),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
