import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../shuttles/shuttle_components.dart';
import 'ridge_notice.dart';

/// Navy and cream on what UCT itself sends. The hues belong to courses and
/// routes, and one course in seven is blue.
RidgePaint uctNoticePaint(RidgeColors c) => RidgePaint(
  solid: c.primary,
  onSolid: c.onPrimary,
  tone: c.link,
  wash: c.washOf(c.link),
);

/// The same sender over a whole page, where cream would glare at night.
RidgePaint uctPagePaint(BuildContext context) => context.isNight
    ? RidgePaint(
        solid: context.rc.raised,
        onSolid: context.rc.ink,
        tone: context.rc.link,
        wash: context.rc.washOf(context.rc.link),
      )
    : uctNoticePaint(context.rc);

const uctNoticeIcon = PhosphorIconsFill.bank;
const jammieNoticeIcon = PhosphorIconsFill.bus;

/// The sender at a glance: a pigment, a mark, and a word for what it is.
@immutable
class NoticeLook {
  const NoticeLook({
    required this.paint,
    required this.icon,
    required this.seed,
    this.word,
  });

  factory NoticeLook.of(BuildContext context, RidgeNotice notice) {
    final c = context.rc;
    return switch (notice.kind) {
      NoticeKind.official => NoticeLook(
        paint: uctNoticePaint(c),
        icon: uctNoticeIcon,
        seed: 'uct',
      ),
      NoticeKind.announcement => NoticeLook(
        paint: c.coursePaint(notice.from),
        icon: PhosphorIconsFill.megaphoneSimple,
        seed: notice.from,
        word: 'Announcement',
      ),
      NoticeKind.mark => NoticeLook(
        paint: c.coursePaint(notice.from),
        icon: PhosphorIconsFill.exam,
        seed: notice.from,
        word: 'Mark',
      ),
      NoticeKind.overdue => NoticeLook(
        paint: RidgePaint(
          solid: RidgeColors.safetyRed,
          tone: c.signal,
          wash: c.washOf(c.signal),
        ),
        icon: PhosphorIconsFill.hourglassLow,
        seed: notice.from,
      ),
      NoticeKind.timetable => NoticeLook(
        paint: jammieNoticePaint(context, notice.item as JammieNotice),
        icon: jammieNoticeIcon,
        seed: 'jammie',
        word: 'Timetable',
      ),
    };
  }

  final RidgePaint paint;
  final IconData icon;

  /// Chooses the stretch of ridge on the stamp, the same as on that course's
  /// cover.
  final String seed;

  /// What kind of thing it is, where the sender alone does not say.
  final String? word;
}

/// One route keeps its own pigment. A note on several has the Jammie's.
RidgePaint jammieNoticePaint(BuildContext context, JammieNotice notice) =>
    notice.routes.length == 1
    ? jammiePaint(context, notice.routes.single.number)
    : context.rc.paint(RidgeHue.kelp);

/// The stamp on a notice. It is freshly printed while the notice is unread; a
/// postmark runs across the faded paper once it has been read.
class NoticeStamp extends StatelessWidget {
  const NoticeStamp(this.look, {super.key, required this.unread});

  final NoticeLook look;
  final bool unread;

  static const _width = 44.0, _height = _width * 1.18;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = look.paint;
    // Neutral at rest, so that a page of old notices is quiet.
    final paper = context.isNight ? c.raised : c.sunk;
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: unread ? 0 : 1),
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.emphasized,
        curve: RidgeMotion.curve,
        builder: (context, read, child) => CustomPaint(
          size: const Size(_width, _height),
          painter: _StampPainter(
            ink: Color.lerp(paint.solid, paper, read)!,
            line: Color.lerp(
              paint.onSolid.withValues(alpha: .55),
              c.ink3.withValues(alpha: .35),
              read,
            )!,
            postmark: c.ink3.withValues(alpha: .6),
            read: read,
            crop: RidgeCover.cropFor(look.seed),
          ),
          child: SizedBox(
            width: _width,
            height: _height,
            child: Padding(
              padding: const EdgeInsets.only(bottom: _width * .06),
              child: Icon(
                look.icon,
                size: _width * .46,
                color: Color.lerp(paint.onSolid, paint.tone, read),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  const _StampPainter({
    required this.ink,
    required this.line,
    required this.postmark,
    required this.read,
    required this.crop,
  });

  final Color ink;
  final Color line;
  final Color postmark;

  /// 0 fresh, 1 postmarked.
  final double read;
  final double crop;

  /// Every stamp in a list has the same outline.
  static Size? _size;
  static late Path _outline;

  static Path _perforated(Size size) {
    final path = Path()..moveTo(0, 0);
    void edge(Offset from, Offset to, int teeth) {
      final step = (to - from) / (teeth * 2 + 1).toDouble();
      final radius = Radius.circular(step.distance / 2);
      var at = from;
      for (var i = 0; i < teeth; i++) {
        at += step;
        path.lineTo(at.dx, at.dy);
        at += step;
        path.arcToPoint(at, radius: radius, clockwise: false);
      }
      path.lineTo(to.dx, to.dy);
    }

    final w = size.width, h = size.height;
    final across = math.max(4, (w / 7).round());
    final down = math.max(5, (h / 7).round());
    edge(Offset.zero, Offset(w, 0), across);
    edge(Offset(w, 0), Offset(w, h), down);
    edge(Offset(w, h), Offset(0, h), across);
    edge(Offset(0, h), Offset.zero, down);
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_size != size) {
      _size = size;
      _outline = _perforated(size);
    }
    canvas.drawPath(_outline, Paint()..color = ink);

    final frame = (Offset.zero & size).deflate(size.width * .11);
    if (read < 1) {
      canvas
        ..save()
        ..clipRect(frame);
      RidgeCutPaper(ink, crop).paint(canvas, size);
      canvas.restore();
    }
    canvas.drawRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = line,
    );
    if (read > 0) _cancel(canvas, size);
  }

  /// Three waves, drawn from left to right as the notice is put away.
  void _cancel(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = postmark;
    final from = size.width * .42;
    final length = size.width * .72 * read;
    final wave = size.width * .24;
    for (var i = 0; i < 3; i++) {
      final y = size.height * (.70 + i * .085);
      final path = Path()..moveTo(from, y);
      for (var x = 0.0; x < length; x += 2) {
        path.lineTo(from + x, y + math.sin(x / wave * math.pi * 2) * 1.5);
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(covariant _StampPainter old) =>
      old.ink != ink ||
      old.line != line ||
      old.postmark != postmark ||
      old.read != read ||
      old.crop != crop;
}
