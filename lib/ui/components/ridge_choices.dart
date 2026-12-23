import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'ridge_press.dart';

class RidgeChip extends StatelessWidget {
  const RidgeChip(
    this.label, {
    super.key,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final foreground = selected ? c.onPrimary : c.ink;
    return Semantics(
      container: true,
      selected: selected,
      child: RidgePress(
        onTap: onSelected,
        haptic: true,
        focusRadius: 20,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
          curve: RidgeMotion.curve,
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? c.primary : c.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? c.primary : c.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: foreground),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label.copyWith(
                    fontSize: 14,
                    color: foreground,
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: context.type.label.copyWith(
                    fontSize: 14,
                    color: selected
                        ? c.onPrimary.withValues(alpha: .85)
                        : c.ink3,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of filters that scrolls under the page margins instead of being cut
/// off at them, and brings the selected filter into view.
///
/// Place it directly in a page's children: it escapes the gutter by itself.
class RidgeChipBar<T> extends StatefulWidget {
  const RidgeChipBar({
    super.key,
    required this.value,
    required this.values,
    required this.onChanged,
    this.icons = const {},
    this.counts = const {},
    this.leading = const [],
    this.gutter = RidgeSpace.gutter,
    this.bleed = true,
  });

  final T? value;
  final Map<T, String> values;
  final ValueChanged<T> onChanged;
  final Map<T, IconData> icons;
  final Map<T, int> counts;

  /// Extra controls before the chips, such as a compact [RidgeSelect].
  final List<Widget> leading;
  final double gutter;

  /// Extend past the parent's gutter. Turn off where the parent has none.
  final bool bleed;

  @override
  State<RidgeChipBar<T>> createState() => _RidgeChipBarState<T>();
}

class _RidgeChipBarState<T> extends State<RidgeChipBar<T>> {
  final keys = <T, GlobalKey>{};

  @override
  void didUpdateWidget(covariant RidgeChipBar<T> old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = keys[widget.value]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.of(target).position.ensureVisible(
        target.findRenderObject()!,
        alignment: .5,
        duration: target.reduceMotion ? Duration.zero : RidgeMotion.standard,
        curve: RidgeMotion.curve,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final strip = SingleChildScrollView(
      // Without its own key it would restore the page's scroll offset.
      key: PageStorageKey('chips ${widget.values.keys.join('|')}'),
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: widget.gutter),
      child: Row(
        spacing: RidgeSpace.s,
        children: [
          ...widget.leading,
          for (final entry in widget.values.entries)
            RidgeChip(
              entry.value,
              key: keys.putIfAbsent(entry.key, GlobalKey.new),
              selected: entry.key == widget.value,
              icon: widget.icons[entry.key],
              count: widget.counts[entry.key],
              onSelected: () => widget.onChanged(entry.key),
            ),
        ],
      ),
    );
    return widget.bleed ? RidgeBleed(child: strip) : strip;
  }
}

/// Lets a horizontally scrolling child use the full page width from inside a
/// padded column.
class RidgeBleed extends StatelessWidget {
  const RidgeBleed({
    super.key,
    required this.child,
    this.amount = RidgeSpace.gutter,
  });

  final Widget child;
  final double amount;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        _Bleed(width: box.maxWidth + amount * 2, child: child),
  );
}

class _Bleed extends StatelessWidget {
  const _Bleed({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: OverflowBox(
      fit: OverflowBoxFit.deferToChild,
      minWidth: width,
      maxWidth: width,
      child: child,
    ),
  );
}

/// Two to four views of the same content.
class RidgeSegment<T> extends StatelessWidget {
  const RidgeSegment({
    super.key,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> values;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final c = context.rc;
      final keys = values.keys.toList();
      final width = (box.maxWidth - 8) / keys.length;
      return Container(
        height: 46,
        padding: const EdgeInsets.all(4),
        decoration: ShapeDecoration(
          color: context.isNight ? c.surface : c.sunk,
          shape: ridgeShape(RidgeRadius.control),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: context.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: RidgeMotion.enter,
              left: width * keys.indexOf(value),
              top: 0,
              bottom: 0,
              width: width,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.isNight ? c.line : c.surface,
                  shape: ridgeShape(RidgeRadius.tile),
                ),
              ),
            ),
            Row(
              children: [
                for (final key in keys)
                  Expanded(
                    child: Semantics(
                      container: true,
                      selected: key == value,
                      child: RidgePress(
                        haptic: true,
                        onTap: () => onChanged(key),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Text(
                                values[key]!,
                                maxLines: 1,
                                style: context.type.label.copyWith(
                                  fontSize: 14,
                                  color: key == value ? c.ink : c.ink2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
