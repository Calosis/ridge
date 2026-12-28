import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';

/// Names Ridge already uses for services that UCT publishes under another one.
const _names = {
  '34909': 'Libraries',
  '34911': 'Mail',
  '23012': 'Jammie guide',
  '79981': 'Course results',
  '71132': 'Fee account',
  '79608': 'Financial aid',
  '4012': 'Campus map',
};

/// Entries in the UCT menu that have nothing to open in Ridge.
const _silent = {'81747'};

/// One name for a service wherever it is listed or opened.
String serviceName(UctFeature feature) =>
    _names[feature.id] ??
    switch (feature.title
        // Some are called like the file behind them.
        .replaceAll('_', ' ')
        .replaceFirst(RegExp(r'^UCT\s+'), '')) {
      '' => feature.title,
      final name => name[0].toUpperCase() + name.substring(1),
    };

bool serviceOpens(UctFeature feature) => !_silent.contains(feature.id);

/// Shows nothing before the student has signed in: mail, results, fees, the
/// timetable, polls and Amathuba.
bool serviceNeedsAccount(UctFeature feature) => const {
  '34911',
  '79981',
  '71132',
  '3817',
  '76762',
  '71064',
}.contains(feature.id);

typedef ServiceLook = ({IconData icon, RidgeHue hue});

final _looks = <(RegExp, IconData, RidgeHue)>[
  (RegExp('librar'), PhosphorIconsDuotone.books, RidgeHue.kelp),
  (
    RegExp('mail|outlook'),
    PhosphorIconsDuotone.envelopeSimple,
    RidgeHue.atlantic,
  ),
  (
    RegExp('amathuba|learning'),
    PhosphorIconsDuotone.graduationCap,
    RidgeHue.erica,
  ),
  (RegExp('result|grade'), PhosphorIconsDuotone.certificate, RidgeHue.erica),
  (RegExp('exam'), PhosphorIconsDuotone.exam, RidgeHue.erica),
  (
    RegExp('financ|fee|fund|bursar'),
    PhosphorIconsDuotone.handCoins,
    RidgeHue.fynbos,
  ),
  (RegExp('career|job'), PhosphorIconsDuotone.briefcase, RidgeHue.atlantic),
  (RegExp('shuttle|jammie'), PhosphorIconsDuotone.bus, RidgeHue.fynbos),
  (
    RegExp('safety|protection|emergency'),
    PhosphorIconsDuotone.shieldCheck,
    RidgeHue.disa,
  ),
  (
    RegExp('wellness|health|counsel'),
    PhosphorIconsDuotone.heartbeat,
    RidgeHue.protea,
  ),
  (RegExp('card'), PhosphorIconsDuotone.identificationCard, RidgeHue.restio),
  (RegExp('radio'), PhosphorIconsDuotone.radio, RidgeHue.disa),
  (RegExp('news'), PhosphorIconsDuotone.newspaper, RidgeHue.atlantic),
  (
    RegExp('poll|survey'),
    PhosphorIconsDuotone.chartBarHorizontal,
    RidgeHue.protea,
  ),
  (
    RegExp('club|societ|sport'),
    PhosphorIconsDuotone.usersThree,
    RidgeHue.fynbos,
  ),
  (RegExp('writing'), PhosphorIconsDuotone.penNib, RidgeHue.restio),
  (
    RegExp('book|resource'),
    PhosphorIconsDuotone.calendarCheck,
    RidgeHue.atlantic,
  ),
  (
    RegExp('event|timetable|calendar'),
    PhosphorIconsDuotone.calendarStar,
    RidgeHue.disa,
  ),
  (RegExp('chat'), PhosphorIconsDuotone.chatCircleDots, RidgeHue.kelp),
  (
    RegExp('report|oic|discriminat'),
    PhosphorIconsDuotone.handHeart,
    RidgeHue.protea,
  ),
  (RegExp('map'), PhosphorIconsDuotone.mapTrifold, RidgeHue.protea),
  (RegExp('welcome|new to'), PhosphorIconsDuotone.compass, RidgeHue.restio),
];

/// The mark a service carries when it is shown as a tile.
ServiceLook serviceLook(UctFeature feature) {
  final name = '${serviceName(feature)} ${feature.title}'.toLowerCase();
  for (final (pattern, icon, hue) in _looks) {
    if (pattern.hasMatch(name)) return (icon: icon, hue: hue);
  }
  return (
    icon: PhosphorIconsDuotone.squaresFour,
    hue: RidgeColors.hueFor(feature.id),
  );
}
