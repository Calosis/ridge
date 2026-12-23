import 'package:flutter/foundation.dart';

import '../campus_info/published_text.dart';
import 'club_lists.dart';
import 'club_models.dart';
import 'practice_times.dart';

/// Everything UCT lists, as one list to look through.
@immutable
class ClubDirectory {
  factory ClubDirectory({
    SportDirectory? sports,
    SocietyDirectory? societies,
    List<Club>? agencies,
  }) {
    final clubs = [...?sports?.clubs, ...?societies?.societies, ...?agencies]
      ..sort((a, b) => sortName(a).compareTo(sortName(b)));
    return ClubDirectory._(List.unmodifiable(clubs), [
      ?sports?.clubs.firstOrNull?.group,
      ...?societies?.groups,
      ?agencies?.firstOrNull?.group,
    ]);
  }

  const ClubDirectory._(this.clubs, this.groups);

  /// From A to Z.
  final List<Club> clubs;

  /// Sport first, then in UCT's order.
  final List<ClubGroup> groups;

  Club? club(String id) => clubs.where((club) => club.id == id).firstOrNull;

  int count(ClubGroup group) =>
      clubs.where((club) => club.group == group).length;

  /// Those of [group] whose name, group or PeopleSoft code has all the words
  /// of [query]. Names that start with it come first.
  List<Club> find(String query, {ClubGroup? group}) {
    final words = _words(query);
    final among = [
      for (final club in clubs)
        if (group == null || club.group == group) club,
    ];
    if (words.isEmpty) return among;

    final ranked = <(int, int, Club)>[];
    for (final (index, club) in among.indexed) {
      final name = _words(club.name);
      final joined = clubKey(club.name);
      final more = [
        ..._words(club.group.name),
        ..._kindWords[club.kind] ?? const <String>[],
        for (final fee in club.fees) ..._words('${fee.name} ${fee.code}'),
        ...club.aliases,
        for (final MapEntry(key: own, value: other) in _alsoCalled.entries)
          if (joined.contains(own)) ...other,
        // "sasco", "msa": how students know many of them.
        if (club.email case final mail?) mail.toLowerCase().split('@').first,
        _initials(club.name),
      ];
      bool among_(List<String> own, String word) =>
          own.any((other) => other.startsWith(word));
      if (words.every((word) => among_(name, word))) {
        ranked.add((
          sortName(club).startsWith(words.first) ? 0 : 1,
          index,
          club,
        ));
      } else if (words.every(
        (word) =>
            among_(name, word) ||
            among_(more, word) ||
            word.length >= 4 && joined.contains(word),
      )) {
        ranked.add((2, index, club));
      }
    }
    ranked.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return [for (final (_, _, club) in ranked) club];
  }
}

/// The words for a whole kind that its name at UCT does not start with.
const _kindWords = {
  ClubKind.sport: ['sports'],
  ClubKind.faith: ['religion', 'religious'],
  ClubKind.culture: ['culture'],
  ClubKind.politics: ['politics'],
  ClubKind.agency: ['volunteering', 'volunteer'],
};

/// What students type for something that UCT lists under another name.
const _alsoCalled = {
  'football': ['soccer'],
  'mountain': ['hiking', 'climbing'],
  'underwater': ['diving', 'scuba'],
  'yacht': ['sailing', 'sail'],
  'esport': ['gaming', 'games'],
  'fitness': ['gym'],
  'athletics': ['running'],
  'dancing': ['dance'],
  'debating': ['debate'],
  'choir': ['singing'],
  'choral': ['singing', 'choir'],
  'photograph': ['photography', 'photos'],
  'film': ['movies', 'cinema'],
  'medical': ['medicine'],
};

List<String> _words(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[’\'`]'), '')
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((word) => word.isNotEmpty)
    .toList();

String _initials(String name) => _words(name)
    .where((word) => !const {'of', 'and', 'the', 'for', 'uct'}.contains(word))
    .map((word) => word[0])
    .join();

/// The rows of UCT Sport's table of practice times that are about [club].
List<ListedTimes> listedTimesOf(Club club, List<ListedTimes> all) => [
  for (final times in all)
    if ([club.name, ...club.aliases].any((name) => sameSport(name, times.name)))
      times,
];

/// The last year UCT Sport's table of practice times speaks of, which is how
/// old it is. The page itself has no date. Null when it names none.
int? yearOfTimes(List<ListedTimes> all) {
  final years = [
    for (final row in all)
      for (final year in RegExp(r'\b20\d\d\b').allMatches(row.text))
        int.parse(year[0]!),
  ]..sort();
  return years.lastOrNull;
}

SportCoordinator? coordinatorOf(Club club, List<SportCoordinator> all) {
  bool about(SportCoordinator person) => person.sports.any(
    (sport) =>
        [club.name, ...club.aliases].any((name) => sameSport(name, sport)),
  );
  final found = all.where(about).toList();
  // Of two, the one who coordinates, and not an assistant.
  return found
          .where((person) => person.role.toLowerCase().contains('coordinator'))
          .firstOrNull ??
      found.firstOrNull;
}

/// When a club meets, and who says so.
@immutable
class ClubTimes {
  const ClubTimes({
    this.practices = const [],
    this.fromClub = false,
    this.differ = false,
    this.more = false,
    this.listed = const [],
  });

  /// The club's own page counts first: UCT Sport's table is older. Its halls
  /// are filled in where both give the same day and hour.
  factory ClubTimes.of({ClubPage? page, List<ListedTimes> listed = const []}) {
    final own = page?.times ?? PracticeTimes.none;
    final table = [
      for (final row in listed)
        for (final practice in row.times.practices)
          listed.length > 1 && practice.who.isEmpty
              ? _named(practice, row.name)
              : practice,
    ];
    final readable = listed.every((row) => row.times.whole);
    if (own.practices.isNotEmpty) {
      return ClubTimes(
        practices: _together([
          for (final practice in own.practices)
            practice.place.isEmpty ? _placed(practice, table) : practice,
        ]),
        fromClub: true,
        more: !own.whole,
        differ:
            table.isNotEmpty &&
            readable &&
            _slots(table) != _slots(own.practices)
            // More teams than UCT Sport lists is no contradiction.
            &&
            !_slots(own.practices).containsAll(_slots(table)),
      );
    }
    return ClubTimes(
      practices: readable ? _together(table) : const [],
      listed: [
        if (table.isEmpty || !readable)
          for (final row in listed)
            if (mentionsTimes(row.text)) row.text,
      ],
      more: !own.whole,
    );
  }

  final List<Practice> practices;

  /// From the club's own page rather than from UCT Sport's table.
  final bool fromClub;

  /// UCT Sport's table says something else.
  final bool differ;

  /// The club's page has times that Ridge could not read for certain.
  final bool more;

  /// Rows of UCT Sport's table that only make sense as they are written.
  final List<String> listed;

  /// "Monday" and "Wednesday" at the same hour and place are one line.
  static List<Practice> _together(List<Practice> practices) {
    final lines = <(HourSpan, String, String, String), Practice>{};
    for (final practice in practices) {
      final Practice(:hours, :who, :place, :note) = practice;
      lines.update(
        (hours, who, place, note),
        (before) => Practice(
          weekdays: {...before.weekdays, ...practice.weekdays}.toList()..sort(),
          hours: hours,
          who: who,
          place: place,
          note: note,
        ),
        ifAbsent: () => practice,
      );
    }
    return List.unmodifiable(lines.values);
  }

  static Practice _named(Practice practice, String name) => Practice(
    weekdays: practice.weekdays,
    hours: practice.hours,
    who: name,
    place: practice.place,
    note: practice.note,
  );

  static Practice _placed(Practice practice, List<Practice> table) {
    final places = {
      for (final other in table)
        if (other.place.isNotEmpty &&
            other.hours.from == practice.hours.from &&
            practice.weekdays.every(other.weekdays.contains))
          other.place,
    };
    return places.length == 1 ? practice.at(places.single) : practice;
  }

  /// Every day and hour somebody may turn up at.
  static Set<(int, int)> _slots(List<Practice> practices) => {
    for (final practice in practices)
      for (final day in practice.weekdays) (day, practice.hours.from),
  };
}

/// What the club's own page says it costs, when none of it is on UCT Sport's
/// list. Null when they agree, or when either of them says nothing.
List<int>? otherPrices(Club club, ClubPage? page) {
  final listed = {for (final fee in club.fees) ?fee.cents};
  final said = page?.amounts ?? const <int>[];
  if (listed.isEmpty || said.isEmpty || said.any(listed.contains)) return null;
  return said;
}
