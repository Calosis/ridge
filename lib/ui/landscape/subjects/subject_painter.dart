import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../data/campus/subjects.dart';
import '../art_cache.dart';
import '../ridge_line.dart';
import '../scene_light.dart';
import 'building_subjects.dart';
import 'health_subjects.dart';
import 'number_subjects.dart';
import 'people_subjects.dart';
import 'science_subjects.dart';
import 'subject_paper.dart';
import 'work_subjects.dart';
import 'world_subjects.dart';

/// Two courses with the same picture on the same pigment share one. Enough for
/// all courses of a student.
final _cache = PictureCache<Object>(64);

/// [picture] is [SubjectPaper.side] wide.
void _drawAt(Canvas canvas, Size size, ui.Picture picture) => canvas
  ..save()
  ..clipRect(Offset.zero & size)
  ..scale(size.width / SubjectPaper.side, size.height / SubjectPaper.side)
  ..drawPicture(picture)
  ..restore();

/// The picture of a [subject] on the pigment of a course.
class SubjectPainter extends CustomPainter {
  const SubjectPainter(
    this.subject, {
    required this.variant,
    required this.ground,
    required this.dark,
  });

  final Subject subject;

  /// From 0 to [Subject.variants].
  final int variant;

  /// The solid of a pigment.
  final Color ground;
  final bool dark;

  static void _paint(SubjectPaper p, Subject subject, int variant) =>
      switch ((subject, variant)) {
        (Subject.computing, 0) => paintLaptop(p),
        (Subject.computing, 1) => paintTreeOnScreen(p),
        (Subject.computing, _) => paintChip(p),
        (Subject.informationSystems, 0) => paintStoreAndPhone(p),
        (Subject.informationSystems, _) => paintFlowSheet(p),
        (Subject.mathematics, 0) => paintCompasses(p),
        (Subject.mathematics, 1) => paintSpiral(p),
        (Subject.mathematics, _) => paintSolid(p),
        (Subject.statistics, 0) => paintBell(p),
        (Subject.statistics, 1) => paintScatter(p),
        (Subject.statistics, _) => paintPinBoard(p),
        (Subject.physics, 0) => paintCradle(p),
        (Subject.physics, _) => paintPrism(p),
        (Subject.chemistry, 0) => paintFlask(p),
        (Subject.chemistry, _) => paintTubes(p),
        (Subject.biology, 0) => paintMicroscope(p),
        (Subject.biology, _) => paintHerbarium(p),
        (Subject.accounting, 0) => paintLedger(p),
        (Subject.accounting, _) => paintCalculator(p),
        (Subject.economics, 0) => paintMarket(p),
        (Subject.economics, _) => paintStall(p),
        (Subject.finance, 0) => paintCoins(p),
        (Subject.finance, _) => paintPrices(p),
        (Subject.cells, _) => paintHelix(p),
        (Subject.health, 0) => paintStethoscope(p),
        (Subject.health, 1) => paintHeartbeat(p),
        (Subject.health, _) => paintMedicine(p),
        (Subject.psychology, 0) => paintMind(p),
        (Subject.psychology, _) => paintInkBlot(p),
        (Subject.law, 0) => paintScales(p),
        (Subject.law, 1) => paintLawBooks(p),
        (Subject.law, _) => paintContract(p),
        (Subject.management, 0) => paintBag(p),
        (Subject.management, _) => paintNotes(p),
        (Subject.mechanicalEngineering, _) => paintWheels(p),
        (Subject.civilEngineering, _) => paintBridge(p),
        (Subject.electricalEngineering, _) => paintPylon(p),
        (Subject.chemicalEngineering, _) => paintPlant(p),
        (Subject.construction, _) => paintCrane(p),
        (Subject.architecture, _) => paintPlan(p),
        (Subject.astronomy, _) => paintTelescope(p),
        (Subject.geography, _) => paintGlobe(p),
        (Subject.geology, _) => paintLayers(p),
        (Subject.oceans, _) => paintWhale(p),
        (Subject.archaeology, _) => paintDig(p),
        (Subject.languages, 0) => paintPen(p),
        (Subject.languages, _) => paintTalk(p),
        (Subject.history, _) => paintHourglass(p),
        (Subject.politics, _) => paintBallot(p),
        (Subject.society, _) => paintPaperChain(p),
        (Subject.philosophy, _) => paintImpossible(p),
        (Subject.education, _) => paintBoard(p),
        (Subject.libraries, _) => paintShelf(p),
        (Subject.art, _) => paintPalette(p),
        (Subject.music, 0) => paintPiano(p),
        (Subject.music, _) => paintMarimba(p),
        (Subject.stage, _) => paintStage(p),
        (Subject.media, _) => paintClapper(p),
      };

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _drawAt(
      canvas,
      size,
      _cache.of(
        (subject, variant, ground, dark),
        (canvas) =>
            _paint(SubjectPaper(canvas, ground, dark: dark), subject, variant),
      ),
    );
  }

  @override
  bool shouldRepaint(SubjectPainter old) =>
      old.subject != subject ||
      old.variant != variant ||
      old.ground != ground ||
      old.dark != dark;
}

/// For a course whose subject nobody can tell: its own stretch of the ridge,
/// with the sky above it free for the letters.
class SubjectRidgePainter extends CustomPainter {
  const SubjectRidgePainter(this.ground, this.crop, {required this.dark});

  final Color ground;
  final double crop;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _drawAt(canvas, size, _cache.of((ground, crop, dark), _ridge));
  }

  /// As on a RidgeCover, but the ridge is lower and stands out more.
  void _ridge(Canvas canvas) {
    const side = SubjectPaper.side;
    final paper = SubjectPaper(canvas, ground, dark: dark)..wall();
    for (final (shade, span, top, shift) in const [
      (.16, 1.9, 24.0, .37),
      (.34, 2.4, 36.0, 0.0),
    ]) {
      canvas
        ..save()
        ..translate(-side * (span - 1) * ((crop + shift) % 1), top)
        ..scale(side * span / 400, .34);
      paper.lay(
        mountainContour()
          ..lineTo(410, 220)
          ..lineTo(-10, 220)
          ..close(),
        mixed(ground, Colors.black, shade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(SubjectRidgePainter old) =>
      old.ground != ground || old.crop != crop || old.dark != dark;
}
