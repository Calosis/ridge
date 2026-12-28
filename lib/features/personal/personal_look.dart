import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/personal/personal_models.dart';
import '../../theme/ridge_theme.dart';

/// What UCT publishes is printed: solid pigment. What the student adds is
/// pencilled in: the same pigment as strokes on paper, inside a drawn line. In
/// the list of a day both are the same sheet, and an entry has a picture of what
/// it is, see [personalIcon], where a class has the letters of its course. The
/// two stay apart without their colours, by day and by night.

RidgeHue _hueOf(PersonalKind kind) => switch (kind) {
  PersonalKind.event => RidgeHue.kelp,
  PersonalKind.tutorial => RidgeHue.erica,
  PersonalKind.work => RidgeHue.disa,
  PersonalKind.sport => RidgeHue.fynbos,
  PersonalKind.study => RidgeHue.restio,
};

/// The pigment an entry gets when the student has not picked one: its
/// course's, or else its kind's.
RidgeHue personalHue(PersonalEntry entry) => switch (entry.hue) {
  final hue? => RidgeHue.values[hue.index],
  null when entry.courseCode.isNotEmpty => RidgeColors.hueFor(entry.courseCode),
  null => _hueOf(entry.kind),
};

RidgePaint personalPaintOf(BuildContext context, PersonalEntry entry) =>
    context.rc.paint(personalHue(entry));

RidgePaint personalPaint(BuildContext context, PersonalOccurrence item) =>
    personalPaintOf(context, item.entry);

/// Ridge has painted all of these.
IconData personalIcon(PersonalKind kind) => switch (kind) {
  PersonalKind.event => PhosphorIconsRegular.pencilSimpleLine,
  PersonalKind.tutorial => PhosphorIconsRegular.chalkboardTeacher,
  PersonalKind.work => PhosphorIconsRegular.briefcase,
  PersonalKind.sport => PhosphorIconsRegular.personSimpleRun,
  PersonalKind.study => PhosphorIconsRegular.bookOpen,
};

/// Fills [area] with pencil strokes that lean the way a right hand draws.
/// They wander a little, always in the same places.
void paintPencil(
  Canvas canvas,
  Path area,
  Paint pencil, {
  double spacing = 6.5,
}) {
  final box = area.getBounds();
  if (box.isEmpty) return;

  canvas
    ..save()
    ..clipPath(area);
  final lean = box.height * .9;
  var x = box.left - lean;
  for (var i = 0; x < box.right; i++) {
    final wander = math.sin(i * 12.9898) * spacing * .16;
    canvas.drawLine(
      Offset(x + wander, box.bottom + 2),
      Offset(x + lean - wander, box.top - 2),
      pencil,
    );
    x += spacing + math.sin(i * 4.1) * spacing * .12;
  }
  canvas.restore();
}

/// The face of an entry in the week grid. Text on it is ink, not the pigment's
/// `onSolid`. The strokes are strongest at the leading edge and fade under the
/// words, so they need no extra margin.
Decoration pencilBlock(
  BuildContext context,
  RidgePaint paint, {
  bool past = false,
}) => PencilDecoration(
  paper: context.rc.surface,
  tone: past ? context.rc.ink3 : paint.tone,
  strength: past
      ? .3
      : context.isNight
      ? .62
      : .7,
);

/// Paper with pencil on it, inside a drawn line.
@immutable
class PencilDecoration extends Decoration {
  const PencilDecoration({
    required this.paper,
    required this.tone,
    this.strength = .7,
    this.radius = RidgeRadius.tile,
    this.reach = 46,
    this.spacing = 6.5,
  });

  final Color paper;
  final Color tone;

  /// How hard the pencil presses at the leading edge.
  final double strength;
  final double radius;

  /// How far in from the leading edge the strokes fade.
  final double reach;
  final double spacing;

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      ridgeShape(radius).getOuterPath(rect, textDirection: textDirection);

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) =>
      getClipPath(
        Offset.zero & size,
        textDirection ?? TextDirection.ltr,
      ).contains(position);

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _PencilPainter(this);

  @override
  bool operator ==(Object other) =>
      other is PencilDecoration &&
      other.paper == paper &&
      other.tone == tone &&
      other.strength == strength &&
      other.radius == radius &&
      other.reach == reach &&
      other.spacing == spacing;

  @override
  int get hashCode =>
      Object.hash(paper, tone, strength, radius, reach, spacing);
}

class _PencilPainter extends BoxPainter {
  _PencilPainter(this.look);

  final PencilDecoration look;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    final area = look.getClipPath(
      rect,
      configuration.textDirection ?? TextDirection.ltr,
    );
    canvas.drawPath(area, Paint()..color = look.paper);
    double at(double x) => (x / math.max(1, rect.width)).clamp(0, 1).toDouble();
    paintPencil(
      canvas,
      area,
      Paint()
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            look.tone.withValues(alpha: look.strength),
            look.tone.withValues(alpha: look.strength * .24),
            look.tone.withValues(alpha: look.strength * .14),
          ],
          stops: [0, at(look.reach * .28), at(look.reach)],
        ).createShader(rect),
      spacing: look.spacing,
    );
    canvas.drawPath(
      ridgeShape(look.radius - .6).getOuterPath(rect.deflate(.6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = look.tone.withValues(alpha: .75),
    );
  }
}
