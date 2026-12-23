import '../../data/campus/campus.dart';
import '../../data/campus/uct_content_models.dart';
import '../../data/campus_info/campus_today.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/campus_info/library_hours.dart';
import '../../data/campus_info/open_libraries.dart';
import '../../data/portal/student_models.dart' show clockTime;

/// Libraries that close at the same [time]: "21:00", "midnight", "24 hours".
typedef LibraryGroup = ({String time, List<String> names});

/// Which libraries are open. One of them leads, and the others follow in as few
/// words as they need.
class LibrariesToday {
  const LibrariesToday({
    required this.title,
    required this.detail,
    this.isOpen = false,
    this.note,
    this.others = const [],
    this.unusual = false,
  });

  /// Null while a library that may well be open has not published its hours,
  /// and nothing else is open.
  static LibrariesToday? of(
    LibraryHours hours,
    DateTime now, {
    bool Function(LibraryPlace library)? leads,
  }) {
    final libraries = hours.libraries.toList();
    final open = <LibraryPlace, LibraryOpen>{};
    final opening = <LibraryPlace, DateTime>{};
    var unknown = false;
    for (final library in libraries) {
      switch (library.at(now)) {
        case final LibraryOpen status:
          open[library] = status;
        case LibraryClosed(opens: final next?):
          opening[library] = next;
        case LibraryClosed():
          break;
        case LibraryUnknown():
          unknown = true;
      }
    }
    final unusual = libraryDayWords(hours, now);
    if (open.isEmpty) {
      if (unknown || opening.isEmpty) return null;
      // Before they open, "Libraries close at 12:30 today" must not be the first
      // thing to read: it sounds as if they were open.
      final later = opening.values.any((opens) => daysFrom(now, opens) == 0);
      return LibrariesToday(
        title: (later ? null : unusual) ?? closedTitle(hours, now),
        detail: _firstToOpen(opening, libraries.length, now),
        note: studyWords(hours, now) ?? (later ? unusual : null),
        unusual: unusual != null,
      );
    }

    final lead = leadingLibrary(open.keys, hours, leads: leads);
    final time = {
      for (final MapEntry(key: library, value: status) in open.entries)
        library: _closes(status, now),
    };
    final together = time.values.toSet().length == 1 && open.length >= 4;
    return LibrariesToday(
      isOpen: true,
      title: lead.name,
      detail: _openWords(open[lead]!, now),
      note: [
        ?unusual,
        // With that said, the same hour for all of them is no more news.
        if (together && unusual == null)
          open.length == libraries.length
              ? 'All ${_count(open.length)} are ${_until(time[lead]!)}'
              : '${_capital(_count(open.length))} libraries are '
                    '${_until(time[lead]!)}',
      ].firstOrNull,
      others: together
          ? const []
          : _groups(
              [
                for (final library in open.keys)
                  if (library != lead) library,
              ],
              open,
              time,
            ),
      unusual: unusual != null,
    );
  }

  /// The name of the one that leads, or that they are closed.
  final String title;

  /// Until when it is open, or when the first one opens.
  final String detail;
  final bool isOpen;

  /// About all of them: a day unlike the others, or one hour for all. While
  /// they are closed, the rooms inside them that are still open.
  final String? note;

  /// The other open ones, those that stay open longest first.
  final List<LibraryGroup> others;

  /// They close early, or stay closed on a day when they usually open.
  final bool unusual;
}

/// The open library that stands for all: one on the student's campus if there
/// is one, then the one with the most rooms of its own, then UCT's own order.
LibraryPlace leadingLibrary(
  Iterable<LibraryPlace> open,
  LibraryHours hours, {
  bool Function(LibraryPlace library)? leads,
}) {
  final near = leads == null ? const <LibraryPlace>[] : open.where(leads);
  return (near.isEmpty ? open : near).reduce(
    (a, b) => hours.spacesIn(b).length > hours.spacesIn(a).length ? b : a,
  );
}

/// The campus that [library] is on, by its place on UCT's map. Null when the
/// map does not know it.
Campus? campusOfLibrary(
  LibraryPlace library,
  LibraryHours hours,
  Iterable<CampusPosition> places,
) {
  for (final place in places) {
    if (!place.mapped || hours.named(place.name) != library) continue;
    // A degree of longitude is shorter here than one of latitude.
    num away(Campus campus) {
      final north = campus.latitude - place.latitude!;
      final east = (campus.longitude - place.longitude!) * .83;
      return north * north + east * east;
    }

    return Campus.values.reduce((a, b) => away(b) < away(a) ? b : a);
  }
  return null;
}

/// The places on the map that could be a library. There are thousands of
/// others, and the map only changes as a whole.
List<CampusPosition> libraryPlacesOn(Map<String, CampusPosition> map) =>
    _onMap[map] ??= [
      for (final place in map.values)
        if (place.name.toLowerCase().contains('librar')) place,
    ];

final _onMap = Expando<List<CampusPosition>>();

/// "Open until 22:00", and in the last two hours how long that still is.
String _openWords(LibraryOpen status, DateTime now) {
  final words = statusWords(status, now);
  final left = (status.until.difference(now).inSeconds / 60).ceil();
  if (!status.closes || left > 120) return words;
  return '$words, ${switch (left) {
    < 60 => '$left min',
    _ when left % 60 == 0 => '${left ~/ 60} hr',
    _ => '1 hr ${left % 60} min',
  }} left';
}

const _allDay = '24 hours';

String _closes(LibraryOpen status, DateTime now) {
  final until = status.until;
  if (until.difference(now) > const Duration(hours: 24)) return _allDay;
  return until.hour == 0 && until.minute == 0 ? 'midnight' : clockTime(until);
}

String _until(String time) =>
    time == _allDay ? 'open $_allDay' : 'open until $time';

/// At most three hours, latest first. What closes before those is one group.
List<LibraryGroup> _groups(
  List<LibraryPlace> libraries,
  Map<LibraryPlace, LibraryOpen> open,
  Map<LibraryPlace, String> time,
) {
  DateTime until(LibraryPlace library) => open[library]!.until;
  final order = {for (final (i, library) in libraries.indexed) library: i};
  libraries.sort((a, b) {
    final later = until(b).compareTo(until(a));
    return later != 0 ? later : order[a]!.compareTo(order[b]!);
  });
  final groups = <String, List<String>>{};
  for (final library in libraries) {
    (groups[time[library]!] ??= []).add(shortLibraryName(library.name));
  }
  final all = [
    for (final MapEntry(key: time, value: names) in groups.entries)
      (time: time, names: names),
  ];
  if (all.length <= 3) return all;
  return [
    ...all.take(2),
    (time: 'Earlier', names: [for (final group in all.skip(2)) ...group.names]),
  ];
}

String _firstToOpen(
  Map<LibraryPlace, DateTime> opening,
  int libraries,
  DateTime now,
) {
  final first = opening.values.reduce((a, b) => b.isBefore(a) ? b : a);
  final names = [
    for (final MapEntry(key: library, value: opens) in opening.entries)
      if (opens == first) shortLibraryName(library.name),
  ];
  final when = openingWords(first, now);
  return switch (names) {
    [final name] when libraries > 1 => '$name opens first, $when',
    [_] => 'Opens $when',
    _ when names.length == libraries => 'They open $when',
    _ => 'The first open $when',
  };
}

const _numbers = [
  'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', //
];

String _count(int count) =>
    count >= 2 && count <= 10 ? _numbers[count - 2] : '$count';

String _capital(String word) => word[0].toUpperCase() + word.substring(1);
