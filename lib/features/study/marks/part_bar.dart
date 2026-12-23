import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../personal/personal_look.dart' show paintPencil;

/// One part of the course as a bar: as long as its mark and as thick as its
/// weight, so the painted area is what it adds to the final mark.
///
/// With [onChanged] it is a mark to play with: drag it, tap it, or use the
/// arrow keys. It clicks into place at the mark that is [needed].
class PartBar extends StatefulWidget {
  const PartBar({
    super.key,
    required this.name,
    required this.mark,
    required this.share,
    required this.paint,
    this.needed,
    this.typed = false,
    this.onChanged,
  });

  final String name;

  /// From 0 to 100.
  final double mark;

  /// Percentage points of the final mark.
  final double share;
  final RidgePaint paint;
  final double? needed;

  /// A mark the student typed is pencilled in. One from Amathuba is printed.
  final bool typed;
  final ValueChanged<double>? onChanged;

  @override
  State<PartBar> createState() => _PartBarState();
}

class _PartBarState extends State<PartBar> {
  bool _held = false;
  bool _focused = false;

  double get _thickness => math.max(4, widget.share * .36);

  void _set(double mark) {
    var next = mark.clamp(0, 100).roundToDouble();
    final needed = widget.needed;
    if (needed != null && (next - needed).abs() <= 1.5) {
      next = neededWhole(needed).toDouble();
    }
    if (next == widget.mark) return;
    final stop =
        needed != null && next == neededWhole(needed) || next % 10 == 0;
    if (stop) HapticFeedback.selectionClick();
    widget.onChanged!(next);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -1,
      _ => 0,
    };
    if (step == 0) return KeyEventResult.ignored;
    // Past the needed mark in one press, not back into it.
    final next = (widget.mark + step).clamp(0.0, 100.0).roundToDouble();
    if (next != widget.mark) widget.onChanged!(next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final loose = widget.onChanged != null;
    final height = loose ? 48.0 : math.max(_thickness, 6.0) + 6;
    final bar = CustomPaint(
      size: Size(double.infinity, height),
      painter: _BarPainter(
        mark: widget.mark / 100,
        thickness: _thickness,
        needed: widget.needed == null ? null : widget.needed! / 100,
        loose: loose,
        typed: widget.typed,
        lifted: _held || _focused,
        color: widget.paint.tone,
        wash: widget.paint.wash,
        track: c.line,
        surface: c.surface,
        ink: c.ink2,
      ),
    );
    if (!loose) return ExcludeSemantics(child: bar);

    return LayoutBuilder(
      builder: (context, box) {
        void at(double x) => _set(x / box.maxWidth * 100);
        String text(double mark) => '${mark.round()}%';
        return Semantics(
          container: true,
          slider: true,
          label: 'What if: ${widget.name}',
          value: text(widget.mark),
          increasedValue: text(math.min(100, widget.mark + 5)),
          decreasedValue: text(math.max(0, widget.mark - 5)),
          onIncrease: widget.mark >= 100
              ? null
              : () => widget.onChanged!(math.min(100, widget.mark + 5)),
          onDecrease: widget.mark <= 0
              ? null
              : () => widget.onChanged!(math.max(0, widget.mark - 5)),
          child: Focus(
            onKeyEvent: _key,
            onFocusChange: (value) => setState(() => _focused = value),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (details) => at(details.localPosition.dx),
              onHorizontalDragStart: (details) {
                setState(() => _held = true);
                at(details.localPosition.dx);
              },
              onHorizontalDragUpdate: (details) => at(details.localPosition.dx),
              onHorizontalDragEnd: (_) => setState(() => _held = false),
              onHorizontalDragCancel: () => setState(() => _held = false),
              child: bar,
            ),
          ),
        );
      },
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.mark,
    required this.thickness,
    required this.needed,
    required this.loose,
    required this.typed,
    required this.lifted,
    required this.color,
    required this.wash,
    required this.track,
    required this.surface,
    required this.ink,
  });

  final double mark;
  final double thickness;
  final double? needed;
  final bool loose;
  final bool typed;
  final bool lifted;
  final Color color;
  final Color wash;
  final Color track;
  final Color surface;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    // The handle may reach over the ends: a guess lines up with the marks.
    final width = size.width, end = width * mark.clamp(0, 1);
    final line = Paint()
      ..color = track
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, y), Offset(width, y), line);

    if (mark > 0) {
      final bar = RRect.fromRectAndRadius(
        Rect.fromLTRB(0, y - thickness / 2, end, y + thickness / 2),
        Radius.circular(math.min(thickness / 2, 6)),
      );
      if (typed && !loose) {
        paintPencil(
          canvas,
          Path()..addRRect(bar),
          Paint()
            ..color = color
            ..strokeWidth = 2.4,
          spacing: 5,
        );
      } else {
        canvas.drawRRect(bar, Paint()..color = loose ? wash : color);
      }
      // A guess is only outlined, so it never looks like a mark that was given.
      if (loose || typed) {
        canvas.drawRRect(
          bar.deflate(math.min(.75, thickness / 4)),
          Paint()
            ..color = loose ? color.withValues(alpha: .55) : color
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.min(1.5, thickness / 2),
        );
      }
    }
    if (!loose) return;

    if (needed case final needed?) {
      final x = width * needed;
      final reach = thickness / 2 + 9;
      canvas.drawLine(
        Offset(x, y - reach),
        Offset(x, y + reach),
        Paint()
          ..color = ink
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
    final radius = lifted ? 13.0 : 11.0;
    canvas
      ..drawCircle(Offset(end, y), radius, Paint()..color = color)
      ..drawCircle(Offset(end, y), radius - 4, Paint()..color = surface);
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) =>
      old.mark != mark ||
      old.thickness != thickness ||
      old.needed != needed ||
      old.loose != loose ||
      old.typed != typed ||
      old.lifted != lifted ||
      old.color != color ||
      old.track != track;
}
