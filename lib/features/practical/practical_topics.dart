import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/practical_sources.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_navigation.dart';
import 'parking_page.dart';
import 'practical_guide_page.dart';

enum PracticalGroup {
  everyday(''),
  account('Card, password and IT'),
  records('Registration and records'),
  support('Money and support');

  const PracticalGroup(this.title);

  final String title;
}

/// A short answer to look for on the page, by [pattern]: what its first group
/// finds is shown as it is written there. Nothing found, nothing shown.
@immutable
class PracticalFact {
  const PracticalFact(
    this.label,
    this.pattern,
    this.icon, {
    this.wide = false,
    this.typed = false,
  });

  final String label;
  final String pattern;
  final IconData icon;

  /// Too long for half a line: opening hours, an address.
  final bool wide;

  /// To be typed exactly as it stands: the name of a network, a username.
  final bool typed;
}

/// The one thing to do on a page: a link in it whose words match [pattern].
@immutable
class PracticalAction {
  const PracticalAction(this.pattern, {this.verb = ''});

  final String pattern;

  /// In front of the name of a site: "Open". A form has a name of its own.
  final String verb;
}

/// An official page, and the part of it that a guide is about. The patterns
/// match headings; when none does, the whole page is shown.
@immutable
class PracticalPart {
  const PracticalPart(
    this.source, {
    this.label = '',
    this.only,
    this.skip,
    this.first,
    this.open,
    this.leaveOut,
    this.facts = const [],
    this.action,
    this.officeOnly = false,
  });

  final LiveSource<GuideArticle> source;

  /// Its name where a guide lets the student choose between parts.
  final String label;
  final String? only;
  final String? skip;
  final String? first;

  /// The subject most students come for, which stands open. The first one that
  /// can when this is null, none when it is empty.
  final String? open;

  /// Paragraphs that only repeat what the layout shows.
  final String? leaveOut;
  final List<PracticalFact> facts;
  final PracticalAction? action;

  /// Read only for how to reach the office.
  final bool officeOnly;
}

/// Something a student wants to get done. The title finishes "How do I".
@immutable
class PracticalTopic {
  const PracticalTopic(
    this.id,
    this.title,
    this.icon,
    this.hue,
    this.group, {
    this.parts = const [],
    this.choose = false,
    this.jammie = false,
    this.also = const [],
    this.words = '',
  });

  final String id;
  final String title;
  final IconData icon;
  final RidgeHue hue;
  final PracticalGroup group;
  final List<PracticalPart> parts;

  /// The parts are alternatives, such as one per kind of phone.
  final bool choose;

  /// Starts with the way to Ridge's own Jammie page.
  final bool jammie;

  /// Guides that go with it.
  final List<String> also;

  /// What else a student may search for.
  final String words;
}

/// The login UCT's own Wi-Fi pages ask for.
const _wifiFacts = [
  PracticalFact(
    'Network',
    r'\b(eduroam)\b',
    PhosphorIconsDuotone.wifiHigh,
    typed: true,
  ),
  PracticalFact(
    'Password',
    r'\b(UCT network password)\b',
    PhosphorIconsDuotone.lockKey,
  ),
  PracticalFact(
    'Username',
    r'(username@[\w.]*\w)',
    PhosphorIconsDuotone.user,
    wide: true,
    typed: true,
  ),
];

/// "You need to first secure your device and then set up a connection": the
/// two subjects below say so themselves.
const _wifiRepeats =
    r'^to set up your connection to eduroam, you need to first';

const practicalTopics = [
  PracticalTopic(
    'wifi',
    'Get onto the Wi-Fi',
    PhosphorIconsDuotone.wifiHigh,
    RidgeHue.atlantic,
    PracticalGroup.everyday,
    choose: true,
    parts: [
      PracticalPart(
        wifiAndroidGuide,
        label: 'Android',
        facts: _wifiFacts,
        leaveOut: _wifiRepeats,
      ),
      PracticalPart(
        wifiAppleGuide,
        label: 'iPhone',
        facts: _wifiFacts,
        leaveOut: _wifiRepeats,
      ),
      PracticalPart(
        wifiLaptopGuide,
        label: 'Laptop',
        skip: '^mobile',
        facts: _wifiFacts,
      ),
    ],
    also: ['it'],
    words: 'eduroam wifi wireless internet network',
  ),
  PracticalTopic(
    'print',
    'Print something',
    PhosphorIconsDuotone.printer,
    RidgeHue.kelp,
    PracticalGroup.everyday,
    choose: true,
    parts: [
      PracticalPart(
        printingGuide,
        label: 'How',
        facts: [
          PracticalFact(
            'Print from',
            r'print job from (any [\w ]+)',
            PhosphorIconsDuotone.printer,
          ),
          PracticalFact(
            'Call for help',
            r'^Tel: (0\d\d \d{3} \d{4})',
            PhosphorIconsDuotone.phone,
          ),
          PracticalFact(
            'Pay by',
            r'^Payment can be made (?:either )?by (.+?)\.?$',
            PhosphorIconsDuotone.wallet,
            wide: true,
          ),
        ],
      ),
      PracticalPart(printingPrices, label: 'Prices'),
      PracticalPart(printerLocations, label: 'Printers', open: ''),
    ],
    words: 'printing copy scan printer colour price papercut',
  ),
  PracticalTopic(
    'parking',
    'Park on campus',
    PhosphorIconsDuotone.letterCircleP,
    RidgeHue.fynbos,
    PracticalGroup.everyday,
    words: 'parking disc disk permit car motorcycle visitor fine traffic bay',
  ),
  PracticalTopic(
    'transport',
    'Get to campus',
    PhosphorIconsDuotone.path,
    RidgeHue.disa,
    PracticalGroup.everyday,
    parts: [PracticalPart(transportGuide)],
    jammie: true,
    also: ['parking'],
    words: 'transport train taxi bus myciti golden arrow bicycle carpool lift',
  ),
  PracticalTopic(
    'card',
    'Replace my student card',
    PhosphorIconsDuotone.identificationCard,
    RidgeHue.protea,
    PracticalGroup.account,
    parts: [PracticalPart(studentCardGuide)],
    also: ['fees'],
    words: 'student card lost stolen broken new access control',
  ),
  PracticalTopic(
    'password',
    'Reset my UCT password',
    PhosphorIconsDuotone.password,
    RidgeHue.erica,
    PracticalGroup.account,
    parts: [
      PracticalPart(
        passwordGuide,
        first: '^password standards',
        open: '',
        action: PracticalAction(r'^password self-service$', verb: 'Open'),
      ),
    ],
    also: ['it'],
    words: 'password forgotten change login authenticator',
  ),
  PracticalTopic(
    'it',
    'Get IT help',
    PhosphorIconsDuotone.lifebuoy,
    RidgeHue.kelp,
    PracticalGroup.account,
    choose: true,
    parts: [
      PracticalPart(
        itFrontOffice,
        label: 'Walk in',
        open: '^locations',
        facts: [
          PracticalFact(
            'Open',
            r'\bopen (Monday .+)$',
            PhosphorIconsDuotone.clock,
            wide: true,
          ),
        ],
        action: PracticalAction('^queue management'),
      ),
      PracticalPart(
        itServiceDesk,
        label: 'Report a problem',
        open: '^log a call',
        facts: [
          PracticalFact(
            'Call',
            r'^Call (0\d\d \d{3} \d{4})',
            PhosphorIconsDuotone.phone,
          ),
          PracticalFact(
            'From campus',
            r'\((extension \d+) from campus\)',
            PhosphorIconsDuotone.hash,
          ),
        ],
        action: PracticalAction(r'^servicenow$', verb: 'Open'),
      ),
    ],
    words: 'icts service desk helpdesk computer laptop support',
  ),
  PracticalTopic(
    'registered',
    'Prove I’m registered',
    PhosphorIconsDuotone.sealCheck,
    RidgeHue.fynbos,
    PracticalGroup.records,
    parts: [
      PracticalPart(
        recordsAnswers,
        only: 'proof of',
        action: PracticalAction(r'^peoplesoft$', verb: 'Open'),
      ),
      PracticalPart(recordsOffice, officeOnly: true),
    ],
    also: ['transcript'],
    words: 'proof of registration residence address letter bank visa',
  ),
  PracticalTopic(
    'transcript',
    'Get a transcript',
    PhosphorIconsDuotone.scroll,
    RidgeHue.restio,
    PracticalGroup.records,
    parts: [
      PracticalPart(
        academicRecords,
        only: 'transcript|course outline|payment',
        facts: [
          PracticalFact(
            'Takes',
            r'^Academic transcripts take a (minimum of \d+ working days)',
            PhosphorIconsDuotone.hourglass,
            wide: true,
          ),
          PracticalFact(
            'Not while you have',
            r'transcript will not be issued if you have (.+?)\.?$',
            PhosphorIconsDuotone.prohibit,
            wide: true,
          ),
        ],
        action: PracticalAction(r'\btranscript request form'),
      ),
      PracticalPart(recordsOffice, officeOnly: true),
    ],
    words: 'academic record results marks degree certificate',
  ),
  PracticalTopic(
    'courses',
    'Change or drop a course',
    PhosphorIconsDuotone.shuffle,
    RidgeHue.erica,
    PracticalGroup.records,
    parts: [
      PracticalPart(
        courseChanges,
        facts: [
          PracticalFact(
            'Hand it in at',
            r'form must be taken to (your [\w ]+?) for',
            PhosphorIconsDuotone.mapPin,
          ),
          PracticalFact(
            'Bring',
            r'^Your (unofficial transcript)\b',
            PhosphorIconsDuotone.scroll,
          ),
        ],
        action: PracticalAction('change of curriculum'),
      ),
      PracticalPart(
        paymentDeadlinesGuide,
        only: 'dropping|withdraw',
        first: 'dropping',
        open: 'dropping',
      ),
    ],
    words: 'curriculum add deregister withdraw cancel registration',
  ),
  PracticalTopic(
    'exams',
    'Defer an exam',
    PhosphorIconsDuotone.calendarX,
    RidgeHue.disa,
    PracticalGroup.records,
    parts: [
      PracticalPart(
        examRequests,
        first: 'deferred',
        facts: [
          PracticalFact(
            'Rules to read',
            r'deferred examinations,? read rules (G\d+ and G\d+)',
            PhosphorIconsDuotone.bookOpen,
          ),
          PracticalFact(
            'Form',
            r'^The (ACA\d+) application form',
            PhosphorIconsDuotone.fileText,
          ),
        ],
        action: PracticalAction(
          'deferred examination service|apply for a deferred',
        ),
      ),
    ],
    words: 'deferred examination sick extra time recount script',
  ),
  PracticalTopic(
    'fees',
    'Pay my fees',
    PhosphorIconsDuotone.wallet,
    RidgeHue.restio,
    PracticalGroup.support,
    choose: true,
    parts: [
      PracticalPart(
        paymentMethodsGuide,
        label: 'How to pay',
        facts: [
          PracticalFact(
            'Payment reference',
            r'ensure that the (student number) is entered',
            PhosphorIconsDuotone.hash,
          ),
          PracticalFact(
            'Takes',
            r'Payments may take (up to \d+ days)',
            PhosphorIconsDuotone.hourglass,
          ),
        ],
        action: PracticalAction('^online credit card payments'),
      ),
      PracticalPart(
        paymentDeadlinesGuide,
        label: 'Deadlines',
        open: '^payment deadlines',
        action: PracticalAction(r'^\d* ?fees and payment dates'),
      ),
      PracticalPart(feesOffice, officeOnly: true),
    ],
    words: 'fees payment bank eft debt refund deadline',
  ),
  PracticalTopic(
    'disability',
    'Get disability support',
    PhosphorIconsDuotone.wheelchair,
    RidgeHue.protea,
    PracticalGroup.support,
    parts: [PracticalPart(disabilityGuide)],
    words: 'disability service extra time access accommodation',
  ),
  PracticalTopic(
    'food',
    'Get a grocery pack',
    PhosphorIconsDuotone.basket,
    RidgeHue.fynbos,
    PracticalGroup.support,
    parts: [
      PracticalPart(
        foodProgrammeGuide,
        facts: [
          PracticalFact(
            'What you get',
            r'provides (monthly grocery packs)\b',
            PhosphorIconsDuotone.basket,
            wide: true,
          ),
        ],
      ),
    ],
    words: 'food programme hunger groceries parcel',
  ),
];

/// A few of the guides by name, for the door that leads to all of them.
const practicalDoorTopics = [
  'Park on campus',
  'Get onto the Wi-Fi',
  'Print something',
];

PracticalTopic? practicalTopic(String id) =>
    practicalTopics.where((topic) => topic.id == id).firstOrNull;

/// The page for [topic], to open or to show beside a list.
Widget practicalTopicPage(
  CampusStore store,
  PracticalTopic topic, {
  bool cardRow = false,
}) => topic.id == 'parking'
    ? ParkingGuidePage(store: store)
    : PracticalGuidePage(store: store, topic: topic, cardRow: cardRow);

/// Opens the guide called [id] from anywhere in Ridge. Without the way to the
/// student card page, which may be where it was opened.
Future<void> openPracticalGuide(
  BuildContext context,
  CampusStore store,
  String id,
) async {
  final topic = practicalTopic(id);
  if (topic == null) return;
  await ridgePush<void>(context, practicalTopicPage(store, topic));
}
