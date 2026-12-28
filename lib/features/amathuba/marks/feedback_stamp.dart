import 'package:material_ui/material_ui.dart';

import '../../../data/campus/subjects.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/components/ridge_cover.dart';
import '../../../ui/landscape/subjects/subject_painter.dart';

/// The stamp on a lecturer's letter: the subject of the course on its own
/// pigment, with the edge of a stamp and the post office's waves over it.
///
/// It is decoration. Who wrote the letter is not known, so it says nothing.
class FeedbackStamp extends StatelessWidget {
  const FeedbackStamp(this.seed, {super.key});

  /// What the course's pigment is chosen by.
  final String seed;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = c.coursePaint(seed);
    final subject = Subject.of(seed);
    final night = context.isNight;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: 96,
          height: 68,
          child: Stack(
            children: [
              Positioned(
                right: 2,
                top: 0,
                width: 56,
                height: 64,
                child: Transform.rotate(
                  angle: .045,
                  child: CustomPaint(
                    painter: _StampPaper(
                      paper: night ? c.ink : c.surface,
                      shade: Colors.black.withValues(alpha: night ? .32 : .16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: ClipRect(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox.square(
                            dimension: 60,
                            child: CustomPaint(
                              painter: subject == null
                                  ? SubjectRidgePainter(
                                      paint.solid,
                                      RidgeCover.cropFor(seed),
                                      dark: night,
                                    )
                                  : SubjectPainter(
                                      subject,
                                      variant: subject.variantOf(seed),
                                      ground: paint.solid,
                                      dark: night,
                                    ) as CustomPainter,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _Postmark(c.ink.withValues(alpha: .5)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// White paper with the holes of the sheet it was torn from.
class _StampPaper extends CustomPainter {
  const _StampPaper({required this.paper, required this.shade});

  final Color paper, shade;

  @override
  void paint(Canvas canvas, Size size) {
    const hole = 1.75, gap = 5.2;
    final holes = Path();
    void row(double long, Offset Function(double at) place) {
      final many = (long / gap).round();
      for (var i = 0; i <= many; i++) {
        holes.addOval(
          Rect.fromCircle(center: place(long * i / many), radius: hole),
        );
      }
    }

    row(size.width, (at) => Offset(at, 0));
    row(size.width, (at) => Offset(at, size.height));
    row(size.height, (at) => Offset(0, at));
    row(size.height, (at) => Offset(size.width, at));
    final stamp = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      holes,
    );
    canvas
      ..drawPath(stamp.shift(const Offset(.6, 1.6)), Paint()..color = shade)
      ..drawPath(stamp.shift(const Offset(0, .6)), Paint()..color = shade)
      ..drawPath(stamp, Paint()..color = paper);
  }

  @override
  bool shouldRepaint(_StampPaper old) =>
      old.paper != paper || old.shade != shade;
}

/// The waves that make a stamp used.
class _Postmark extends CustomPainter {
  const _Postmark(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..color = ink;
    for (var i = 0; i < 4; i++) {
      final y = 26.0 + i * 6.5;
      final wave = Path()..moveTo(2, y + i * .6);
      for (var x = 2.0; x < 58; x += 14) {
        wave
          ..relativeQuadraticBezierTo(3.5, -3.4, 7, 0)
          ..relativeQuadraticBezierTo(3.5, 3.4, 7, 0);
      }
      canvas.drawPath(wave, paint);
    }
  }

  @override
  bool shouldRepaint(_Postmark old) => old.ink != ink;
}
