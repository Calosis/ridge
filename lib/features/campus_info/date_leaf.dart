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
    this.plain = false,
    this.words,
  });

  final DateTime day;
  final bool isToday;
  final bool isOver;

  /// Without the leaf, except for today's: in a long list, where the days read
  /// as one column.
  final bool plain;

  /// Under the number, when a heading above has the month: the weekday.
  final String? words;

  static const width = 46.0;
  static const _largest = 1.4;

  /// The width at the size of the text here, to leave its place empty.
  static double widthIn(BuildContext context) =>
      MediaQuery.textScalerOf(context)
          .clamp(maxScaleFactor: _largest)
          .scale(width);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final ink = isToday
        ? c.onSun
        : isOver
        ? c.ink2
        : c.ink;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _largest,
      child: Builder(
        builder: (context) => Container(
          width: MediaQuery.textScalerOf(context).scale(width),
          padding: const EdgeInsets.fromLTRB(2, 5, 2, 6),
          decoration: ShapeDecoration(
            color: isToday
                ? c.sun
                : plain
                ? Colors.transparent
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
                words ?? campusMonths[day.month - 1].substring(0, 3),
                maxLines: 1,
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
