import '../trouble.dart';

/// Something of UCT's that a student uses and that can be down.
enum UctService {
  amathuba('Amathuba'),
  mail('UCT mail'),

  /// The service behind UCT Mobile: classes, results, fees and notices.
  mobile('UCT Mobile'),
  exams('UCT’s exam site'),
  library('the library’s search'),
  website('UCT’s website'),
  wifi('campus Wi-Fi'),
  network('the campus network'),
  peopleSoft('PeopleSoft'),
  microsoft('Microsoft 365'),
  booking('Resource Booker'),
  printing('printing'),
  card('the student card'),
  account('the UCT sign-in');

  const UctService(this.words);

  /// As in the middle of a sentence.
  final String words;

  /// Names that mean this service and nothing else. "Network" or "systems"
  /// alone could be anything, so they are not here.
  RegExp get _names => _patterns[this]!;

  /// The service that a failed request was about. [who] is what the message
  /// calls it. Null for somebody whose state UCT doesn't post, such as the
  /// weather.
  static UctService? of(Object error, String who) => switch (switch (error) {
    TroubleException(:final who) => who,
    _ => who,
  }) {
    'Amathuba' => amathuba,
    'Outlook' => mail,
    'UCT’s exam site' => exams,
    'the library' => library,
    'UCT' => mobile,
    _ => null,
  };

  /// Whether an answer from [host] says that this service is up. Ridge asks
  /// only a few of them anything.
  bool answersFrom(String host) => switch (this) {
    amathuba => host == 'amathuba.uct.ac.za',
    mail => host == 'graph.microsoft.com',
    mobile => host == 'uct.ombiel.co.uk',
    exams => host == 'examtimetable.uct.ac.za',
    library => host.endsWith('.exlibrisgroup.com'),
    // The pages of ICTS are part of it: they go down together.
    website => const {
      'uct.ac.za',
      'www.uct.ac.za',
      'icts.uct.ac.za',
    }.contains(host),
    _ => false,
  };

  /// What else could be the reason when this doesn't work. A sentence about
  /// one of them names it, so nothing is claimed about this one.
  Set<UctService> get family => switch (this) {
    mail => const {mail, microsoft},
    mobile => const {mobile, peopleSoft},
    wifi => const {wifi, network},
    _ => {this},
  };
}

RegExp _name(String words) =>
    RegExp('(?<![\\w-])(?:$words)(?![\\w-])', caseSensitive: false);

final _patterns = {
  UctService.amathuba: _name('amathuba|brightspace'),
  UctService.mail: _name(
    r'(?:uct|student|external|incoming|outgoing) e-?mails?|'
    r'e-?mail (?:service|delivery)|outlook|(?:external|incoming|outgoing) mail',
  ),
  UctService.mobile: _name('uct mobile(?: app)?|uct app'),
  UctService.exams: _name(r'exam(?:ination)? (?:timetable )?(?:web)?site'),
  UctService.library: _name(r'primo|library (?:search|catalogue|website)'),
  UctService.website: _name(r'(?:the )?uct (?:main )?websites?'),
  UctService.wifi: _name(
    r'eduroam|wi-?fi|(?:uct )?wireless(?: network| service)?',
  ),
  UctService.network: _name(
    r'(?:campus )?(?:network|internet) (?:connectivity|access|connection)|'
    'campus network',
  ),
  UctService.peopleSoft: _name('people ?soft|student self-?service'),
  // Without Teams: it runs on desk phones too, and says nothing about mail.
  UctService.microsoft: _name(
    r'(?:microsoft|office|ms) ?365|m365|microsoft services|onedrive',
  ),
  UctService.booking: _name('resource booker|book ?my ?resource'),
  // Without "MPS": the office for printing has a telephone too.
  UctService.printing: _name('(?<!3d )(?:student )?printing|papercut'),
  UctService.card: _name('student cards?'),
  UctService.account: _name(
    r'single sign-?on|mfa|multi-?factor authentication|'
    r'password self-?service|uct (?:login|sign-?in|account)s?',
  ),
};

/// What a text by UCT says about its services.
class Touched {
  const Touched({
    this.services = const {},
    this.spared = const {},
    this.everything = false,
  });

  /// Named as not working, and nowhere as fine.
  final Set<UctService> services;

  /// Named as fine: "excluding Amathuba", "email will not be impacted".
  final Set<UctService> spared;

  /// "All other UCT services": whatever isn't [spared].
  final bool everything;

  bool get isEmpty => services.isEmpty && !everything;

  Touched and(Touched other) {
    final safe = {...spared, ...other.spared};
    final hit = {...services, ...other.services};
    return Touched(
      // Named as both means that it depends, and then Ridge claims neither.
      services: hit.difference(safe),
      spared: safe,
      everything: everything || other.everything,
    );
  }

  /// What a headline says, filled in with the text under it. The headline is
  /// the surer of the two: under "Problem affecting eduroam" UCT adds that
  /// whoever is on eduroam already is not affected.
  Touched explainedBy(Touched text) => Touched(
    services: {...services, ...text.services.difference(spared)},
    spared: {...spared, ...text.spared}.difference(services),
    everything: everything || text.everything,
  );
}

/// Words that say something isn't working, or won't be for a while.
final troubleSigns = RegExp(
  r'\b(?:problems?|issues?|outages?|unavailab\w+|not (?:be )?available|'
  r'interrupt\w*|intermittent\w*|disrupt\w*|downtime|(?:is|are|be|go(?:es)?) '
  r'down|offline|not (?:be )?(?:working|accessible)|fail(?:ure|ing|s)?|'
  r'degraded|unable to|cannot|can.t|errors?|affect(?:s|ed|ing)?|impacted)\b',
  caseSensitive: false,
);

/// Work that somebody plans.
final plannedSigns = RegExp(
  r'\b(?:maintenance|upgrad\w+|scheduled|downtime|migrat\w+)\b',
  caseSensitive: false,
);

final _fine = RegExp(
  r'\b(?:not (?:be )?(?:impacted|affected)|(?:remain|still|stay|be fully|are '
  r'fully) (?:be )?(?:available|accessible|online)|(?:will be|are|is) '
  r'(?:available|accessible)|as normal|normally|(?:has|have) been '
  r'(?:resolved|restored|fixed))\b',
  caseSensitive: false,
);
final _except = RegExp(
  r'\b(?:excluding|except(?:ing| for)?|other than|apart from|besides|'
  r'with the exception of)\b(.*?)(?=,?\s+(?:will|are|is|may|have|has|remain)\b|'
  r'[.;:]|$)',
  caseSensitive: false,
);
final _all = RegExp(
  r'\ball (?:other )?(?:on-?premises? )?(?:uct )?(?:ict |it )?(?:uct )?'
  r'(?:ict |it )?services\b',
  caseSensitive: false,
);

/// What to do about it, which names services that work: "If you have problems,
/// log a call in the UCT app".
final _advice = RegExp(
  r'\b(?:if|should|when|once|until|please|contact|call|visit|log|report|'
  r'send|use)\b',
  caseSensitive: false,
);
final _sentences = RegExp(r'(?<=[.!?:])\s+(?=[A-Z“"])|\n+|;\s+');

/// Reads [text] sentence by sentence, because UCT names what is fine as often
/// as what isn't: "All ICT services, excluding Amathuba and UCT email, will be
/// unavailable".
Touched touchedBy(String text) {
  var result = const Touched();
  for (var sentence in text.split(_sentences)) {
    final spared = <UctService>{};
    sentence = sentence.replaceAllMapped(_except, (match) {
      spared.addAll(servicesIn(match[1]!));
      return ' ';
    });
    final named = servicesIn(sentence);
    final fine = _fine.hasMatch(sentence);
    final advice = !fine && _advice.hasMatch(sentence);
    final trouble =
        troubleSigns.hasMatch(sentence.replaceAll(_fine, ' ')) ||
        plannedSigns.hasMatch(sentence);
    result = result.and(
      Touched(
        // "Teams is fine, Outlook has problems" says two things at once.
        services: trouble && !fine && !advice ? named : const {},
        spared: {...spared, if (fine) ...named},
        everything: trouble && !fine && !advice && _all.hasMatch(sentence),
      ),
    );
  }
  return result;
}

Set<UctService> servicesIn(String text) => {
  for (final service in UctService.values)
    if (service._names.hasMatch(text)) service,
};
