import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/usual_hours.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import '../practical/guide_text.dart';
import 'opening_hours.dart';

/// Where Student Wellness sees students, and when the UCT gym is open.
class WellnessPage extends StatelessWidget {
  const WellnessPage({super.key, required this.store});

  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final points = store.live.feed(servicePointsSource);
    final gym = store.live.feed(gymSource);
    return LiveBuilder(
      feed: points,
      builder: (context, wellness) => LiveBuilder(
        feed: gym,
        builder: (context, gymHours) => RidgePage(
          title: 'Wellness and gym',
          onRefresh: () => refreshLive(context, [points, gym]),
          children: [
            const RidgeSection('Student Wellness', first: true),
            if (wellness is LiveWaiting) const RidgeLoadingCards(count: 2),
            if (wellness.valueOrNull case final value?)
              ..._wellness(context, value),
            LiveMissingNote(points, what: 'Service points'),
            LiveSourceLine(points),
            RidgeSection('UCT gym', trailing: _usual(context)),
            if (gymHours is LiveWaiting) const RidgeLoadingCards(),
            if (gymHours.valueOrNull case final hours?)
              RidgeCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: RidgeSpace.l,
                  vertical: RidgeSpace.xs,
                ),
                child: UsualHoursTable(hours),
              ),
            LiveMissingNote(gym, what: 'Gym hours'),
            LiveSourceLine(gym),
          ],
        ),
      ),
    );
  }

  Widget _usual(BuildContext context) =>
      Text('Usual hours', style: context.type.meta);

  List<Widget> _wellness(BuildContext context, ServicePoints value) {
    // Most of them keep the same hours, so those stand there once.
    final open = <(String, String), List<ServicePoint>>{};
    final closed = <String, List<ServicePoint>>{};
    for (final point in value.points) {
      point.isClosed
          ? (closed[point.notes.join('. ')] ??= []).add(point)
          : (open[(point.hours.timeWords, point.hours.daysWords)] ??= []).add(
              point,
            );
    }
    return [
      if (value.booking.isNotEmpty) ...[
        _Booking(value.booking, store: store),
        const SizedBox(height: RidgeSpace.m),
      ],
      HoursGroups([
        for (final MapEntry(key: (time, days), value: points) in open.entries)
          HoursGroupLines(
            hours: time,
            days: days,
            names: [for (final point in points) _PointLine(point)],
          ),
        for (final MapEntry(key: notes, value: points) in closed.entries)
          HoursGroupLines(
            hours: notes,
            quiet: true,
            names: [for (final point in points) _PointLine(point)],
          ),
      ]),
    ];
  }
}

/// What to do before going there. Paragraphs in which UCT stresses something
/// or links to a page come first.
class _Booking extends StatelessWidget {
  const _Booking(this.sections, {required this.store});

  final List<LiveSection> sections;
  final CampusStore store;

  static bool _stressed(LiveBlock block) =>
      block is LiveText &&
      (block.notice || block.spans.any((s) => s.strong || s.link != null));

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: GuideSections(
      [
        for (final part in sections)
          LiveSection(
            heading: part.heading,
            level: part.level,
            blocks: [
              ...part.blocks.where(_stressed),
              ...part.blocks.where((block) => !_stressed(block)),
            ],
          ),
      ],
      store: store,
      paint: context.rc.paint(RidgeHue.fynbos),
      onSurface: true,
    ),
  );
}

/// Where one of them is, and the way there.
class _PointLine extends StatelessWidget {
  const _PointLine(this.point);

  final ServicePoint point;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final where = [
      point.campus,
      point.place,
    ].where((part) => part.isNotEmpty).join(', ');
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: RidgeSpace.l,
        vertical: RidgeSpace.s,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              label: [
                point.name,
                where,
                ...point.notes,
                if (!point.isClosed)
                  '${point.hours.daysWords} ${point.hours.timeWords}',
              ].join(', '),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(point.name, style: context.type.body),
                  if (where.isNotEmpty) Text(where, style: context.type.meta),
                  if (!point.isClosed)
                    for (final note in point.notes)
                      Text(
                        note,
                        style: context.type.meta.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                ],
              ),
            ),
          ),
          if (point.map case final map?) ...[
            const SizedBox(width: RidgeSpace.m),
            RidgeRoundButton(
              icon: PhosphorIconsRegular.mapPin,
              label: 'Directions to ${point.name}',
              background: c.neutralFill,
              onTap: () => openLink(context, '$map'),
            ),
          ],
        ],
      ),
    );
  }
}
