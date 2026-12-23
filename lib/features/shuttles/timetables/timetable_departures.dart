import 'package:material_ui/material_ui.dart';

import '../../../data/shuttles/shuttle_departures.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../next_jammie.dart';

/// Every departure from one stop on one day, set out like the poster at a bus
/// stop: the hour, then its minutes.
///
/// Gone hours fold away, the next bus is in the sun, and touching a minute
/// shows that trip.
class HourPoster extends StatefulWidget {
  const HourPoster({
    super.key,
    required this.trips,
    required this.paint,
    required this.onSelect,
    this.now,
    this.next,
    this.selected,
  });

  final List<JammieTrip> trips;
  final RidgePaint paint;

  /// Set only when the poster shows today.
  final DateTime? now;

  /// Null outside the published dates: nothing there is a promise.
  final JammieTrip? next;
  final JammieTrip? selected;
  final ValueChanged<JammieTrip> onSelect;

  @override
  State<HourPoster> createState() => _HourPosterState();
}

class _HourPosterState extends State<HourPoster> {
  bool earlier = false;

  bool _gone(JammieTrip trip) =>
      widget.now != null && trip.at.isBefore(shuttleMinute(widget.now!));

  @override
  Widget build(BuildContext context) {
    final hours = <int, List<JammieTrip>>{};
    for (final trip in widget.trips) {
      (hours[trip.at.hour] ??= []).add(trip);
    }
    final gone = {
      for (final entry in hours.entries)
        if (entry.value.every(_gone)) entry.key,
    };
    final folds = gone.isNotEmpty;
    final shown = [
      for (final hour in hours.keys)
        if (earlier || !gone.contains(hour)) hour,
    ];
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: RidgeResize(
        child: Column(
          children: [
            if (folds)
              RidgePress(
                onTap: () => setState(() => earlier = !earlier),
                depth: .985,
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      earlier ? 'Hide earlier times' : 'Show earlier times',
                      style: context.type.label.copyWith(
                        color: context.rc.link,
                      ),
                    ),
                  ),
                ),
              ),
            for (final (index, hour) in shown.indexed) ...[
              if (index > 0 || folds)
                Divider(
                  indent: RidgeSpace.l,
                  endIndent: RidgeSpace.l,
                  color: context.rc.line.withValues(alpha: .7),
                ),
              _hour(context, hour, hours[hour]!, gone.contains(hour)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hour(
    BuildContext context,
    int hour,
    List<JammieTrip> trips,
    bool gone,
  ) {
    final c = context.rc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 10, 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(42),
            height: 44,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ExcludeSemantics(
                child: Text(
                  '$hour'.padLeft(2, '0'),
                  style: RidgeType.figure(
                    21,
                    color: gone ? c.ink3 : widget.paint.tone,
                    tabular: true,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              children: [for (final trip in trips) _minute(context, trip)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _minute(BuildContext context, JammieTrip trip) {
    final c = context.rc;
    final gone = _gone(trip);
    final next = identical(trip, widget.next);
    final selected = identical(trip, widget.selected);
    final face = Padding(
      padding: const EdgeInsets.all(3),
      child: AnimatedContainer(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: ShapeDecoration(
          color: next
              ? c.sun
              : widget.paint.wash.withValues(alpha: selected ? 1 : 0),
          shape: ridgeShape(
            RidgeRadius.tile,
            side: selected
                ? BorderSide(color: widget.paint.tone, width: 2)
                : BorderSide.none,
          ),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            '${trip.at.minute}'.padLeft(2, '0'),
            style: RidgeType.figure(
              18,
              color: next
                  ? c.onSun
                  : gone
                  ? c.ink3
                  : c.ink,
              tabular: true,
            ),
          ),
        ),
      ),
    );
    final label = [
      trip.time,
      if (next) 'next bus',
      if (gone) 'earlier today',
    ].join(', ');
    if (gone) {
      return Semantics(
        container: true,
        label: label,
        excludeSemantics: true,
        child: face,
      );
    }
    return Semantics(
      container: true,
      selected: selected,
      child: RidgePress(
        label: label,
        haptic: true,
        onTap: () => widget.onSelect(trip),
        child: face,
      ),
    );
  }
}
