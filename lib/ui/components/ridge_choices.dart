import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import 'ridge_press.dart';

class RidgeChip extends StatelessWidget {
  const RidgeChip(
    this.label, {
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: RidgePress(
      onTap: onSelected,
      haptic: true,
      child: AnimatedContainer(
        duration: RidgeMotion.quick,
        curve: RidgeMotion.curve,
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? context.rc.primary : context.rc.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? context.rc.primary : context.rc.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: selected ? context.rc.onPrimary : context.rc.ink2,
          ),
        ),
      ),
    ),
  );
}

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
      final keys = values.keys.toList();
      return Container(
        height: 44,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: context.rc.sunk,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: context.reduceMotion
                  ? Duration.zero
                  : RidgeMotion.standard,
              curve: RidgeMotion.curve,
              left: (box.maxWidth - 6) / keys.length * keys.indexOf(value),
              top: 0,
              bottom: 0,
              width: (box.maxWidth - 6) / keys.length,
              child: Container(
                decoration: BoxDecoration(
                  color: context.rc.surface,
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
            Row(
              children: keys
                  .map(
                    (key) => Expanded(
                      child: Semantics(
                        selected: key == value,
                        child: RidgePress(
                          haptic: true,
                          onTap: () => onChanged(key),
                          child: Center(
                            child: Text(
                              values[key]!,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: key == value
                                    ? context.rc.ink
                                    : context.rc.ink2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      );
    },
  );
}
