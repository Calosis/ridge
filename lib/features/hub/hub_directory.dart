import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../today/pins/pin_button.dart' show todayPinAction;
import 'hub_services.dart';

/// [signIn] is set when the service is still closed to a visitor, [pinned] when
/// it stands on Today.
typedef HubEntry = ({
  HubService service,
  bool external,
  bool signIn,
  bool pinned,
});

/// "Pin to Home" for a screen reader, next to holding a service.
class _Pinnable extends StatelessWidget {
  const _Pinnable(this.entry, {required this.onPin, required this.child});

  final HubEntry entry;
  final ValueChanged<HubService> onPin;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(
          label: todayPinAction(pinned: entry.pinned),
        ): () =>
            onPin(entry.service),
      },
      child: child,
    ),
  );
}

/// A service's name and, for a visitor, what it asks for.
class _Name extends StatelessWidget {
  const _Name(this.entry, this.style);

  final HubEntry entry;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(entry.service.title, style: style),
      if (entry.signIn) Text('UCT sign-in', style: context.type.meta),
    ],
  );
}

/// Marks a destination that leaves Ridge, the way [RidgeRow] does.
class HubLeaves extends StatelessWidget {
  const HubLeaves({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    PhosphorIconsRegular.arrowUpRight,
    size: 16,
    color: context.rc.ink3,
    semanticLabel: 'opens outside Ridge',
  );
}

/// The study services on tinted paper: these are why students come here. With
/// an odd number the first one takes the whole width.
class HubTiles extends StatelessWidget {
  const HubTiles({
    super.key,
    required this.entries,
    required this.onOpen,
    required this.onPin,
  });

  final List<HubEntry> entries;
  final ValueChanged<HubService> onOpen;
  final ValueChanged<HubService> onPin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Very large text needs the whole width for a name.
      if (box.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 200) {
        return HubDirectory(entries: entries, onOpen: onOpen, onPin: onPin);
      }
      final lead = entries.length.isOdd ? 1 : 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RidgeSpace.m,
        children: [
          if (lead == 1)
            RidgeEntrance(
              child: _pinnable(entries.first, _lead(context, entries.first)),
            ),
          for (var i = lead; i < entries.length; i += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RidgeSpace.m,
                children: [
                  for (final entry in entries.skip(i).take(2))
                    Expanded(
                      child: RidgeEntrance(
                        order: i,
                        child: _pinnable(entry, _tile(context, entry)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );

  Widget _pinnable(HubEntry entry, Widget child) =>
      _Pinnable(entry, onPin: onPin, child: child);

  Widget _lead(BuildContext context, HubEntry entry) {
    final paint = context.rc.paint(entry.service.hue);
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
      onTap: () => onOpen(entry.service),
      onLongPress: () => onPin(entry.service),
      child: Row(
        children: [
          RidgeGlyph(entry.service.icon, size: 44, color: paint.tone),
          const SizedBox(width: RidgeSpace.m),
          Expanded(child: _Name(entry, context.type.lead)),
          if (entry.external) const HubLeaves(),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, HubEntry entry) {
    final paint = context.rc.paint(entry.service.hue);
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 14),
      onTap: () => onOpen(entry.service),
      onLongPress: () => onPin(entry.service),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RidgeGlyph(entry.service.icon, size: 44, color: paint.tone),
                const Spacer(),
                if (entry.external) const HubLeaves(),
              ],
            ),
            const Spacer(),
            const SizedBox(height: RidgeSpace.m),
            _Name(entry, context.type.lead),
          ],
        ),
      ),
    );
  }
}

/// A page of a campus directory: names on one sheet of paper, in two columns
/// where they fit. Names that need the room take a whole line.
class HubDirectory extends StatelessWidget {
  const HubDirectory({
    super.key,
    required this.entries,
    required this.onOpen,
    required this.onPin,
  });

  final List<HubEntry> entries;
  final ValueChanged<HubService> onOpen;
  final ValueChanged<HubService> onPin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
      // Next to other sections, one name on a line is quicker to scan.
      final pairs = room >= (context.window.compact ? 300 : 360);
      final lines = <List<HubEntry>>[];
      for (final entry in entries) {
        final open = lines.lastOrNull;
        final wide = !pairs || entry.service.title.length > 24;
        if (wide || open == null || open.length == 2 || _wide(open.first)) {
          lines.add([entry]);
        } else {
          open.add(entry);
        }
      }
      final rule = context.rc.line.withValues(alpha: .7);
      return RidgeCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final (index, line) in lines.indexed) ...[
              if (index > 0) Divider(color: rule),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _cell(context, line.first)),
                    if (line.length == 2) ...[
                      VerticalDivider(color: rule, width: 1, thickness: 1),
                      Expanded(child: _cell(context, line.last)),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    },
  );

  static bool _wide(HubEntry entry) => entry.service.title.length > 24;

  Widget _cell(BuildContext context, HubEntry entry) => _Pinnable(
    entry,
    onPin: onPin,
    child: RidgePress(
      onTap: () => onOpen(entry.service),
      onLongPress: () => onPin(entry.service),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            RidgeGlyph(
              entry.service.icon,
              size: 32,
              color: context.rc.paint(entry.service.hue).tone,
            ),
            const SizedBox(width: 10),
            Expanded(child: _Name(entry, context.type.label)),
            if (entry.external)
              const Padding(
                padding: EdgeInsetsDirectional.only(start: RidgeSpace.xs),
                child: HubLeaves(),
              ),
          ],
        ),
      ),
    ),
  );
}
