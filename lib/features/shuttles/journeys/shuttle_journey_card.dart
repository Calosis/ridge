import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/portal/student_models.dart' show clockTime;
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_journeys.dart';
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../jammie_notes.dart';
import '../next_jammie.dart' show jammieMinutes;
import '../shuttle_components.dart';
import 'journey_directions.dart';
import 'journey_planner_components.dart';

/// One way to get there. Closed, it answers when to leave and how long it
/// takes. Open, it is the trip step by step.
class ShuttleJourneyCard extends StatefulWidget {
  const ShuttleJourneyCard({
    super.key,
    required this.journey,
    required this.onRoute,
    required this.stops,
    required this.origin,
    required this.destination,
    required this.now,
    this.first = false,
  });

  final ShuttleJourney journey;

  /// Opens the timetable of a route, at the departure in the journey.
  final ValueChanged<JourneyLeg> onRoute;
  final List<JourneyStop> stops;
  final JourneyPlace origin;
  final JourneyPlace destination;
  final DateTime now;

  /// The earliest to arrive, so it gets the countdown.
  final bool first;

  @override
  State<ShuttleJourneyCard> createState() => _ShuttleJourneyCardState();
}

class _ShuttleJourneyCardState extends State<ShuttleJourneyCard> {
  bool open = false;

  ShuttleJourney get journey => widget.journey;

  JourneyStop? stop(String id) =>
      widget.stops.where((s) => s.id == id).firstOrNull;

  Future<void> copy() async {
    final lines = [
      'Jammie trip: ${widget.origin.name} → ${widget.destination.name}',
      shortDate(journey.departure),
      for (final leg in journey.legs)
        '${jammieRouteNames(leg.run.routes)}: ${shuttleStopName(leg.board.stop)} ${clockTime(leg.board.at)} → ${leg.to}'
            '${switch (leg.alight) {
              final alight? => ' ${shortDate(alight.at)} ${clockTime(alight.at)}',
              null => ', no arrival time',
            }}',
      'These are UCT’s timetable times. Buses can run late.',
      ...journey.legs.map((l) => l.run.route.sourceUrl).toSet(),
    ];
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (mounted) {
      showRidgeToast(context, 'Trip copied', icon: PhosphorIconsRegular.copy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final still = context.reduceMotion;
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: RidgeResize(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: Semantics(
                container: true,
                expanded: open,
                child: RidgePress(
                  onTap: () => setState(() => open = !open),
                  haptic: true,
                  depth: .985,
                  child: _summary(context, still),
                ),
              ),
            ),
            if (open) ..._steps(context),
          ],
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, bool still) {
    final c = context.rc;
    final board = journey.legs.first.board;
    final arrival = journey.arrival;
    final today = shuttleDay(journey.departure) == shuttleDay(widget.now);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    [journey.departure, ?arrival].map(clockTime).join(' → '),
                    style: context.type.figure(widget.first ? 30 : 23),
                  ),
                ),
              ),
              if (widget.first && today) ...[
                const SizedBox(width: 12),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: JammieWaitTile(
                    jammieWait(jammieMinutes(journey.departure, widget.now)),
                    size: 17,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              AnimatedRotation(
                turns: open ? .5 : 0,
                duration: still ? Duration.zero : RidgeMotion.standard,
                curve: RidgeMotion.curve,
                child: Icon(
                  PhosphorIconsBold.caretDown,
                  size: 15,
                  color: c.ink3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${journey.changes == 0 ? 'Direct' : '1 change'} · '
            '${arrival == null ? 'no arrival time' : '${arrival.difference(journey.departure).inMinutes} min from stop to stop'}',
            style: context.type.meta,
          ),
          const SizedBox(height: 12),
          JourneyStrip(
            journey: journey,
            walkBefore: widget.origin.stopId == null,
            walkAfter: widget.destination.stopId == null,
          ),
          const SizedBox(height: 11),
          Text(
            '${shuttleStopName(board.stop)} to ${journey.legs.last.to}',
            style: context.type.lead,
          ),
          Text(
            [
              if (!today) shortDate(journey.departure),
              jammieBeThere(
                journey.departure,
                widget.now,
                early: JammieAdviceScope.early(context),
              ),
            ].join(' · '),
            style: context.type.meta,
          ),
        ],
      ),
    );
  }

  List<Widget> _steps(BuildContext context) {
    final boarding = stop(journey.legs.first.board.stop);
    final alighting = switch (journey.legs.last.alightStop) {
      final id? => stop(id),
      null => null,
    };
    final walkTo =
        boarding?.point != null &&
        widget.origin.stopId == null &&
        widget.origin.point != null;
    final walkFrom =
        alighting?.point != null &&
        widget.destination.stopId == null &&
        widget.destination.point != null;
    return [
      const JammieRule(),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (walkTo || boarding?.locationNote != null)
              TransitGap(
                child: _Between(
                  title: walkTo ? 'Walk to ${boarding!.name}' : null,
                  detail: boarding?.locationNote,
                  action: walkTo ? 'Walking directions' : null,
                  onAction: walkTo
                      ? () => openLink(
                          context,
                          walkingUrl(widget.origin.point!, boarding!.point!),
                        )
                      : null,
                ),
              ),
            for (final (index, leg) in journey.legs.indexed) ...[
              if (index > 0)
                TransitGap(
                  child: Text(
                    'Change at ${shuttleStopName(leg.board.stop)} · '
                    '${leg.board.at.difference(journey.legs[index - 1].alight!.at).inMinutes} '
                    'min between buses',
                    style: context.type.label.copyWith(color: context.rc.ink2),
                  ),
                ),
              _line(context, leg),
            ],
            if (walkFrom)
              TransitGap(
                child: _Between(
                  title: 'Walk to ${widget.destination.name}',
                  detail: [
                    '${directDistance(alighting!.point!.distanceTo(widget.destination.point!))} '
                        'in a straight line from '
                        '${alighting.landmark ? 'a landmark near the stop' : 'the stop'}. '
                        'Walking is further.',
                    ?alighting.locationNote,
                  ].join('\n'),
                  action: 'Walking directions',
                  onAction: () => openLink(
                    context,
                    walkingUrl(alighting.point!, widget.destination.point!),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            for (final leg in journey.legs) _source(context, leg),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: RidgeButton(
                label: 'Copy trip',
                icon: PhosphorIconsRegular.copy,
                variant: RidgeButtonStyle.tonal,
                expand: true,
                onPressed: copy,
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _line(BuildContext context, JourneyLeg leg) {
    final calls = leg.calls;
    final alight = leg.alight;
    final nextDay =
        alight != null &&
        shuttleDay(alight.at) != shuttleDay(journey.departure);
    return TransitLine(
      paint: jammiePaint(context, leg.run.numbers),
      stops: [
        for (final (index, call) in calls.indexed)
          LineStop(
            name: index == 0
                ? 'Board at ${shuttleStopName(call.stop)}'
                : call == alight
                ? 'Get off at ${shuttleStopName(call.stop)}'
                : shuttleStopName(call.stop),
            time: clockTime(call.at),
            mark: index == 0,
            end: call == alight,
            note: index == 0
                ? [
                    jammieRouteNames(leg.run.routes),
                    if (leg.run.routes.length == 1) leg.run.route.name,
                  ].join(', ')
                : call == alight && nextDay
                ? 'Next day'
                : null,
          ),
        if (alight == null)
          LineStop(
            name: 'Get off at ${leg.to}',
            end: true,
            note: jammieUntimed(leg.stopIds, leg.next),
          ),
      ],
    );
  }

  Widget _source(BuildContext context, JourneyLeg leg) {
    final route = leg.run.route;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Or it is read before the trip that it belongs to.
          Semantics(
            container: true,
            child: Text(
              [
                '${shuttleFreshness(route.checkedAt, widget.now)} · '
                    '${leg.run.table.label}',
                if (route.notice.isNotEmpty) route.notice,
              ].join('\n'),
              style: context.type.meta,
            ),
          ),
          JammieLink(
            'Route ${route.number.replaceAll(' ', '')} timetable',
            icon: PhosphorIconsRegular.table,
            onTap: () => widget.onRoute(leg),
          ),
        ],
      ),
    );
  }
}

class _Between extends StatelessWidget {
  const _Between({this.title, this.detail, this.action, this.onAction});

  final String? title;
  final String? detail;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (title != null) Text(title!, style: context.type.lead),
      if (detail != null) Text(detail!, style: context.type.meta),
      if (action != null)
        JammieLink(
          action!,
          icon: PhosphorIconsRegular.personSimpleWalk,
          onTap: onAction!,
        ),
    ],
  );
}
