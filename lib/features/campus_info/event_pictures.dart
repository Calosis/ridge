import '../../data/campus_info/campus_events.dart';
import '../../data/campus_info/event_sort.dart';
import '../../ui/landscape/posters/poster_painter.dart';

/// What the poster of [event] shows, on Home and in the list of events.
PosterKind eventPoster(CampusEvent event) => posterKind(
  eventSort(event.title, category: event.category, summary: event.summary),
);

/// The poster for what an event says it is. The quiet one of the mountain when
/// it says nothing clear.
PosterKind posterKind(EventSort? sort) => switch (sort) {
  EventSort.talk => PosterKind.talk,
  EventSort.course => PosterKind.course,
  EventSort.test => PosterKind.test,
  EventSort.exam => PosterKind.exam,
  EventSort.concert => PosterKind.concert,
  EventSort.fair => PosterKind.fair,
  EventSort.exhibition => PosterKind.exhibition,
  EventSort.sport => PosterKind.sport,
  EventSort.term => PosterKind.term,
  EventSort.closing => PosterKind.closing,
  null => PosterKind.plain,
};

/// Which picture each of [posters] gets, so that several courses in a row do
/// not look the same. A title keeps its own where it can.
List<int> posterVariants(Iterable<({PosterKind kind, String title})> posters) {
  final used = <PosterKind, Set<int>>{};
  return [
    for (final (:kind, :title) in posters)
      _variant(kind, title, used.putIfAbsent(kind, () => {})),
  ];
}

int _variant(PosterKind kind, String title, Set<int> used) {
  final count = kind.variants;
  if (count == 1) return 0;
  // Each has been there: begin again, only not with the last one.
  if (used.length == count) {
    final last = used.last;
    used
      ..clear()
      ..add(last);
  }
  final sum = title.codeUnits.fold(0, (sum, unit) => sum + unit);
  // The one with the laptops is for what is about computers.
  var variant = kind != PosterKind.course
      ? sum % count
      : _digital.hasMatch(title)
      ? 0
      : 1 + sum % (count - 1);
  while (!used.add(variant)) {
    variant = (variant + 1) % count;
  }
  return variant;
}

final _digital = RegExp(
  r'\b(?:AI|data|digital|online|coding|python|software|excel)\b',
  caseSensitive: false,
);
