import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// A row of chips that stays in reach under a painted header while the page
/// scrolls. From edge to edge, so that none is cut at a margin.
class PinnedChips<T> extends StatelessWidget {
  const PinnedChips({
    super.key,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final T? value;
  final Map<T, String> values;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
    pinned: true,
    delegate: _Delegate(
      canvas: context.rc.canvas,
      height: 60 + (MediaQuery.textScalerOf(context).scale(16) - 16) * 1.5,
      child: RidgeChipBar<T>(
        value: value,
        values: values,
        onChanged: onChanged,
        gutter: ridgeGutters(context).left,
        bleed: false,
      ),
    ),
  );
}

class _Delegate extends SliverPersistentHeaderDelegate {
  const _Delegate({
    required this.canvas,
    required this.height,
    required this.child,
  });

  final Color canvas;
  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) =>
      ColoredBox(
        color: canvas,
        child: Align(alignment: AlignmentDirectional.centerStart, child: child),
      );

  @override
  bool shouldRebuild(_Delegate old) => true;
}
