import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../shuttle_components.dart';
import 'journey_directions.dart';

/// From and to, as the two ends of one line.
class JourneyEnds extends StatelessWidget {
  const JourneyEnds({
    super.key,
    required this.origin,
    required this.destination,
    required this.onOrigin,
    required this.onDestination,
    required this.onSwap,
  });

  final JourneyPlace? origin;
  final JourneyPlace? destination;
  final VoidCallback onOrigin;
  final VoidCallback onDestination;

  /// Null until both ends are chosen.
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
    child: Row(
      children: [
        Expanded(
          child: Column(
            children: [
              _End(
                key: const ValueKey('journey-origin'),
                label: 'From',
                place: origin,
                hint: 'Choose where you start',
                starting: true,
                onTap: onOrigin,
              ),
              Padding(
                padding: const EdgeInsets.only(left: _End.rail),
                child: Divider(
                  height: 1,
                  color: context.rc.line.withValues(alpha: .7),
                ),
              ),
              _End(
                key: const ValueKey('journey-destination'),
                label: 'To',
                place: destination,
                hint: 'Building, stop or address',
                starting: false,
                onTap: onDestination,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        RidgeRoundButton(
          icon: PhosphorIconsRegular.arrowsDownUp,
          label: 'Swap start and destination',
          background: context.rc.neutralFill,
          color: onSwap == null ? context.rc.ink3 : context.rc.ink,
          onTap: onSwap,
        ),
      ],
    ),
  );
}

class _End extends StatelessWidget {
  const _End({
    super.key,
    required this.label,
    required this.place,
    required this.hint,
    required this.starting,
    required this.onTap,
  });

  static const rail = 44.0;

  final String label;
  final JourneyPlace? place;
  final String hint;
  final bool starting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final place = this.place;
    return MergeSemantics(
      child: RidgePress(
        onTap: onTap,
        depth: .985,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: rail,
                  child: CustomPaint(
                    painter: _EndPainter(
                      starting: starting,
                      color: c.ink,
                      dots: c.ink3,
                      hole: c.surface,
                      sun: c.sun,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: context.type.micro),
                        const SizedBox(height: 1),
                        Text(
                          place?.name ?? hint,
                          style: place == null
                              ? context.type.body.copyWith(color: c.ink2)
                              : context.type.lead,
                        ),
                        if (place != null && place.stopId == null)
                          Text(
                            place.detail,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.meta,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A ring to leave from, the sun to arrive at, and dots between them.
class _EndPainter extends CustomPainter {
  const _EndPainter({
    required this.starting,
    required this.color,
    required this.dots,
    required this.hole,
    required this.sun,
  });

  final bool starting;
  final Color color;
  final Color dots;
  final Color hole;
  final Color sun;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..color = dots;
    for (var away = 15.0; away < size.height / 2; away += 7) {
      canvas.drawCircle(
        center.translate(0, starting ? away : -away),
        1.5,
        paint,
      );
    }
    if (starting) {
      canvas
        ..drawCircle(center, 7.5, Paint()..color = color)
        ..drawCircle(center, 3.6, Paint()..color = hole);
    } else {
      canvas.drawCircle(center, 7.5, Paint()..color = sun);
    }
  }

  @override
  bool shouldRepaint(covariant _EndPainter old) =>
      old.starting != starting ||
      old.color != color ||
      old.dots != dots ||
      old.hole != hole ||
      old.sun != sun;
}

/// Why there is nothing to show, and the next thing to try.
class JourneyPlannerMessage extends StatelessWidget {
  const JourneyPlannerMessage({
    super.key,
    required this.title,
    required this.message,
    this.icon,
    this.action,
  });

  final IconData? icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: RidgeEmpty(
      compact: true,
      icon: icon,
      title: title,
      message: message,
      action: action,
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
      padding: const EdgeInsets.only(bottom: RidgeSpace.m),
      child: RidgeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: context.type.label),
            for (final stop in [
              for (final id in ids.take(3)) stops.firstWhere((s) => s.id == id),
            ])
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(stop.name, style: context.type.body),
                      ),
                      const SizedBox(width: RidgeSpace.m),
                      Text(
                        '${directDistance(candidates[stop.id]!)}'
                        '${stop.landmark ? ' to a landmark nearby' : ''}',
                        style: context.type.code,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: RidgeSpace.s),
            Text(
              'Distances are in a straight line. Walking is further.',
              style: context.type.meta,
            ),
          ],
        ),
      ),
    );
  }
}

/// A journey at a glance: each bus in its route's pigment and as long as it
/// takes, with dots for the walks and changes.
class JourneyStrip extends StatelessWidget {
  const JourneyStrip({
    super.key,
    required this.journey,
    this.walkBefore = false,
    this.walkAfter = false,
  });

  final ShuttleJourney journey;
  final bool walkBefore;
  final bool walkAfter;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 30,
      child: Row(
        children: [
          if (walkBefore) const _Walk(),
          for (final (index, leg) in journey.legs.indexed) ...[
            if (index > 0)
              SizedBox(
                width: 34,
                height: 30,
                child: CustomPaint(painter: DottedPainter(context.rc.ink3)),
              ),
            Expanded(
              // Without a time to get off it just takes the room there is.
              flex:
                  leg.alight?.at
                      .difference(leg.board.at)
                      .inMinutes
                      .clamp(12, 60) ??
                  12,
              child: _Bus(leg.run.numbers),
            ),
          ],
          if (walkAfter) const _Walk(after: true),
        ],
      ),
    ),
  );
}

class _Bus extends StatelessWidget {
  const _Bus(this.number);

  final String number;

  @override
  Widget build(BuildContext context) {
    final paint = jammiePaint(context, number);
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      alignment: AlignmentDirectional.centerStart,
      decoration: ShapeDecoration(
        color: paint.solid,
        shape: ridgeShape(RidgeRadius.tag),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            Icon(PhosphorIconsFill.bus, size: 15, color: paint.onSolid2),
            const SizedBox(width: 6),
            Text(
              number.replaceAll(' ', ''),
              textScaler: TextScaler.noScaling,
              style: RidgeType.figure(16, color: paint.onSolid),
            ),
          ],
        ),
      ),
    );
  }
}

class _Walk extends StatelessWidget {
  const _Walk({this.after = false});

  final bool after;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final parts = [
      Icon(PhosphorIconsRegular.personSimpleWalk, size: 18, color: c.ink2),
      SizedBox(
        width: 20,
        height: 30,
        child: CustomPaint(painter: DottedPainter(c.ink3)),
      ),
    ];
    return Row(children: after ? parts.reversed.toList() : parts);
  }
}
