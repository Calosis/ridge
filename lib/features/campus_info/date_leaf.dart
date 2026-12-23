import 'package:material_ui/material_ui.dart';

import '../../core/campus_clock.dart' show campusMonths;
import '../../theme/ridge_theme.dart';

/// A date as a leaf of a wall calendar, at the start of a line about it.
/// Today's has the sun on it.
class DateLeaf extends StatelessWidget {
  const DateLeaf(
    this.day, {
    super.key,
    this.isToday = false,
    this.isOver = false,
    this.lifted = false,
  });

  final DateTime day;
  final bool isToday;
  final bool isOver;

  /// On a line that is highlighted itself.
  final bool lifted;

  static const width = 46.0;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final ink = isToday
        ? c.onSun
        : isOver
        ? c.ink2
        : c.ink;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Builder(
        builder: (context) => Container(
          width: MediaQuery.textScalerOf(context).scale(width),
          padding: const EdgeInsets.fromLTRB(2, 5, 2, 6),
          decoration: ShapeDecoration(
            color: isToday
                ? c.sun
                : lifted
                ? c.surface
                : c.neutralFill,
            shape: ridgeShape(RidgeRadius.tile),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${day.day}',
                style: context.type.figure(21).copyWith(color: ink),
              ),
              Text(
                campusMonths[day.month - 1].substring(0, 3),
                style: context.type.micro.copyWith(
                  color: isToday ? c.onSun : c.ink2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
