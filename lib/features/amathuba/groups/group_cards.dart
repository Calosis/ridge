import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/groups/group_table.dart';
import '../../../ui/ridge_components.dart';
import '../assignments/activity_parts.dart';
import '../course_labels.dart';
import '../learning_course_components.dart';
import '../reading/folded_prose.dart';
import '../reading/lecturer_html.dart';

/// How many people can still join [group]. Null when Amathuba doesn't say how
/// many fit, or its numbers don't agree with each other.
int? freePlaces(AmathubaGroup group, AmathubaGroupCategory? category) {
  final places = category?.places, members = group.members;
  if (places == null || members == null) return null;
  final free = places - members;
  return free < 0 || (free == 0) != group.full ? null : free;
}

String placesWord(int free) => free == 1 ? '1 free place' : '$free free places';

/// "11 members", or null when Amathuba doesn't say.
String? membersWord(AmathubaGroup group) => switch (group.members) {
  null => null,
  1 => '1 member',
  final count => '$count members',
};

/// A group the student belongs to: where it sits, who else is in it, what it is
/// for, and the way out if there is one.
class MyGroup extends StatelessWidget {
  const MyGroup({
    super.key,
    required this.client,
    required this.group,
    required this.room,
    required this.category,
    required this.categoryName,
    required this.pigment,
    required this.locked,
    required this.loading,
    required this.arriving,
    required this.onLeave,
  });

  final AmathubaClient client;
  final AmathubaGroup group;
  final GroupRoom room;
  final AmathubaGroupCategory? category;
  final String categoryName;
  final RidgePaint pigment;

  /// Why the student can't leave from here.
  final String? locked;
  final bool loading;

  /// Joined a moment ago.
  final bool arriving;

  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) {
    final free = freePlaces(group, category);
    final who = switch (group.members) {
      null || < 1 => null,
      1 => 'Only you so far',
      2 => 'You and 1 other',
      final count => 'You and ${count - 1} others',
    };
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupTable(
            room: room,
            members: group.members,
            places: free == null ? null : category?.places,
            pigment: pigment.solid,
            height: MediaQuery.sizeOf(context).height < 480 ? 112 : 140,
            arriving: arriving,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  categoryName,
                  style: context.type.label.copyWith(color: pigment.tone),
                ),
                const SizedBox(height: 2),
                Text(group.name, style: context.type.heading),
                if (who != null)
                  Padding(
                    padding: const EdgeInsets.only(top: RidgeSpace.xs),
                    child: Text(
                      [
                        who,
                        if (free != null && free > 0) placesWord(free),
                      ].join(' · '),
                      style: context.type.meta,
                    ),
                  ),
                if (!lecturerHtmlIsEmpty(group.description))
                  Padding(
                    padding: const EdgeInsets.only(top: RidgeSpace.m),
                    child: FoldedProse(group.description, client: client),
                  ),
              ],
            ),
          ),
          const SizedBox(height: RidgeSpace.l),
          Divider(color: context.rc.line.withValues(alpha: .7)),
          if (locked case final reason?)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: ActivityFact(reason, icon: PhosphorIconsFill.lockSimple),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: RidgeButton(
                  label: 'Leave group',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  loading: loading,
                  onPressed: onLeave,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A group the student can join, with the places round its table.
class OpenGroup extends StatelessWidget {
  const OpenGroup({
    super.key,
    required this.group,
    required this.category,
    required this.pigment,
    required this.loading,
    required this.onTap,
    required this.onJoin,
  });

  final AmathubaGroup group;
  final AmathubaGroupCategory? category;
  final RidgePaint pigment;
  final bool loading;
  final VoidCallback onTap;
  final VoidCallback? onJoin;

  /// Where the words begin, for the line between two groups.
  static double inset(AmathubaGroupCategory? category) =>
      SeatRing.shows(category?.places) ? 16 + SeatRing.size + 14 : RidgeSpace.l;

  @override
  Widget build(BuildContext context) {
    final about = discussionPreview(group.description);
    final free = freePlaces(group, category);
    final places = category?.places;
    final large = largeText(context);
    final action = group.full
        ? const RidgeTag('Full')
        : Semantics(
            container: true,
            label: 'Join ${group.name}',
            button: true,
            excludeSemantics: true,
            onTap: onJoin,
            child: RidgeButton(
              label: 'Join',
              variant: RidgeButtonStyle.tonal,
              small: true,
              loading: loading,
              onPressed: onJoin,
            ),
          );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: context.type.lead,
        ),
        if (free != null && free > 0)
          Text(
            placesWord(free),
            style: context.type.label.copyWith(color: context.rc.ink),
          )
        else if (membersWord(group) case final members?)
          Text(members, style: context.type.meta),
        if (about.isNotEmpty)
          Text(
            about,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.type.meta,
          ),
        if (large)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.s),
            child: action,
          ),
      ],
    );
    return RidgePress(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (SeatRing.shows(places)) ...[
                free == null && !group.full
                    // The rows of one category stay in line.
                    ? const SizedBox(width: SeatRing.size)
                    : SeatRing(
                        places: places!,
                        free: free ?? 0,
                        pigment: pigment,
                      ),
                const SizedBox(width: 14),
              ],
              Expanded(child: words),
              if (!large) ...[const SizedBox(width: RidgeSpace.m), action],
            ],
          ),
        ),
      ),
    );
  }
}

/// A table from above: the seats that are taken are full, and the free ones
/// open. The number of them always stands beside it.
class SeatRing extends StatelessWidget {
  const SeatRing({
    super.key,
    required this.places,
    required this.free,
    required this.pigment,
  });

  static const size = 46.0;

  /// More seats than this would only be a dotted line.
  static bool shows(int? places) => places != null && places <= 16;

  final int places;
  final int free;
  final RidgePaint pigment;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size.square(size),
      painter: _SeatRingPainter(
        places: places,
        free: free,
        taken: pigment.solid,
        open: pigment.tone.withValues(alpha: .7),
        table: pigment.wash,
      ),
    ),
  );
}

class _SeatRingPainter extends CustomPainter {
  const _SeatRingPainter({
    required this.places,
    required this.free,
    required this.taken,
    required this.open,
    required this.table,
  });

  final int places;
  final int free;
  final Color taken, open, table;

  @override
  void paint(Canvas canvas, Size size) {
    const far = 19.0, deep = 6.0;
    final wide = math.min(10.0, 2 * math.pi * far / places - 2.4);
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..drawCircle(Offset.zero, 12.6, Paint()..color = table);
    for (var i = 0; i < places; i++) {
      final empty = i >= places - free;
      canvas
        ..save()
        ..rotate(2 * math.pi * i / places)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: const Offset(0, -far),
              width: wide,
              height: deep,
            ).deflate(empty ? .7 : 0),
            // design: a painted seat, six high
            const Radius.circular(2.4),
          ),
          empty
              ? (Paint()
                  ..color = open
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.4)
              : (Paint()..color = taken),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_SeatRingPainter old) =>
      old.places != places ||
      old.free != free ||
      old.taken != taken ||
      old.open != open ||
      old.table != table;
}
