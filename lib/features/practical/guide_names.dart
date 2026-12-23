import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// How a subject reads in a list: UCT's heading, or a shorter name where Ridge
/// knows the heading, and a picture for those it knows.
({String title, IconData? icon}) guideName(String heading) {
  for (final (pattern, name, icon) in _known) {
    final match = pattern.firstMatch(heading);
    if (match == null) continue;
    return (title: name ?? _plain(heading), icon: icon);
  }
  return (title: _plain(heading), icon: null);
}

/// "2. Do this:" and "Do this >>" without what only made sense on the page.
String _plain(String heading) => heading
    .replaceFirst(RegExp(r'\s*(?::|>+)\s*$'), '')
    .replaceFirst(RegExp(r'^\d{1,2}\.\s+(?=\S)'), '');

RegExp _on(String pattern) => RegExp(pattern, caseSensitive: false);

/// In this order: the first that matches names the subject.
final _known = <(RegExp, String?, IconData)>[
  // Getting to campus
  (_on(r'^buses'), null, PhosphorIconsDuotone.bus),
  (_on(r'\btaxis?\b'), null, PhosphorIconsDuotone.van),
  (_on(r'^trains?\b'), null, PhosphorIconsDuotone.train),
  (_on(r'^driving in'), null, PhosphorIconsDuotone.car),
  (_on(r'^car ?pooling'), null, PhosphorIconsDuotone.usersThree),
  (_on(r'motorbikes?.*bicycles?'), null, PhosphorIconsDuotone.motorcycle),
  (
    _on(r'^your own two feet|^on foot'),
    'On foot',
    PhosphorIconsDuotone.personSimpleWalk,
  ),

  // Wi-Fi
  (
    _on(r'^step \d: secure your device'),
    'Secure your device first',
    PhosphorIconsDuotone.shieldCheck,
  ),
  (
    _on(r'in one of two ways$'),
    'Set up eduroam',
    PhosphorIconsDuotone.wifiHigh,
  ),
  (
    _on(r'geteduroam app$'),
    'Set up with the geteduroam app',
    PhosphorIconsDuotone.deviceMobile,
  ),
  (_on(r'manually set up'), 'Set up by hand', PhosphorIconsDuotone.wrench),
  (
    _on(r'^step \d: .*eduroam'),
    'Set up eduroam',
    PhosphorIconsDuotone.wifiHigh,
  ),
  (_on(r'\bwindows\b'), null, PhosphorIconsDuotone.windowsLogo),
  (_on(r'\bapple\b'), null, PhosphorIconsDuotone.appleLogo),
  (_on(r'\blinux\b'), null, PhosphorIconsDuotone.linuxLogo),
  (_on(r'^android\b'), null, PhosphorIconsDuotone.androidLogo),

  // Printing
  (
    _on(r'^printing instructions$'),
    'Set up and print',
    PhosphorIconsDuotone.printer,
  ),
  (_on(r'^load credits?\b'), 'Load credit', PhosphorIconsDuotone.wallet),
  (_on(r'^colour printing$'), null, PhosphorIconsDuotone.palette),
  (_on(r'^other services$'), null, PhosphorIconsDuotone.stack),
  (
    _on(r'^(support|get (support|help))$'),
    'Get help',
    PhosphorIconsDuotone.lifebuoy,
  ),

  // Passwords and IT
  (_on(r'^password standards$'), null, PhosphorIconsDuotone.shieldCheck),
  (_on(r'^about passwords'), null, PhosphorIconsDuotone.info),
  (_on(r'^manage your password$'), null, PhosphorIconsDuotone.key),
  (_on(r'^log a call$'), null, PhosphorIconsDuotone.ticket),
  (_on(r'^e-?mail us$'), null, PhosphorIconsDuotone.envelopeSimple),
  (_on(r'^call us$'), null, PhosphorIconsDuotone.phone),
  (_on(r'^locations?$'), null, PhosphorIconsDuotone.mapPin),
  (_on(r'^services offered$'), null, PhosphorIconsDuotone.listBullets),
  (_on(r'^opening (times|hours)$'), null, PhosphorIconsDuotone.clock),

  // Records
  (
    _on(r'\bproof of registration\b'),
    'Proof of registration',
    PhosphorIconsDuotone.sealCheck,
  ),
  (
    _on(r'\bproof of residence\b'),
    'Proof of residence',
    PhosphorIconsDuotone.house,
  ),
  (_on(r'\btranscripts?$'), null, PhosphorIconsDuotone.scroll),
  (_on(r'^course outlines?$'), null, PhosphorIconsDuotone.listBullets),
  (
    _on(r'^payments? and banking details$'),
    'How to pay for these',
    PhosphorIconsDuotone.creditCard,
  ),
  (_on(r'^deferred exam'), null, PhosphorIconsDuotone.calendarX),
  (_on(r'^extra time$'), null, PhosphorIconsDuotone.clockCountdown),
  (_on(r'\bscript recounts?$'), null, PhosphorIconsDuotone.exam),

  // Money
  (
    _on(r'^bank details for payments to student fees? accounts?$'),
    'Pay into your fee account',
    PhosphorIconsDuotone.bank,
  ),
  (_on(r'\binternational students$'), null, PhosphorIconsDuotone.globe),
  (_on(r'\bstudy abroad\b'), null, PhosphorIconsDuotone.airplaneTilt),
  (_on(r'^payment deadlines?$'), null, PhosphorIconsDuotone.calendarDots),
  (_on(r'\bbursar(y|ies)$'), null, PhosphorIconsDuotone.graduationCap),
  (_on(r'\bwithdrawal\b'), null, PhosphorIconsDuotone.signOut),
  (_on(r'\bdropping a course$'), null, PhosphorIconsDuotone.minusCircle),
];
