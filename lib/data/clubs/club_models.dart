import 'package:flutter/foundation.dart';

import '../live/live_html.dart';
import 'practice_times.dart';

/// What a club is about, as far as Ridge gives it a colour and a picture. The
/// name of a group is always UCT's own.
enum ClubKind {
  sport,
  academic,
  faith,
  culture,
  politics,
  interest,
  agency,

  /// A group UCT has added since.
  other;

  /// From a heading such as "National/cultural Societies".
  static ClubKind of(String heading) {
    final words = heading.toLowerCase();
    for (final (word, kind) in const [
      ('academic', academic),
      ('faith', faith),
      ('religi', faith),
      ('cultur', culture),
      ('national', culture),
      ('politic', politics),
      ('interest', interest),
      ('agenc', agency),
      ('sport', sport),
    ]) {
      if (words.contains(word)) return kind;
    }
    return other;
  }
}

/// One of the groups UCT sorts its student organisations into.
@immutable
class ClubGroup {
  const ClubGroup(this.name, this.kind, {this.about = ''});

  /// Short enough for a filter: "Academic", "National/cultural".
  final String name;
  final ClubKind kind;

  /// What UCT says about all of them.
  final String about;

  @override
  bool operator ==(Object other) =>
      other is ClubGroup && other.name == name && other.kind == kind;

  @override
  int get hashCode => Object.hash(name, kind);
}

/// One way to be a member, with the code that PeopleSoft knows it by.
@immutable
class ClubFee {
  const ClubFee({required this.name, this.code = '', this.cents});

  /// As in UCT Sport's list: "Tennis Social".
  final String name;
  final String code;
  final int? cents;

  /// "R600", "R1 500". Null when UCT gives no amount.
  String? get amount => cents == null ? null : randWords(cents!);

  @override
  bool operator ==(Object other) =>
      other is ClubFee &&
      other.name == name &&
      other.code == code &&
      other.cents == cents;

  @override
  int get hashCode => Object.hash(name, code, cents);
}

/// "R1 500", and "R1 500.50" when there are cents. The spaces do not break.
String randWords(int cents) {
  final digits = '${cents ~/ 100}';
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write('\u00a0');
    grouped.write(digits[i]);
  }
  final rest = cents % 100;
  return 'R$grouped${rest == 0 ? '' : '.${'$rest'.padLeft(2, '0')}'}';
}

final _amount = RegExp(
  r'\bR\s?(\d{1,3}(?:[ \u00a0,]\d{3})+|\d+)(?:[.,](\d{2}))?(?!\d)',
);

/// The amounts in rand in [text], in cents: "R1 500,00", "R3750.00", "R600".
List<int> amountsIn(String text) => [
  for (final match in _amount.allMatches(text))
    int.parse(match[1]!.replaceAll(RegExp(r'\D'), '')) * 100 +
        int.parse(match[2] ?? '0'),
];

/// A student organisation on one of UCT's lists.
@immutable
class Club {
  const Club({
    required this.id,
    required this.name,
    required this.group,
    this.setting = '',
    this.page,
    this.site,
    this.email,
    this.fees = const [],
    this.aliases = const {},
  });

  /// Stays the same from one reading to the next: "sport.archery".
  final String id;
  final String name;
  final ClubGroup group;

  /// "Individual sports" or "Team sports". Empty for everybody else.
  final String setting;

  /// Its page on UCT Sport's site, which Ridge can read.
  final Uri? page;

  /// Its own site, or a page on Facebook.
  final Uri? site;

  /// The address UCT publishes for it.
  final String? email;
  final List<ClubFee> fees;

  /// Every name UCT gives it, as [clubKey] writes them.
  final Set<String> aliases;

  ClubKind get kind => group.kind;

  @override
  bool operator ==(Object other) =>
      other is Club &&
      other.id == id &&
      other.name == name &&
      other.group == group &&
      other.page == page &&
      other.site == site &&
      other.email == email &&
      other.setting == setting &&
      listEquals(other.fees, fees);

  @override
  int get hashCode => Object.hash(id, name, group, page, site, email);
}

/// UCT's lists, read as one page each.
@immutable
class SocietyDirectory {
  const SocietyDirectory({
    required this.societies,
    required this.groups,
    this.joining = const [],
    this.starting = const [],
  });

  final List<Club> societies;
  final List<ClubGroup> groups;

  /// How to join any of them, in UCT's words.
  final List<LiveSection> joining;

  /// How to start a new one.
  final List<LiveSection> starting;
}

@immutable
class SportDirectory {
  const SportDirectory({required this.clubs});

  final List<Club> clubs;
}

/// When and where a sport practises, as UCT Sport's own table has it.
@immutable
class ListedTimes {
  const ListedTimes({
    required this.name,
    required this.text,
    required this.times,
  });

  final String name;
  final String text;
  final PracticeTimes times;
}

/// The person at UCT Sport who looks after some of the clubs.
@immutable
class SportCoordinator {
  const SportCoordinator({
    required this.name,
    required this.role,
    required this.sports,
    this.email,
    this.phone,
    this.office = '',
  });

  final String name;
  final String role;

  /// As UCT names them: "Mountain & Ski".
  final List<String> sports;
  final Uri? email;
  final Uri? phone;
  final String office;
}

/// Something UCT Sport has to say about signing up right now.
@immutable
class SportNotice {
  const SportNotice(this.title, this.text);

  final String title;
  final String text;

  /// Signing up online leads nowhere at the moment.
  bool get closed =>
      RegExp(r'\bclosed\b', caseSensitive: false).hasMatch('$title $text');
}

/// How to join on PeopleSoft.
@immutable
class SignUpSteps {
  const SignUpSteps({required this.sections, this.address});

  final List<LiveSection> sections;

  /// Where PeopleSoft is, as the page gives it.
  final Uri? address;
}

/// Somebody or something to write to.
@immutable
class ClubContact {
  const ClubContact(this.link, this.label);

  final Uri link;

  /// The role, or the address itself.
  final String label;

  @override
  bool operator ==(Object other) =>
      other is ClubContact && other.link == link && other.label == label;

  @override
  int get hashCode => Object.hash(link, label);
}

/// What a sport club says about itself on its page at UCT Sport.
@immutable
class ClubPage {
  const ClubPage({
    required this.sections,
    this.times = PracticeTimes.none,
    this.contacts = const [],
    this.links = const [],
    this.photos = const [],
    this.amounts = const [],
  });

  final List<LiveSection> sections;
  final PracticeTimes times;

  /// The club's own address first.
  final List<ClubContact> contacts;

  /// Instagram, WhatsApp, its own website.
  final List<Uri> links;
  final List<Uri> photos;

  /// Membership prices it mentions, in cents.
  final List<int> amounts;
}

const _general = {'uct', 'club', 'clubs', 'the', 'and'};

/// A name without what UCT writes one way here and another way there:
/// "E-Sport" and "E Sport", "Water Polo" and "Waterpolo".
String clubKey(String name) => name
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((word) => word.isNotEmpty && !_general.contains(word))
    .join();

/// Whether two of UCT's names mean the same sport: "Surf" and "Surfing",
/// "Yacht/Sailing" and "Yacht", and once "Ju-Jitsu" with a slip of the pen.
bool sameSport(String a, String b) {
  final one = clubKey(a), two = clubKey(b);
  if (one.isEmpty || two.isEmpty) return false;
  if (one == two) return true;

  final (short, long) = one.length < two.length ? (one, two) : (two, one);
  if (short.length >= 4 && long.startsWith(short)) return true;
  // Its full name: "UCT Ikey Tigers Rugby Club".
  bool official(String name) =>
      RegExp(r'\bclub\b', caseSensitive: false).hasMatch(name);
  bool within(String name, String word) =>
      name.toLowerCase().split(RegExp(r'[^a-z0-9]+')).contains(word);
  if (official(a) && within(a, two) || official(b) && within(b, one)) {
    return true;
  }
  return short.length >= 7 &&
      long.length - short.length <= 1 &&
      one.substring(0, 2) == two.substring(0, 2) &&
      _slips(one, two) <= 2;
}

/// How many letters have to change to get from [a] to [b].
int _slips(String a, String b) {
  var row = List.generate(b.length + 1, (i) => i);
  for (var i = 0; i < a.length; i++) {
    final next = [i + 1];
    for (var j = 0; j < b.length; j++) {
      final change = row[j] + (a[i] == b[j] ? 0 : 1);
      final other = (row[j + 1] < next[j] ? row[j + 1] : next[j]) + 1;
      next.add(change < other ? change : other);
    }
    row = next;
  }
  return row.last;
}
