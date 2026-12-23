import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../../core/exam_celebrations.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';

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

/// The way up the mountain, once, after the sheet finishes entering: a path
/// climbs to the table, a flag is planted and the sun comes up behind it.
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

    final paint = context.rc.coursePaint(widget.event.courseCode);
    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.l),
      child: Semantics(
        container: true,
        liveRegion: true,
        excludeSemantics: true,
        label: 'Exam complete. Well done.',
        child: RepaintBoundary(
          key: const ValueKey('exam-completion-moment'),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.card)),
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, child) => CustomPaint(
                key: const ValueKey('exam-summit'),
                painter: ExamSummitPainter(
                  controller.value,
                  pigment: paint,
                  sun: context.rc.sun,
                ),
                child: child,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  RidgeSpace.l,
                  ExamSummitPainter.sky + 12,
                  RidgeSpace.l,
                  RidgeSpace.l,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Exam complete.',
                      style: context.type.heading.copyWith(
                        color: paint.onSolid,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Well done.',
                      style: context.type.body.copyWith(color: paint.onSolid2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Table Mountain in the course's own pigment. At 1 the climb is over and the
/// picture is still.
class ExamSummitPainter extends CustomPainter {
  const ExamSummitPainter(
    this.progress, {
    required this.pigment,
    required this.sun,
  });

  /// Height of the picture above the words.
  static const sky = 108.0;

  final double progress;
  final RidgePaint pigment;
  final Color sun;

  @override
  void paint(Canvas canvas, Size size) {
    double phase(double from, double to, Curve curve) =>
        Interval(from, to, curve: curve).transform(progress.clamp(0, 1));

    canvas.drawRect(Offset.zero & size, Paint()..color = pigment.wash);

    final rise = phase(.35, 1, RidgeMotion.enter);
    canvas.drawCircle(
      Offset(size.width * .8, 96 - 60 * rise),
      19,
      Paint()..color = sun,
    );

    final scale = Matrix4.diagonal3Values(size.width / 400, .92, 1)
      ..setTranslationRaw(0, 28, 0);
    final ridge = mountainContour().transform(scale.storage);
    final body = Path.from(ridge)
      ..lineTo(size.width + 20, size.height)
      ..lineTo(-20, size.height)
      ..close();
    canvas.drawPath(body, Paint()..color = pigment.solid);

    // The path follows the skyline to the middle of the table.
    final skyline = ridge.computeMetrics().first;
    final summit = _lengthAt(skyline, size.width * .62);
    final climbed = summit * phase(0, .62, Curves.easeInOutCubic);
    canvas.drawPath(
      skyline.extractPath(0, climbed),
      Paint()
        ..color = pigment.onSolid
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final planted = phase(.58, .82, RidgeMotion.settle);
    if (planted <= 0) return;
    final foot = skyline.getTangentForOffset(summit)!.position;
    final top = foot.translate(0, -24 * planted);
    canvas
      ..drawLine(
        foot,
        top,
        Paint()
          ..color = pigment.tone
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      )
      ..drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..lineTo(top.dx + 15 * planted, top.dy + 5)
          ..lineTo(top.dx, top.dy + 10 * planted)
          ..close(),
        Paint()..color = pigment.tone,
      );
  }

  /// Distance along the skyline, which only ever runs to the right.
  static double _lengthAt(PathMetric skyline, double x) {
    var low = 0.0, high = skyline.length;
    for (var i = 0; i < 18; i++) {
      final middle = (low + high) / 2;
      if (skyline.getTangentForOffset(middle)!.position.dx < x) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  @override
  bool shouldRepaint(ExamSummitPainter old) =>
      old.progress != progress || old.pigment != pigment || old.sun != sun;
}
