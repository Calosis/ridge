import 'package:flutter/widgets.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/clubs/club_lists.dart';
import '../../data/clubs/club_models.dart';
import '../../theme/ridge_theme.dart';

/// The pigment of a kind of club: its banner, its page, its buttons.
RidgeHue clubHue(ClubKind kind) => switch (kind) {
  ClubKind.sport => RidgeHue.fynbos,
  ClubKind.academic => RidgeHue.atlantic,
  ClubKind.faith => RidgeHue.erica,
  ClubKind.culture => RidgeHue.disa,
  ClubKind.politics => RidgeHue.protea,
  ClubKind.interest => RidgeHue.kelp,
  ClubKind.agency => RidgeHue.restio,
  ClubKind.other => RidgeHue.atlantic,
};

IconData kindGlyph(ClubKind kind) => switch (kind) {
  ClubKind.sport => PhosphorIconsDuotone.volleyball,
  ClubKind.academic => PhosphorIconsDuotone.graduationCap,
  ClubKind.faith => PhosphorIconsDuotone.handsPraying,
  ClubKind.culture => PhosphorIconsDuotone.globeHemisphereEast,
  ClubKind.politics => PhosphorIconsDuotone.megaphone,
  ClubKind.interest => PhosphorIconsDuotone.sparkle,
  ClubKind.agency => PhosphorIconsDuotone.handHeart,
  ClubKind.other => PhosphorIconsDuotone.usersThree,
};

/// What a club's name says it is about. The first that fits, so the narrower
/// word stands before the wider one.
final _glyphs = <(RegExp, IconData)>[
  for (final (words, icon) in const [
    // Sport
    ('archery', PhosphorIconsDuotone.target),
    ('athletic|running', PhosphorIconsDuotone.personSimpleRun),
    ('badminton|squash|racquet|racket', PhosphorIconsDuotone.racquet),
    ('basketball|netball', PhosphorIconsDuotone.basketball),
    ('cheerlead', PhosphorIconsDuotone.megaphoneSimple),
    ('chess', PhosphorIconsDuotone.crown),
    ('cricket', PhosphorIconsDuotone.cricket),
    ('cycl|bike', PhosphorIconsDuotone.personSimpleBike),
    ('e-?sport|gaming|gamers|genshiken', PhosphorIconsDuotone.gameController),
    ('fencing', PhosphorIconsDuotone.sword),
    ('fitness|gym\\b', PhosphorIconsDuotone.barbell),
    ('gymnast', PhosphorIconsDuotone.personArmsSpread),
    ('football|soccer', PhosphorIconsDuotone.soccerBall),
    ('rugby', PhosphorIconsDuotone.football),
    ('golf', PhosphorIconsDuotone.golf),
    ('hockey', PhosphorIconsDuotone.hockey),
    (
      'ju-?\\s?ji?i?t?su|judo|karate|taekwondo|tai.?chi|capoeira',
      PhosphorIconsDuotone.personSimpleTaiChi,
    ),
    ('kickbox|boxing', PhosphorIconsDuotone.boxingGlove),
    ('mountain|hiking', PhosphorIconsDuotone.mountains),
    ('para-?\\s?sport', PhosphorIconsDuotone.medal),
    ('rowing|canoe', PhosphorIconsDuotone.boat),
    ('pool\\b|snooker', PhosphorIconsDuotone.numberCircleEight),
    ('surf', PhosphorIconsDuotone.waves),
    ('underwater|diving', PhosphorIconsDuotone.goggles),
    ('water.?polo', PhosphorIconsDuotone.swimmingPool),
    ('swim', PhosphorIconsDuotone.personSimpleSwim),
    ('table tennis', PhosphorIconsDuotone.pingPong),
    ('tennis', PhosphorIconsDuotone.tennisBall),
    ('frisbee|ultimate', PhosphorIconsDuotone.disc),
    ('volleyball', PhosphorIconsDuotone.volleyball),
    ('yacht|sail', PhosphorIconsDuotone.sailboat),
    // Science and the professions
    ('astronom|space', PhosphorIconsDuotone.planet),
    ('artificial|robot', PhosphorIconsDuotone.robot),
    ('developer|computer|coding', PhosphorIconsDuotone.code),
    ('electric|electronic', PhosphorIconsDuotone.lightning),
    ('mechan|saimech|engineer', PhosphorIconsDuotone.gear),
    ('math|actuar', PhosphorIconsDuotone.mathOperations),
    ('stats|statistic', PhosphorIconsDuotone.chartScatter),
    ('biolog', PhosphorIconsDuotone.dna),
    ('cardiac', PhosphorIconsDuotone.heartbeat),
    ('surgical|medic|physio|health', PhosphorIconsDuotone.stethoscope),
    ('psycholog', PhosphorIconsDuotone.brain),
    ('law|legal|moot|justice', PhosphorIconsDuotone.scales),
    ('building|built|property|habitat', PhosphorIconsDuotone.buildings),
    ('securities|invest', PhosphorIconsDuotone.chartLineUp),
    ('marketing', PhosphorIconsDuotone.presentationChart),
    ('consult|management|enactus', PhosphorIconsDuotone.briefcase),
    ('entrepreneur', PhosphorIconsDuotone.rocket),
    ('research', PhosphorIconsDuotone.microscope),
    // Everything else students get together for
    ('choir|choral|sonatur', PhosphorIconsDuotone.musicNotes),
    ('dj.?s\\b|production', PhosphorIconsDuotone.headphones),
    ('danc|ballroom', PhosphorIconsDuotone.personSimpleTaiChi),
    ('debat', PhosphorIconsDuotone.chatsCircle),
    ('film', PhosphorIconsDuotone.filmSlate),
    ('photo', PhosphorIconsDuotone.camera),
    ('poet|writ', PhosphorIconsDuotone.feather),
    ('history|book', PhosphorIconsDuotone.bookOpen),
    ('fashion', PhosphorIconsDuotone.coatHanger),
    ('wine', PhosphorIconsDuotone.wine),
    ('bird', PhosphorIconsDuotone.bird),
    ('animal', PhosphorIconsDuotone.pawPrint),
    ('green|climate', PhosphorIconsDuotone.leaf),
    ('veg', PhosphorIconsDuotone.carrot),
    ('rainbow|pride', PhosphorIconsDuotone.rainbow),
    ('ted', PhosphorIconsDuotone.microphoneStage),
    ('radio', PhosphorIconsDuotone.radio),
    ('news|globalist', PhosphorIconsDuotone.newspaper),
    ('teach|education|skills', PhosphorIconsDuotone.chalkboardTeacher),
  ])
    (RegExp('\\b(?:$words)', caseSensitive: false), icon),
];

/// The symbols of a faith, and only where a society's own name has the word. A
/// wrong one would be worse than none.
final _faiths = <(RegExp, IconData)>[
  for (final (words, icon) in const [
    ('muslim|islam', PhosphorIconsDuotone.starAndCrescent),
    ('jewish', PhosphorIconsDuotone.starOfDavid),
    ('church', PhosphorIconsDuotone.church),
    ('christians?\\b', PhosphorIconsDuotone.cross),
  ])
    (RegExp('\\b(?:$words)', caseSensitive: false), icon),
];

/// The picture on a club's banner. Null when its name does not say it plainly:
/// then the banner shows [clubLetter]. A country, a culture or a party always
/// has its letter.
IconData? clubGlyph(Club club) {
  final known = switch (club.kind) {
    ClubKind.culture || ClubKind.politics => const <(RegExp, IconData)>[],
    ClubKind.faith => _faiths,
    _ => _glyphs,
  };
  for (final (words, icon) in known) {
    if (words.hasMatch(club.name)) return icon;
  }
  return null;
}

/// The letter a student would look it up under.
String clubLetter(Club club) {
  final name = sortName(club);
  return name.isEmpty ? '' : name.characters.first.toUpperCase();
}
