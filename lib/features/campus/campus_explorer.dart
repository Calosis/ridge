import '../../data/campus/uct_content.dart';
import '../../data/portal/student_models.dart' show plainText;

/// Shared directory metadata for map pins and the searchable place list.
class CampusExplorer {
  CampusExplorer(this.content);

  final UctContent content;
  static final _placeNames = Expando<String>();
  static final _placeNotes = Expando<String>();
  static final _venueSuffix = RegExp(r' (?:room|floor|level|section) .+$');

  UctMap? campusOf(CampusPosition place) => content.maps
      .where((map) => map.positionIds.contains(place.id))
      .firstOrNull;

  String campusName(CampusPosition place) =>
      campusOf(place)?.name ?? 'UCT campus';

  Iterable<CampusCategory> categoriesOf(CampusPosition place) =>
      campusOf(place)?.categories
          .where((c) => c.positionIds.contains(place.id)) ??
      const <CampusCategory>[];

  CampusPosition? matchVenue(String venue) {
    final name = _normalize(venue);
    if (name.isEmpty) return null;

    final building = name.replaceFirst(_venueSuffix, '');
    final mapped = content.positions.values.where((place) => place.mapped);
    final exact = mapped.where((place) => _placeName(place) == name);
    if (exact.isNotEmpty) return exact.length == 1 ? exact.first : null;
    if (building == name) return null;

    final matches = mapped.where((place) => _placeName(place) == building);
    return matches.length == 1 ? matches.first : null;
  }

  List<CampusPosition> search({
    String query = '',
    String? campus,
    String? category,
    Set<String>? only,
  }) {
    final map = content.maps.where((m) => m.id == campus).firstOrNull;
    // Another campus may file the same kind of place under an id of its own.
    final names = {
      for (final item in content.maps.expand((m) => m.categories))
        if (item.id == category) item.name,
    };
    final ids = category != null
        ? (map == null ? content.maps : [map])
              .expand((m) => m.categories)
              .where((c) => c.id == category || names.contains(c.name))
              .expand((c) => c.positionIds)
              .toSet()
        : map?.positionIds;
    final candidates = content.positions.values.where(
      (place) =>
          (ids == null || ids.contains(place.id)) &&
          (only == null || only.contains(place.id)),
    );
    final normalizedQuery = _normalize(query);
    if (normalizedQuery.isEmpty) {
      return candidates.toList()
        ..sort((first, second) => first.name.compareTo(second.name));
    }

    final terms = normalizedQuery.split(' ');
    final matches = <({CampusPosition place, int rank})>[];
    for (final place in candidates) {
      final name = _placeName(place);
      final int rank;
      if (name == normalizedQuery) {
        rank = 0;
      } else if (name.startsWith(normalizedQuery)) {
        rank = 1;
      } else if (terms.every(name.contains)) {
        rank = 2;
      } else {
        final note = _placeNotes[place] ??= _normalize(plainText(place.note));
        late final location = _locationWords(place);
        if (!terms.every(
          (term) =>
              name.contains(term) ||
              note.contains(term) ||
              location.contains(term),
        )) {
          continue;
        }
        rank = 3;
      }
      matches.add((place: place, rank: rank));
    }

    matches.sort((first, second) {
      final rank = first.rank.compareTo(second.rank);
      return rank == 0 ? first.place.name.compareTo(second.place.name) : rank;
    });
    return matches.map((match) => match.place).toList();
  }

  static final _wordSeparator = RegExp(r'[^a-z0-9]+');

  static String _placeName(CampusPosition place) =>
      _placeNames[place] ??= _normalize(place.name);

  String _locationWords(CampusPosition place) {
    final campus = campusOf(place);
    if (campus == null) return 'uct campus';

    final categories = campus.categories
        .where((category) => category.positionIds.contains(place.id))
        .map((category) => category.name);
    return _normalize('${campus.name} ${categories.join(' ')}');
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(_wordSeparator, ' ').trim();
}
