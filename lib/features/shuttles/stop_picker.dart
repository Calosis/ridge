import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/shuttles/shuttle_departures.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'next_jammie.dart';
import 'shuttle_components.dart';

typedef JammieStopChoice = ({String id, List<ShuttleRoute> routes});

/// Every stop with the routes that call there, by name.
List<JammieStopChoice> jammieStopChoices(List<ShuttleRoute> routes) {
  final serving = <String, List<ShuttleRoute>>{};
  for (final route in routes) {
    for (final stop in jammieStopsOn(route)) {
      (serving[stop] ??= []).add(route);
    }
  }
  return [
    for (final entry in serving.entries) (id: entry.key, routes: entry.value),
  ]..sort((a, b) => shuttleStopName(a.id).compareTo(shuttleStopName(b.id)));
}

/// Asks which stop the student boards at. Null when they change their mind.
Future<String?> showJammieStopPicker(
  BuildContext context, {
  required List<JammieStopChoice> stops,
  String? selected,
  List<String> recent = const [],
}) => showRidgeSheet<String>(
  context,
  title: 'Your stop',
  scrollable: false,
  builder: (_) => _StopList(stops: stops, selected: selected, recent: recent),
);

class _StopList extends StatefulWidget {
  const _StopList({
    required this.stops,
    required this.selected,
    required this.recent,
  });

  final List<JammieStopChoice> stops;
  final String? selected;
  final List<String> recent;

  @override
  State<_StopList> createState() => _StopListState();
}

class _StopListState extends State<_StopList> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final term = query.trim().toLowerCase();
    final recent = term.isEmpty && widget.stops.length > 6
        ? [
            for (final id in widget.recent)
              ...widget.stops.where((stop) => stop.id == id),
          ]
        : const <JammieStopChoice>[];
    final matches = widget.stops
        .where((stop) => shuttleStopName(stop.id).toLowerCase().contains(term))
        .where((stop) => !recent.contains(stop))
        .toList();
    final rows = [...recent, ...matches];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.stops.length > 8)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              RidgeSpace.gutter,
              0,
              RidgeSpace.gutter,
              RidgeSpace.s,
            ),
            child: RidgeSearchField(
              hint: 'Find a stop',
              color: context.isNight ? context.rc.surface : context.rc.sunk,
              onChanged: (value) => setState(() => query = value),
            ),
          ),
        Flexible(
          child: rows.isEmpty
              ? const RidgeEmpty(
                  compact: true,
                  icon: PhosphorIconsRegular.mapPin,
                  title: 'No stop by that name',
                  message: 'Try a residence, campus or suburb.',
                )
              : ListView.builder(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.only(
                    bottom: RidgeSpace.l + MediaQuery.paddingOf(context).bottom,
                  ),
                  itemCount: rows.length,
                  itemBuilder: (context, index) => Column(
                    children: [
                      if (index > 0)
                        Divider(
                          indent: RidgeSpace.gutter,
                          endIndent: RidgeSpace.gutter,
                          // The recent stops end here.
                          color: index == recent.length
                              ? context.rc.ink3
                              : context.rc.line,
                        ),
                      JammieStopRow(
                        stop: rows[index],
                        selected: rows[index].id == widget.selected,
                        onTap: () => Navigator.pop(context, rows[index].id),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// A stop and the routes that call there.
class JammieStopRow extends StatelessWidget {
  const JammieStopRow({
    super.key,
    required this.stop,
    required this.onTap,
    this.selected = false,
    this.gutter = RidgeSpace.gutter,
  });

  final JammieStopChoice stop;
  final bool selected;
  final double gutter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    selected: selected,
    child: RidgePress(
      onTap: onTap,
      haptic: true,
      depth: .985,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(shuttleStopName(stop.id), style: context.type.lead),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 122),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final route in stop.routes)
                      ShuttleRouteBadge(route.number, size: 24),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 10),
                Icon(PhosphorIconsBold.check, size: 18, color: context.rc.link),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
