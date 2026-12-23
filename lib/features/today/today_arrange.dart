import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'pins/pin_editor.dart';
import 'pins/pin_face.dart';
import 'pins/today_shelf.dart';
import 'today_arrangement.dart';
import 'today_moment.dart';

/// Where a student decides what stands on Home: their pins, and under them the
/// tiles with their order.
///
/// [suggested] is Ridge's own order right now, and [present] what has something
/// to say at the moment. What is [pinned] stands on the student's pins.
Future<void> showEditHome(
  BuildContext context,
  CampusStore store,
  TodayArrangement arrangement, {
  required List<TodayTile> suggested,
  required Set<TodayTile> present,
  required Set<TodayTile> pinned,
}) => showRidgeSheet<void>(
  context,
  title: 'Edit Home',
  scrollable: false,
  builder: (context) => ListenableBuilder(
    listenable: Listenable.merge([arrangement, PinFaces.changes(store)]),
    builder: (context, _) {
      final order = arrangement.all(suggested);
      // [to] is its place once it has left the old one.
      void move(int from, int to) {
        if (from == to) return;
        HapticFeedback.selectionClick();
        arrangement.setOrder(
          [...order]
            ..removeAt(from)
            ..insert(to, order[from]),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                RidgeSpace.gutter,
                0,
                RidgeSpace.gutter,
                RidgeSpace.m,
              ),
              buildDefaultDragHandles: false,
              header: _Head(
                pins: _pinned(store, ClockScope.now(context)),
                onPins: () => showEditPins(context, store),
              ),
              itemCount: order.length,
              onReorderItem: move,
              proxyDecorator: (child, _, _) => Material(
                color: context.rc.surface,
                shape: ridgeShape(RidgeRadius.control),
                elevation: 6,
                shadowColor: Colors.black.withValues(alpha: .3),
                child: child,
              ),
              itemBuilder: (context, i) => _TileRow(
                key: ValueKey(order[i]),
                index: i,
                last: i == order.length - 1,
                tile: order[i],
                present: present.contains(order[i]),
                pinned: pinned.contains(order[i]),
                shown: arrangement.shows(order[i]),
                onChanged: (value) => arrangement.show(order[i], value),
                onMove: (by) => move(i, i + by),
              ),
            ),
          ),
          RidgeResize(
            child: arrangement.isUntouched
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: RidgeSpace.s),
                    child: RidgeButton(
                      label: 'Reset the order',
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: arrangement.reset,
                    ),
                  ),
          ),
        ],
      );
    },
  ),
);

/// "6 pins". Their names are on the page, and six of them have no room here.
String _pinned(CampusStore store, DateTime now) {
  final faces = PinFaces(store, now);
  final shown = TodayShelf.of(store).pins.where((pin) => faces.of(pin) != null);
  return switch (shown.length) {
    0 => 'Nothing pinned yet',
    1 => '1 pin',
    final many => '$many pins',
  };
}

/// The pins, and what the list below is.
class _Head extends StatelessWidget {
  const _Head({required this.pins, required this.onPins});

  final String pins;
  final VoidCallback onPins;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeGroup(
        children: [
          RidgeRow(
            icon: PhosphorIconsRegular.pushPin,
            title: 'Your pins',
            subtitle: pins,
            onTap: onPins,
          ),
        ],
      ),
      const SizedBox(height: RidgeSpace.xl),
      Semantics(
        header: true,
        child: Text('What’s on Home', style: context.type.heading),
      ),
      Text('Drag to change the order.', style: context.type.meta),
      const SizedBox(height: RidgeSpace.s),
    ],
  );
}

class _TileRow extends StatelessWidget {
  const _TileRow({
    super.key,
    required this.index,
    required this.last,
    required this.tile,
    required this.present,
    required this.pinned,
    required this.shown,
    required this.onChanged,
    required this.onMove,
  });

  final int index;
  final bool last;
  final TodayTile tile;
  final bool present;
  final bool pinned;
  final bool shown;
  final ValueChanged<bool> onChanged;

  /// One place up (-1) or down (1).
  final ValueChanged<int> onMove;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    // One node, so that whoever hears the row can also move it.
    return MergeSemantics(
      child: Semantics(
        customSemanticsActions: {
          if (index > 0)
            const CustomSemanticsAction(label: 'Move up'): () => onMove(-1),
          if (!last)
            const CustomSemanticsAction(label: 'Move down'): () => onMove(1),
        },
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: SizedBox(
                width: 44,
                height: 56,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(
                    PhosphorIconsBold.dotsSixVertical,
                    size: 20,
                    color: c.ink3,
                  ),
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(!shown),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tile.name,
                        style: context.type.lead.copyWith(
                          color: shown ? null : c.ink2,
                        ),
                      ),
                      if (shown && !present)
                        Text(
                          pinned ? 'On your pins' : 'Nothing right now',
                          style: context.type.meta,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: RidgeSpace.s),
            Switch(value: shown, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
