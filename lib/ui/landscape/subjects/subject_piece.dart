import 'package:material_ui/material_ui.dart';

import '../../../data/campus/subjects.dart';
import '../../../theme/ridge_theme.dart';
import '../../components/ridge_cover.dart';
import 'subject_painter.dart';

/// Beside a course: a small picture of its subject on the course's own pigment.
///
/// A course whose subject nobody can tell has its stretch of the ridge, with
/// the letters of its code. For a screen reader this is decoration: the row
/// says the words.
class SubjectPiece extends StatelessWidget {
  const SubjectPiece(this.courseCode, {super.key, this.size = 60})
    : assert(size >= 44 && size <= 72);

  /// "CSC2002S". A name without a code gives its first letter.
  final String courseCode;
  final double size;

  /// Beside very large words there is no room for a picture.
  static bool fits(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) < 1.4;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.coursePaint(courseCode);
    final subject = Subject.of(courseCode);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.tile)),
          child: SizedBox.square(
            dimension: size,
            child: subject == null
                ? CustomPaint(
                    painter: SubjectRidgePainter(
                      paint.solid,
                      RidgeCover.cropFor(courseCode),
                      dark: context.isNight,
                    ),
                    child: _Letters(courseCode, color: paint.onSolid),
                  )
                : CustomPaint(
                    painter: SubjectPainter(
                      subject,
                      variant: subject.variantOf(courseCode),
                      ground: paint.solid,
                      dark: context.isNight,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Letters extends StatelessWidget {
  const _Letters(this.course, {required this.color});

  final String course;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final name = course.trim();
    final letters = RegExp(r'^[A-Za-z]{3}(?=\d)').stringMatch(name);
    return Align(
      alignment: const Alignment(0, -.42),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            (letters ?? (name.isEmpty ? '' : name.characters.first))
                .toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: context.type.label.copyWith(color: color),
          ),
        ),
      ),
    );
  }
}
