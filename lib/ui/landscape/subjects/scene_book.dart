import '../../../data/campus/subjects.dart';
import 'scene_heroes.dart';
import 'scene_lands.dart';
import 'scene_paper.dart';
import 'scene_rooms.dart';
import 'scene_things.dart';
import 'scene_workrooms.dart';

/// Which place belongs to a course, and what stands in it.
///
/// Subjects that a student has side by side do not share a room, and each
/// [variant] of a subject has another thing in front. The rest is up to the
/// course itself: which way round the room is, its stretch of the ridge, and
/// how the small things lie.
void paintCourseScene(
  ScenePaper p,
  Subject? subject,
  int variant,
  String letters,
) {
  p.flip = ((p.crop * 96).round() + variant).isOdd;
  switch ((subject, variant)) {
    case (null, _):
      paintLand(p, letters);
    case (Subject.computing, 0):
      paintStudy(p, codeOnScreen, const [
        mug, bookPile, cactus, pencils, headphones, //
      ], rack: true);
    case (Subject.computing, 1):
      paintStudy(p, treeOnScreen, const [
        headphones, plant, mug, bookRow, cactus, //
      ]);
    case (Subject.computing, _):
      paintStudy(
        p,
        chipBoard,
        const [solderReel, pencils, deskLamp, mug, bookPile],
        rack: true,
        foot: ScenePaper.stand,
      );
    case (Subject.informationSystems, 0):
      paintOffice(p, storeAndPhone, const [mug, letterTray, plant, pencils]);
    case (Subject.informationSystems, _):
      paintChartRoom(p, flowSheet, const [phone, mug, bookPile, cactus]);
    case (Subject.mathematics, 0):
      paintClassroom(p, compasses, const [
        abacus, bookPile, apple, pencils, mug, //
      ], chalkGeometry);
    case (Subject.mathematics, 1):
      paintClassroom(p, spiralSheet, const [
        pencils, mug, abacus, bookPile, plant, //
      ], chalkCurve);
    case (Subject.mathematics, _):
      paintClassroom(p, solid, const [
        dice, bookPile, pencils, apple, abacus, //
      ], chalkNets);
    case (Subject.statistics, 0):
      paintChartRoom(p, bellOfBlocks, const [dice, mug, pencils, bookPile]);
    case (Subject.statistics, 1):
      paintChartRoom(p, scatterSheet, const [pencils, dice, mug, plant]);
    case (Subject.statistics, _):
      paintChartRoom(p, pinBoard, const [mug, bookPile, dice, cactus]);
    case (Subject.physics, 0):
      paintInstrumentRoom(p, cradle, const [
        bookPile, pencils, mug, compassNeedle, //
      ]);
    case (Subject.physics, _):
      paintInstrumentRoom(p, prism, const [compassNeedle, bookPile, mug]);
    case (Subject.chemistry, 0):
      paintLaboratory(p, flaskOnFlame, const [
        smallFlask, beaker, molecule, bookPile, //
      ]);
    case (Subject.chemistry, _):
      paintLaboratory(p, tubesInRack, const [
        molecule, beaker, smallFlask, mug, //
      ]);
    case (Subject.biology, 0):
      paintLifeRoom(p, microscope, const [dish, seedling, tubeStand, bookPile]);
    case (Subject.biology, _):
      paintLifeRoom(p, fernUnderGlass, const [
        seedling, dish, pencils, bookRow, //
      ]);
    case (Subject.cells, _):
      paintLifeRoom(p, helix, const [tubeStand, dish, seedling, mug]);
    case (Subject.geography, _):
      paintMapRoom(p, globe, const [compassNeedle, mapRolls, bookPile, plant]);
    case (Subject.geology, _):
      paintStrata(p);
    case (Subject.oceans, _):
      paintSea(p);
    case (Subject.archaeology, _):
      paintDigSite(p);
    case (Subject.astronomy, _):
      paintNightHill(p);
    case (Subject.health, 0):
      paintPractice(p, coatAndStethoscope, const [
        pillBox, gauze, plant, bookPile, //
      ]);
    case (Subject.health, 1):
      paintPractice(p, monitor, const [gauze, pillBox, plant, mug]);
    case (Subject.health, _):
      paintPractice(p, medicine, const [gauze, plant, letterTray, bookPile]);
    case (Subject.psychology, 0):
      paintConsultingRoom(p, bust, const [bookPile, plant, clock, mug]);
    case (Subject.psychology, _):
      paintConsultingRoom(p, inkBlot, const [mug, clock, bookRow, plant]);
    case (Subject.accounting, 0):
      paintOffice(p, ledger, const [fewCoins, mug, pencils, deskLamp]);
    case (Subject.accounting, _):
      paintOffice(p, calculator, const [letterTray, pencils, fewCoins, plant]);
    case (Subject.economics, 0):
      paintStreet(p, curvesInChalk, const [crates, flowerPot, bicycle]);
    case (Subject.economics, _):
      paintStreet(p, marketStall, const [
        crates, bicycle, flowerPot, //
      ], flags: true);
    case (Subject.finance, 0):
      paintVault(p, coins, const [letterTray, deskLamp, pencils, phone]);
    case (Subject.finance, _):
      paintStudy(p, pricesOnScreen, const [
        mug, phone, letterTray, plant, pencils, //
      ], city: true);
    case (Subject.management, 0):
      paintOffice(p, bag, const [
        phone, plant, mug, letterTray, //
      ], files: false);
    case (Subject.management, _):
      paintOffice(p, notesBoard, const [
        mug, pencils, phone, plant, //
      ], files: false);
    case (Subject.law, 0):
      paintChamber(p, scalesOfLaw, const [lawBooks, candleLamp, inkwell, mug]);
    case (Subject.law, 1):
      paintLibrary(p, statutes, const [
        candleLamp, inkwell, mug, letterTray, //
      ], reports: true);
    case (Subject.law, _):
      paintPanelledRoom(p, contract, const [
        inkwell, candleLamp, lawBooks, clock, //
      ]);
    case (Subject.mechanicalEngineering, _):
      paintWorkshop(p, gears, const [oilCan, bolts, helmet, mug]);
    case (Subject.civilEngineering, _):
      paintGorge(p);
    case (Subject.electricalEngineering, _):
      paintPowerLine(p);
    case (Subject.chemicalEngineering, _):
      paintPlantSite(p);
    case (Subject.construction, _):
      paintBuildingSite(p);
    case (Subject.architecture, _):
      paintDrawingOffice(p, drawingTable, const [
        smallHouse, pencils, mapRolls, deskLamp, //
      ]);
    case (Subject.languages, 0):
      paintLibrary(p, typewriter, const [mug, candleLamp, bookPile, pencils]);
    case (Subject.languages, _):
      paintStreet(p, talkBoards, const [flowerPot, bicycle, crates]);
    case (Subject.history, _):
      paintLibrary(p, hourglass, const [
        smallGlobe,
        bookPile,
        candleLamp,
        clock,
      ]);
    case (Subject.politics, _):
      paintChamber(p, ballotBox, const [
        pencils, letterTray, clock, plant, //
      ], books: false);
    case (Subject.society, _):
      paintStreet(p, paperPeople, const [
        flowerPot,
        bicycle,
        crates,
      ], flags: true);
    case (Subject.philosophy, _):
      paintColonnade(p, impossible, const [
        bookPile,
        stonePieces,
        plant,
        inkwell,
      ]);
    case (Subject.education, _):
      paintSchoolRoom(p, schoolBoard, const [
        apple,
        abacus,
        smallGlobe,
        pencils,
      ]);
    case (Subject.libraries, _):
      paintLibrary(p, bookTrolley, const [plant, mug, candleLamp, bookPile]);
    case (Subject.art, _):
      paintStudio(p, canvasOnEasel, const [brushes, paintPots, plant, stool]);
    case (Subject.music, 0):
      paintStageHall(p, grandPiano, const [stool]);
    case (Subject.music, _):
      paintStageHall(p, marimba, const [metronome, stool]);
    case (Subject.stage, _):
      paintStageHall(p, chair, const [bookPile]);
    case (Subject.media, _):
      paintFilmStudio(p, filmCamera, const [clapper, stool]);
  }
}
