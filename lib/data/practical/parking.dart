import 'package:flutter/foundation.dart';

import '../live/live.dart';
import 'guide_article.dart';

/// The colours UCT names its parking discs by.
enum DiscColour { red, yellow, blue, green, black }

enum ParkingUser { student, staff, other }

/// What one kind of person may do with a disc.
@immutable
class DiscRule {
  const DiscRule({
    required this.text,
    required this.users,
    this.holder,
    this.who,
    this.what,
    this.cost,
    this.more = const [],
  });

  /// All of it, in UCT's words.
  final String text;
  final Set<ParkingUser> users;

  /// Who this is for, also when the rest could not be told apart. Null when
  /// not even that is clear.
  final String? holder;

  /// "All students, except first-years". Null together with [what] when the
  /// sentence is built differently: show [text] then.
  final String? who;

  /// "Park in a specific numbered bay in the parking area between the
  /// residences".
  final String? what;

  /// "An annual fee" or "Free of charge".
  final String? cost;

  /// Sentences after that.
  final List<String> more;
}

/// A disc or permit, and who gets it.
@immutable
class ParkingDisc {
  const ParkingDisc({
    required this.name,
    this.colour,
    this.area,
    this.rules = const [],
    this.notes = const [],
  });

  final String name;
  final DiscColour? colour;

  /// The one parking area it is for, such as "P18".
  final String? area;
  final List<DiscRule> rules;

  /// When the page explains it in running text.
  final List<LiveText> notes;

  Set<ParkingUser> get users => rules.isEmpty
      ? _usersIn(notes.map((note) => note.text).join(' '))
      : {for (final rule in rules) ...rule.users};
}

@immutable
class ParkingGuide {
  const ParkingGuide({
    required this.article,
    this.discs = const [],
    this.firstYears = const [],
    this.collecting,
    this.rules = const [],
    this.forms = const [],
    this.trafficRules = const [],
    this.staffForms = const [],
    this.staffTrafficRules = const [],
  });

  /// The page as text, for when the parts below could not be told apart.
  final GuideArticle article;
  final List<ParkingDisc> discs;

  /// Sentences about what first-year students may not do.
  final List<String> firstYears;

  /// What to bring when the disc is ready.
  final String? collecting;

  /// Rules for every disc.
  final List<LiveText> rules;
  final List<GuideLink> forms;
  final List<GuideLink> trafficRules;
  final List<GuideLink> staffForms;
  final List<GuideLink> staffTrafficRules;

  /// Until when a disc for [user] counts: "1 March of the next calendar year".
  /// Null when the page says it for somebody else or not at all.
  String? validUntil(ParkingUser user) {
    for (final rule in rules) {
      for (final sentence in sentencesOf(rule.text)) {
        final users = _usersIn(sentence);
        final until = _until.firstMatch(sentence)?[1];
        // A sentence that names nobody is about everybody.
        if (until != null &&
            (users.contains(user) || users.contains(ParkingUser.other))) {
          return until;
        }
      }
    }
    return null;
  }

  /// Those [user] can have, with what every student, all staff or any visitor
  /// may get in front of what takes a special reason.
  List<ParkingDisc> discsFor(ParkingUser user) {
    final everyone = RegExp(switch (user) {
      ParkingUser.student => r'^all students?\b',
      ParkingUser.staff => r'^all staff\b',
      ParkingUser.other => r'\bvisitors?\b',
    }, caseSensitive: false);
    // "Visitor's permit" says it in its name.
    final (named, usual, special) = (
      <ParkingDisc>[],
      <ParkingDisc>[],
      <ParkingDisc>[],
    );
    for (final disc in discs.where((disc) => disc.users.contains(user))) {
      final open = disc.rules.any(
        (rule) => everyone.hasMatch(rule.holder ?? ''),
      );
      (everyone.hasMatch(disc.name)
              ? named
              : open
              ? usual
              : special)
          .add(disc);
    }
    return [...named, ...usual, ...special];
  }

  /// Whether the page says how much any disc costs, rather than that it costs.
  bool get givesPrices => discs.any(
    (disc) => disc.rules.any((rule) => rule.cost?.contains(_digit) ?? false),
  );
}

final _digit = RegExp(r'\d');
final _until = RegExp(
  r'\bdiscs?\b.*\buntil (?:the )?(.{3,60}?)\.?$',
  caseSensitive: false,
);
final _discs = RegExp(r'\bdiscs\b', caseSensitive: false);
final _disc = RegExp(r'\b(disc|permit)\b', caseSensitive: false);
final _firstYear = RegExp(r'\bfirst[- ]years?\b', caseSensitive: false);
final _collect = RegExp(r'\bcollect\b.*\bdisc', caseSensitive: false);

/// Reads UCT's page about campus parking. When it no longer lists the discs
/// one by one, only its text is left.
ParkingGuide readParking(LiveReply reply) {
  final article = readGuide(reply);
  final reader = _DiscReader();
  final start = article.sections.indexWhere(
    (section) => _discs.hasMatch(section.heading),
  );
  if (start >= 0) {
    reader.section(article.sections[start], named: false);
    for (final section in article.sections.skip(start + 1)) {
      reader.section(section, named: _disc.hasMatch(section.heading));
    }
  }

  final links = guideLinks(article.sections);
  List<GuideLink> about(String what, String user) => [
    for (final link in links)
      if (RegExp('\\b$what\\b', caseSensitive: false).hasMatch(link.label) &&
          RegExp('\\b$user\\b', caseSensitive: false).hasMatch(link.label))
        link,
  ];
  return ParkingGuide(
    article: article,
    discs: reader.discs,
    firstYears: article.sentences
        .where((sentence) => _firstYear.hasMatch(sentence))
        .where((sentence) => RegExp(r'\bnot\b').hasMatch(sentence))
        .toList(),
    collecting: reader.collecting,
    rules: reader.discs.isEmpty ? const [] : reader.rules,
    forms: about('form', 'students?'),
    trafficRules: about('rules', 'students?'),
    staffForms: about('form', 'staff'),
    staffTrafficRules: about('rules', 'staff'),
  );
}

/// A page that listed several discs does not list only one the next day. One
/// that lists none is shown as text instead.
bool plausibleParking(ParkingGuide next, ParkingGuide? before) =>
    next.discs.length != 1 || (before?.discs.length ?? 0) < 3;

class _DiscReader {
  final discs = <ParkingDisc>[];
  final rules = <LiveText>[];
  String? collecting;

  /// Reads one section. [named] when its heading is the name of a disc.
  void section(LiveSection section, {required bool named}) {
    var listed = false;
    String? boxed;
    var box = <LiveText>[];
    void closeBox() {
      if (boxed case final name? when box.isNotEmpty) {
        discs.add(_discNamed(name, notes: box));
      }
      boxed = null;
      box = [];
    }

    for (final block in section.blocks) {
      switch (block) {
        case LiveList(:final items):
          closeBox();
          if (!named || listed) continue;
          listed = true;
          discs.add(
            _discNamed(
              section.heading,
              rules: [
                for (final item in items)
                  _rule(tidy(item.text.replaceAll('\n', ' '))),
              ],
            ),
          );
        case final LiveText text when text.notice:
          // One disc is explained in a box, under its name in bold.
          if (text.spans.every((span) => span.strong) &&
              _disc.hasMatch(text.text)) {
            closeBox();
            boxed = tidy(text.text);
          } else if (boxed != null) {
            box.add(text);
          } else if (_collect.hasMatch(text.text)) {
            collecting = tidy(text.text);
          } else {
            rules.add(text);
          }
        case final LiveText text:
          closeBox();
          // "The following discs are available:" only introduces the list.
          final introduces = text.text.trimRight().endsWith(':');
          if (!introduces && !_firstYear.hasMatch(text.text)) rules.add(text);
        case LiveTable():
          closeBox();
      }
    }
    closeBox();
  }
}

ParkingDisc _discNamed(
  String name, {
  List<DiscRule> rules = const [],
  List<LiveText> notes = const [],
}) {
  final words = name.toLowerCase().split(RegExp(r'[^a-z]+')).toSet();
  return ParkingDisc(
    name: name,
    colour: DiscColour.values
        .where((colour) => words.contains(colour.name))
        .firstOrNull,
    area: parkingArea(name),
    rules: rules,
    notes: notes,
  );
}

Set<ParkingUser> _usersIn(String text) {
  // "(any person who is not a registered student or staff member)"
  final who = text.toLowerCase().replaceAll(RegExp(r'\(.*?\)'), ' ');
  final users = {
    if (RegExp(r'\bstudents?\b').hasMatch(who)) ParkingUser.student,
    if (RegExp(r'\bstaff\b').hasMatch(who)) ParkingUser.staff,
  };
  return users.isEmpty ? {ParkingUser.other} : users;
}

/// "All staff may purchase these parking discs for an annual fee.", and the
/// other ways UCT puts it.
final _grant = RegExp(
  r'^(?<who>.+?),? '
  r'(?:may (?:purchase|obtain)|are required to purchase|'
  r'are entitled to (?:purchase|obtain|apply for)) '
  r'(?:this|these|an?) [^,.]*?(?:discs?|permit)(?: \([^)]*\))?'
  r'(?:,? (?<cost>for an? [a-z ]*fee|free of charge))?\.$',
);
final _allows = RegExp(
  r'^This (?:allows|entitles) them (?:to )?(?<what>.+?)\.?$',
);

/// Up to what they may do.
final _holder = RegExp(
  r'^(.{3,120}?),? '
  r'(?:may|can|qualify|are entitled|are required)\b',
);

DiscRule _rule(String text) {
  final sentences = sentencesOf(text);
  final grant = _grant.firstMatch(sentences.first);
  final allows = sentences.length < 2 ? null : _allows.firstMatch(sentences[1]);
  if (grant == null || allows == null) {
    // Up to the verb it is about who this is for.
    final who = text.split(RegExp(r'\b(may|are|is|can|qualify)\b')).first;
    return DiscRule(
      text: text,
      users: _usersIn(who),
      holder: _holder.firstMatch(text)?[1],
    );
  }
  final who = grant.namedGroup('who')!;
  final cost = grant.namedGroup('cost');
  return DiscRule(
    text: text,
    users: _usersIn(who),
    holder: who,
    who: who,
    what: _capital(allows.namedGroup('what')!),
    cost: cost == null ? null : _capital(cost.replaceFirst('for ', '')),
    more: sentences.sublist(2),
  );
}

String _capital(String text) => text[0].toUpperCase() + text.substring(1);

/// The number in the name of a parking area, as UCT writes it: "P4", "P18".
String? parkingArea(String name) {
  final match = RegExp(r'\bP ?(\d{1,2})\b').firstMatch(name);
  return match == null ? null : 'P${match[1]}';
}

/// What [article] says about the parking area called [place], in its own
/// sentences. Empty for an area the page does not name by its number, which is
/// most of them: Ridge does not guess from a colour or a neighbour.
List<String> parkingNotesFor(GuideArticle article, String place) {
  final area = parkingArea(place);
  if (area == null) return const [];

  final naming = [
    for (final sentence in article.sentences)
      // A sentence, not a heading that only carries the number.
      if (RegExp('\\b$area\\b').hasMatch(sentence) &&
          RegExp(r'[.!?]$').hasMatch(sentence))
        _capital(sentence.replaceFirst(RegExp(r'^\*\s*'), '')),
  ];
  final about = RegExp('(park in|use the) $area\\b');
  final parking = naming.where(about.hasMatch).toList();
  return parking.isEmpty ? naming : parking;
}
