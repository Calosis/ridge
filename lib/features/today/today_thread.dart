import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/portal/student_models.dart' show clockTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../personal/personal_look.dart';
import 'tiles/tile_frame.dart';
import 'today_plan.dart';

/// What a student can put on their own day.
const addOwnLabel = 'Add an event or task';

/// The rest of a day, from one start time to the next, with the free stretches
/// between them. One look says how full the day is and when it ends.
class TodayThread extends StatelessWidget {
  const TodayThread({
    super.key,
    required this.title,
    required this.items,
    required this.onOpen,
    this.onAdd,
    required this.onNew,
    this.today = true,
    this.most,
    this.onMore,
  });

  /// "Later today".
  final String title;

  /// Whether [items] are today's.
  final bool today;

  /// The day from what is on the card onwards. The card has the first.
  final List<TodayItem> items;
  final ValueChanged<TodayItem> onOpen;

  /// Puts something in a free stretch. Null while classes may be missing: then
  /// nothing is called free, and no end is put to the day.
  final void Function(DateTime start, DateTime end)? onAdd;

  /// Adds something at any time of this day.
  final VoidCallback onNew;

  /// A longer day than this ends in a way to the whole of it, by [onMore].
  final int? most;
  final VoidCallback? onMore;

  /// The times stand on leaves as wide as those of the dates.
  static const _leaf = 52.0;

  /// From there to the words.
  static const _beside = RidgeSpace.l;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: TileFrame.padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TileLabel(title),
        // A free stretch brings its own room, to be easy to hit.
        if (!_startsFree) const SizedBox(height: RidgeSpace.m),
        LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth)),
        const SizedBox(height: TileFrame.inside),
        RidgeButton(
          label: addOwnLabel,
          icon: PhosphorIconsBold.plus,
          variant: RidgeButtonStyle.tonal,
          small: true,
          expand: true,
          onPressed: onNew,
        ),
      ],
    ),
  );

  bool get _startsFree =>
      onAdd != null &&
      items.length > 1 &&
      isFreeTime(items[1].start.difference(items.first.end));

  Widget _build(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    var text = scaler.scale(_leaf) + _beside;
    // With no room for the words beside it, the time goes above them.
    final stacked = width - text < scaler.scale(135);
    if (stacked) text = 0;
    var until = items.first.end;
    var before = items.first;
    final rows = <Widget>[];
    // One more fits where the line about it would have been.
    final most = this.most;
    final shown = most == null || items.length - 1 <= most + 1
        ? items.length - 1
        : most;
    for (final (i, item) in items.skip(1).indexed) {
      final start = until;
      if (item.end.isAfter(until)) until = item.end;
      if (i >= shown) {
        before = item.end == until ? item : before;
        continue;
      }
      rows
        ..add(
          _Gap(
            first: i == 0,
            start: start,
            end: item.start,
            clash: before.title,
            inset: text,
            onAdd: onAdd == null ? null : () => onAdd!(start, item.start),
          ),
        )
        ..add(
          _Block(
            item,
            inset: text,
            stacked: stacked,
            onTap: () => onOpen(item),
          ),
        );
      if (item.end == until) before = item;
    }
    final more = items.length - 1 - shown;
    final done = onAdd == null || before.publishedEnd == null
        ? ''
        : ', until ${clockTime(until)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...rows,
        if (more > 0)
          Padding(
            padding: EdgeInsets.only(left: text),
            child: Align(
              alignment: Alignment.centerLeft,
              child: RidgeButton(
                label: '$more more$done',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: onMore,
              ),
            ),
          )
        else if (onAdd != null)
          _End(
            text: before.publishedEnd == null
                ? '${before.title} is the last one${today ? ' today' : ''}'
                : 'Done at ${clockTime(until)}',
            inset: text,
          ),
      ],
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap({
    required this.start,
    required this.end,
    required this.clash,
    required this.inset,
    required this.onAdd,
    required this.first,
  });

  /// Nothing runs into the top of the line.
  final bool first;
  final DateTime start;
  final DateTime end;

  /// What this one runs into, when there is no gap at all.
  final String clash;
  final double inset;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final span = end.difference(start);
    final minutes = span.inMinutes;
    final overlaps = minutes < 0;
    final free = onAdd != null && isFreeTime(span);
    final gap = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: free
            ? RidgeSpace.l + MediaQuery.textScalerOf(context).scale(28)
            : first
            ? 0
            : RidgeSpace.l,
      ),
      child: overlaps || free
          ? Padding(
              padding: EdgeInsets.only(left: inset, top: 5, bottom: 5),
              child: Align(
                alignment: first ? Alignment.topLeft : Alignment.centerLeft,
                heightFactor: 1,
                child: overlaps
                    ? Row(
                        children: [
                          Icon(
                            PhosphorIconsFill.warning,
                            size: 15,
                            color: c.amber,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Overlaps with $clash',
                              style: context.type.meta.copyWith(color: c.amber),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${todaySpan(span)} free',
                              style: context.type.meta.copyWith(color: c.ink3),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(PhosphorIconsBold.plus, size: 12, color: c.link),
                        ],
                      ),
              ),
            )
          : null,
    );
    if (!free) return gap;

    return RidgePress(
      onTap: onAdd,
      depth: .985,
      label:
          '${todaySpan(span)} free. '
          'Add something between ${clockTime(start)} and ${clockTime(end)}',
      child: gap,
    );
  }
}

class _Block extends StatelessWidget {
  const _Block(
    this.item, {
    required this.inset,
    required this.stacked,
    required this.onTap,
  });

  final TodayItem item;
  final double inset;
  final bool stacked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final own = switch (item) {
      final TodayOwn own => own,
      _ => null,
    };
    // The course's code is in its sheet: here its name stands above.
    final where = [
      ?item.kind,
      if (item.venue.isNotEmpty)
        item.venue
      else if (own == null)
        'No venue listed'
      else if (item.publishedEnd != null)
        todaySpan(item.end.difference(item.start)),
    ].join(' · ');
    final paint = own == null
        ? c.coursePaint(item.courseCode)
        : personalPaint(context, own.entry);
    final time = Container(
      padding: EdgeInsets.symmetric(horizontal: stacked ? 9 : 0, vertical: 6),
      decoration: ShapeDecoration(
        color: paint.wash,
        shape: ridgeShape(RidgeRadius.tile),
      ),
      child: Text(
        item.time,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        style: context.type
            .figure(15, tabular: true)
            .copyWith(color: paint.tone),
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.type.lead,
        ),
        if (where.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            where,
            maxLines: stacked ? 5 : 3,
            overflow: TextOverflow.ellipsis,
            style: context.type.meta,
          ),
        ],
      ],
    );
    return RidgePress(
      onTap: onTap,
      depth: .985,
      label:
          '${item.title}, ${item.time}'
          '${item.publishedEnd == null ? '' : ' to ${clockTime(item.end)}'}'
          '${[?item.code, if (where.isNotEmpty) where].map((words) => ', $words').join()}'
          '${own == null ? '' : ', added by you'}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  time,
                  const SizedBox(height: RidgeSpace.s),
                  words,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: inset - TodayThread._beside, child: time),
                  const SizedBox(width: TodayThread._beside),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: words,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _End extends StatelessWidget {
  const _End({required this.text, required this.inset});

  final String text;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Padding(
      padding: EdgeInsets.only(left: inset, top: 10),
      child: Text(text, style: context.type.label.copyWith(color: c.ink2)),
    );
  }
}
