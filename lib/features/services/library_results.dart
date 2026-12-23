import 'package:material_ui/material_ui.dart';

import '../../api/library/library_client.dart';
import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'library_account.dart';
import 'library_cover.dart';
import 'library_details.dart';
import 'library_record_page.dart';
import 'service_widgets.dart';

/// Whether it can be had, in a mark and a few words.
class AvailabilityLine extends StatelessWidget {
  const AvailabilityLine(this.availability, {super.key});

  final LibraryAvailability availability;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = availabilityLook(context, availability.access);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: inlineIcon(context, 15), color: color),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Wrap(
            spacing: 7,
            children: [
              Text(
                availability.label,
                style: context.type.meta.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (availability.place.isNotEmpty)
                Text(
                  availability.place,
                  maxLines: titleLines(context, 1),
                  overflow: TextOverflow.ellipsis,
                  style: context.type.meta,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A book on the results shelf.
class LibraryResult extends StatelessWidget {
  const LibraryResult({
    super.key,
    required this.record,
    required this.list,
    required this.onTap,
    this.showAvailability = true,
  });

  final LibraryRecord record;
  final LibraryReadingList list;
  final VoidCallback onTap;

  /// Off for saved records, whose availability is as old as the bookmark.
  final bool showAvailability;

  /// Where the line between two of them starts: under the titles.
  static const inset = 89.0;

  @override
  Widget build(BuildContext context) {
    final chosen = RidgeListDetail.selected(context) == record.id;
    return ChosenRow(
      chosen: chosen,
      child: Semantics(
        container: true,
        selected: chosen ? true : null,
        child: RidgePress(
          onTap: onTap,
          depth: .985,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LibraryCover(record),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showAvailability) ...[
                        AvailabilityLine(LibraryAvailability.of(record)),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        record.displayTitle,
                        maxLines: titleLines(context, 3),
                        overflow: TextOverflow.ellipsis,
                        style: context.type.lead,
                      ),
                      if (record.author.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            record.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.meta,
                          ),
                        ),
                      Text(
                        [
                          record.kind,
                          record.date,
                        ].where((s) => s.isNotEmpty).join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.meta,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Transform.translate(
                  offset: const Offset(10, -10),
                  child: SaveButton(
                    saved: list.contains(record),
                    label: 'Save to reading list',
                    savedLabel: 'Remove from reading list',
                    onTap: () => list.toggle(record),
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

class ResultsSkeleton extends StatelessWidget {
  const ResultsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: RidgeSkeleton(
      child: Column(
        children: [
          for (final (index, width) in const [.9, .7, .82, .6, .76].indexed)
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : 32),
              child: Row(
                children: [
                  const SkeletonBlock(
                    width: 58,
                    height: 82,
                    radius: RidgeRadius.tag,
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SkeletonBlock(width: 110),
                        const SizedBox(height: 12),
                        FractionallySizedBox(
                          widthFactor: width,
                          child: const SkeletonBlock(height: 16),
                        ),
                        const SizedBox(height: 12),
                        const SkeletonBlock(width: 140),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Records kept on this device.
class LibraryReadingListPage extends StatelessWidget {
  const LibraryReadingListPage({
    super.key,
    required this.store,
    required this.list,
    required this.onSearch,
  });

  final CampusStore store;
  final LibraryReadingList list;

  /// Goes back to the catalogue and looks for a title.
  final void Function(BuildContext context, String title) onSearch;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: list,
    builder: (context, _) {
      final items = list.items;
      return RidgePage(
        title: 'Reading list',
        maxWidth: RidgeSpace.maxWide,
        slivers: [
          if (items.isEmpty)
            const ServiceSliver(
              children: [
                RidgeEmpty(
                  title: 'Nothing saved yet',
                  message:
                      'Tap the bookmark on a book or article to keep it here.',
                ),
              ],
            )
          else
            SliverPadding(
              padding: ridgeGutters(
                context,
                max: RidgeSpace.maxWide,
              ).copyWith(top: 6),
              sliver: SliverLayoutBuilder(
                builder: (context, box) {
                  final columns =
                      box.crossAxisExtent /
                          MediaQuery.textScalerOf(context).scale(1) >=
                      620;
                  if (!columns) {
                    return RidgeSliverGroup(
                      inset: LibraryResult.inset,
                      itemCount: items.length,
                      itemBuilder: (context, i) => _saved(context, items[i]),
                    );
                  }
                  return SliverToBoxAdapter(
                    child: RidgeColumns(
                      minWidth: 280,
                      maxColumns: 2,
                      children: ridgeCascade([
                        for (final item in items)
                          RidgeCard(
                            key: ValueKey(item.id),
                            padding: EdgeInsets.zero,
                            child: _saved(context, item),
                          ),
                      ]),
                    ),
                  );
                },
              ),
            ),
        ],
      );
    },
  );

  Widget _saved(BuildContext context, LibraryRecord item) => LibraryResult(
    key: ValueKey(item.id),
    record: item,
    list: list,
    showAvailability: false,
    onTap: () => ridgePush(
      context,
      savedRecordPage(store, list, item, onSearch: onSearch),
    ),
  );
}

/// A saved record. What the catalogue said when it was saved may be old, so
/// the page offers to look again.
LibraryRecordPage savedRecordPage(
  CampusStore store,
  LibraryReadingList list,
  LibraryRecord record, {
  required void Function(BuildContext context, String title) onSearch,
}) => LibraryRecordPage(
  key: ValueKey(record.id),
  record: record,
  store: store,
  saved: list.contains(record),
  list: list,
  onSave: () => list.toggle(record),
  onCheck: (context) => onSearch(context, record.mainTitle),
);

/// Saved books standing on the library's front page.
class LibraryShelf extends StatelessWidget {
  const LibraryShelf({
    super.key,
    required this.records,
    required this.onOpen,
    required this.onAll,
  });

  final List<LibraryRecord> records;
  final ValueChanged<int> onOpen;
  final VoidCallback onAll;

  static const _width = 92.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSection('Reading list', action: 'See all', onAction: onAll),
      RidgeBleed(
        child: SizedBox(
          height: _width * 1.42 + 4,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
            itemCount: records.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => RidgeEntrance(
              order: i,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: RidgePress(
                  label: records[i].displayTitle,
                  onTap: () => onOpen(i),
                  child: LibraryCover(records[i], width: _width),
                ),
              ),
            ),
          ),
        ),
      ),
      Container(
        height: 5,
        decoration: ShapeDecoration(
          color: context.rc.sunk,
          shape: ridgeShape(RidgeRadius.tag),
        ),
      ),
    ],
  );
}
