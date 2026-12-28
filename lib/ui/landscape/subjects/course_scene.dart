import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/campus/subjects.dart';
import '../../../theme/ridge_theme.dart';
import '../../components/ridge_cover.dart';
import '../art_cache.dart';
import 'scene_book.dart';
import 'scene_paper.dart';

/// The world of a course, painted in its pigment: a place that belongs to its
/// subject, with the things of the subject large in front and the ridge behind.
///
/// It fills the room it is given, at any width. [words] at the top stay a plain
/// wall for a title, and [front] at the bottom is the plain front of the table,
/// for one line of words or buttons. On both, write in `paint.onSolid` of the
/// course's pigment. What is between them is the picture. It needs about 70 to
/// stand well, and shrinks or crops with less.
///
/// The same course has the same scene everywhere. One whose subject nobody can
/// tell has the ridge with the letters of its code. Drawn once for each size,
/// then only moved. For a screen reader it is decoration.
class CourseScene extends StatelessWidget {
  const CourseScene(
    this.courseCode, {
    super.key,
    this.words = 0,
    this.front = 0,
  });

  /// "CSC2002S", or whatever `courseSeed` gives.
  final String courseCode;
  final double words;
  final double front;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox.expand(
        child: CustomPaint(
          painter: CourseScenePainter.of(
            context,
            courseCode,
            words: words,
            front: front,
          ),
        ),
      ),
    ),
  );
}

/// What [CourseScene] paints, for a header or a cover that has its own box.
class CourseScenePainter extends CustomPainter {
  const CourseScenePainter({
    required this.subject,
    required this.variant,
    required this.letters,
    required this.crop,
    required this.ground,
    required this.dark,
    this.words = 0,
    this.front = 0,
  });

  factory CourseScenePainter.of(
    BuildContext context,
    String courseCode, {
    double words = 0,
    double front = 0,
  }) {
    final subject = Subject.of(courseCode);
    return CourseScenePainter(
      subject: subject,
      variant: subject?.variantOf(courseCode) ?? 0,
      letters: subject == null ? sceneLetters(courseCode) : '',
      crop: RidgeCover.cropFor(courseCode),
      ground: context.rc.coursePaint(courseCode).solid,
      dark: context.isNight,
      words: words,
      front: front,
    );
  }

  final Subject? subject;

  /// From 0 to [Subject.variants].
  final int variant;

  /// Only for a course without a [subject].
  final String letters;

  /// 0 to 1: its stretch of the ridge, and where its things stand.
  final double crop;

  /// The solid of a pigment.
  final Color ground;
  final bool dark;
  final double words, front;

  /// The courses of a year on their covers, and the header of the open one.
  static final _cache = PictureCache<Object>(40);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final room = math.max(1.0, size.height - words - front);
    // A narrow picture is not as high, so that its things keep their place.
    final scale = math.min(room, size.width * .82) / ScenePaper.edge;
    final wide = (size.width / scale).ceilToDouble();
    final above = ((size.height - front) / scale - ScenePaper.edge)
        .ceilToDouble();
    final below = front / scale;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(0, size.height - front - ScenePaper.edge * scale)
      ..scale(scale)
      ..drawPicture(
        _cache.of(
          (subject, variant, letters, crop, ground, dark, wide, above, below),
          (canvas) => paintCourseScene(
            ScenePaper(
              canvas,
              ground,
              dark: dark,
              wide: wide,
              above: above,
              front: below,
              crop: crop,
            ),
            subject,
            variant,
            letters,
          ),
        ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(CourseScenePainter old) =>
      old.subject != subject ||
      old.variant != variant ||
      old.letters != letters ||
      old.crop != crop ||
      old.ground != ground ||
      old.dark != dark ||
      old.words != words ||
      old.front != front;
}

/// "REL" of "REL1012S", or the first letter of a name.
String sceneLetters(String courseCode) {
  final name = courseCode.trim();
  return (RegExp(r'^[A-Za-z]{3}(?=\d)').stringMatch(name) ??
          (name.isEmpty ? '' : name.characters.first))
      .toUpperCase();
}
