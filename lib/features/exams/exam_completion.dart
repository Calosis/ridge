import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/exam_celebrations.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';

/// Above the Navigator so calendar sheets and the exam view share one receipt.
class ExamCelebrationScope extends InheritedWidget {
  const ExamCelebrationScope({
    super.key,
    required this.celebrations,
    required super.child,
  });

  final ExamCelebrations celebrations;

  static ExamCelebrations? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ExamCelebrationScope>()
      ?.celebrations;

  @override
  bool updateShouldNotify(ExamCelebrationScope old) =>
      old.celebrations != celebrations;
}

/// A bounded, single burst after the sheet finishes entering. No looping ticker.
class ExamCompletionMoment extends StatefulWidget {
  const ExamCompletionMoment({
    super.key,
    required this.event,
    required this.instant,
  });

  final StudentEvent event;
  final DateTime instant;

  @override
  State<ExamCompletionMoment> createState() => _ExamCompletionMomentState();
}

class _ExamCompletionMomentState extends State<ExamCompletionMoment>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  Animation<double>? _entrance;
  bool _scheduled = false;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown && context.reduceMotion) {
      controller.stop();
      controller.value = 1;
    }
    if (_scheduled) return;

    final celebrations = ExamCelebrationScope.maybeOf(context);
    if (celebrations == null) return;

    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      _entrance = route?.animation;
      if (_entrance == null || _entrance!.status == AnimationStatus.completed) {
        _claim(celebrations);
      } else {
        _entrance!.addStatusListener(_entered);
      }
    });
  }

  void _entered(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;

    _entrance?.removeStatusListener(_entered);
    final celebrations = ExamCelebrationScope.maybeOf(context);
    if (celebrations != null) _claim(celebrations);
  }

  Future<void> _claim(ExamCelebrations celebrations) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;

    final first = await celebrations.claim(widget.event, widget.instant);
    if (!mounted || !first || ModalRoute.of(context)?.isCurrent == false) {
      return;
    }

    setState(() => _shown = true);
    if (context.reduceMotion) {
      controller.value = 1;
    } else {
      controller.forward();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && controller.isAnimating) {
      controller.stop();
      controller.value = 1;
    }
  }

  @override
  void dispose() {
    _entrance?.removeStatusListener(_entered);
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();

    final c = context.rc;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        key: const ValueKey('exam-completion-moment'),
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: c.fynbos.withValues(alpha: .06),
          shape: ridgeShape(
            18,
            side: BorderSide(color: c.fynbos.withValues(alpha: .18)),
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: AnimatedBuilder(
                    animation: controller,
                    builder: (_, _) => CustomPaint(
                      key: const ValueKey('exam-confetti'),
                      painter: ExamConfettiPainter(
                        controller.value,
                        colors: [c.amber, c.fynbos, c.kelp],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              container: true,
              liveRegion: true,
              excludeSemantics: true,
              label: 'Exam complete. Well done.',
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.fynbos.withValues(alpha: .10),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 22,
                        color: c.fynbos,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Exam complete.',
                            style: RidgeType.display(24, color: c.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Well done.',
                            style: TextStyle(fontSize: 13, color: c.ink2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Twenty-four small paper flecks, confined to the acknowledgement card.
class ExamConfettiPainter extends CustomPainter {
  const ExamConfettiPainter(this.progress, {required this.colors});

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;

    final paint = Paint();
    for (var i = 0; i < 24; i++) {
      final t = ((progress - (i % 4) * .025) / .9).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      final left = i.isEven;
      final origin = Offset(size.width * (left ? .10 : .90), size.height * .24);
      final reach = size.width * (.22 + (i * 7 % 13) * .025);
      final travel = (1 - math.pow(1 - t, 3)).toDouble();
      final x = origin.dx + (left ? 1 : -1) * reach * travel;
      final y = origin.dy - (24 + i * 11 % 42) * t + 115 * t * t;
      final opacity =
          (math.min(t * 8, 1) * math.pow(1 - t, 1.3)).toDouble() * .8;
      paint.color = colors[i % colors.length].withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(i * 1.7 + t * math.pi * (left ? 2 : -2));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: i % 3 == 0 ? 7 : 4,
            height: 2.5,
          ),
          const Radius.circular(.6),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ExamConfettiPainter old) =>
      old.progress != progress || old.colors != colors;
}
