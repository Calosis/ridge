import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/clubs/club_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'club_banner.dart';
import 'club_look.dart';

/// Two of them fit beside each other on the smallest phone.
const _narrowest = 132.0;

/// "R600", or "from R500" when there is more than one way to join.
String? feeWords(Club club) {
  final amounts = [for (final fee in club.fees) ?fee.cents]..sort();
  if (amounts.isEmpty) return null;
  final least = randWords(amounts.first);
  return amounts.first == amounts.last ? least : 'from $least';
}

/// A club in the list: its banner over the edge of the card, and its name.
class ClubTile extends StatelessWidget {
  const ClubTile({
    super.key,
    required this.club,
    required this.onTap,
    this.followed = false,
    this.selected = false,
    this.showGroup = true,
    this.wide = false,
  });

  final Club club;
  final VoidCallback onTap;
  final bool followed;

  /// Open beside the list.
  final bool selected;

  /// Off when everybody in the list is of the same group.
  final bool showGroup;

  /// Alone in its row: the name goes beside the banner.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = c.paint(clubHue(club.kind));
    final fee = feeWords(club);
    final detail = fee ?? (showGroup ? club.group.name : '');
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          club.name,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: context.type.label,
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(detail, style: context.type.meta),
        ],
      ],
    );
    return RidgeCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      color: selected ? paint.wash : null,
      semanticLabel: [
        club.name,
        club.group.name,
        ?fee,
        if (followed) 'followed',
      ].join(', '),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClubBanner(
                  paint: paint,
                  seed: club.id,
                  glyph: clubGlyph(club),
                  letter: clubLetter(club),
                  width: 46,
                ),
                if (wide) const SizedBox(width: 14),
                Expanded(
                  child: wide
                      ? Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: words,
                        )
                      : const SizedBox.shrink(),
                ),
                if (followed)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Icon(
                      PhosphorIconsFill.heart,
                      size: 18,
                      color: paint.tone,
                    ),
                  ),
              ],
            ),
            if (!wide) ...[const SizedBox(height: 10), words],
          ],
        ),
      ),
    );
  }
}

/// Rows of tiles, as many beside each other as there is room for. Built as
/// they come into view: there are far more clubs than fit on a screen.
class SliverClubGrid extends StatelessWidget {
  const SliverClubGrid({
    super.key,
    required this.count,
    required this.tile,
    this.settled = false,
  });

  final int count;

  /// [wide] is a tile that has the whole row.
  final Widget Function(BuildContext context, int index, {required bool wide})
  tile;

  /// Without the entrance, as after typing in the search.
  final bool settled;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      const gap = RidgeSpace.m;
      final wide = MediaQuery.textScalerOf(context).scale(_narrowest);
      final columns = ((constraints.crossAxisExtent + gap) / (wide + gap))
          .floor()
          .clamp(1, 6);
      return SliverList.builder(
        itemCount: (count / columns).ceil(),
        itemBuilder: (context, row) => RidgeEntrance(
          order: row,
          settled: settled || row > 6,
          child: Padding(
            padding: const EdgeInsets.only(bottom: gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  for (var i = row * columns; i < (row + 1) * columns; i++)
                    Expanded(
                      child: i < count
                          ? tile(context, i, wide: columns == 1)
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// What the tiles look like before UCT has answered.
class ClubGridSkeleton extends StatelessWidget {
  const ClubGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgeSkeleton(
      child: RidgeColumns(
        minWidth: _narrowest,
        maxColumns: 6,
        children: [
          for (var i = 0; i < 6; i++)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              decoration: ShapeDecoration(
                color: c.surface,
                shape: ridgeShape(
                  RidgeRadius.card,
                  side: BorderSide(color: c.line.withValues(alpha: .6)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClubBanner(
                    paint: RidgePaint(
                      solid: c.neutralFill,
                      tone: c.ink3,
                      wash: c.neutralFill,
                    ),
                    seed: 'waiting $i',
                    width: 46,
                    faded: true,
                  ),
                  const SizedBox(height: 14),
                  FractionallySizedBox(
                    widthFactor: const [.9, .7, .8][i % 3],
                    child: const SkeletonBlock(height: 14),
                  ),
                  const SizedBox(height: 8),
                  const FractionallySizedBox(
                    widthFactor: .45,
                    child: SkeletonBlock(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
