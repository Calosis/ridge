import '../content_json.dart';
import '../portal/student_models.dart' show plainText;

/// Primo repeats a value after `$$Q`, in the form it links by.
final _linkForm = RegExp(r'(?<=\S)\s*\$\$Q.*?(?=\s;\s|$)', dotAll: true);

/// A catalogue value as it is meant to be read.
String libraryText(Object? value) {
  if (value is List) {
    return value.map(libraryText).where((s) => s.isNotEmpty).join('; ');
  }
  if (value is Map) return libraryText(value['_string'] ?? value['value']);

  return plainText(value)
      .replaceAll(_linkForm, '')
      .replaceAll(RegExp(r'\$\$[A-Z]'), ' ')
      .trim();
}

/// People as the catalogue names them, without its closing punctuation. An
/// initial or a short form such as "Jr." keeps its full stop.
List<String> libraryNames(Object? value) => [
  for (final name in libraryText(value).split(RegExp(r'\s*;\s+')))
    if (name.replaceFirst(_closing, '').trim() case final name
        when name.isNotEmpty)
      name,
];

final _closing = RegExp(r'\s*(,|;|(?<=\p{L}{3})\.)\s*$', unicode: true);

/// A catalogue title without the spaced punctuation and the statement of
/// responsibility that cataloguing rules put after it.
String libraryTitle(Object? value, {String otherwise = 'Library item'}) {
  final title = libraryText(value)
      .replaceFirst(RegExp(r'\s+/\s+.*$'), '')
      .replaceAllMapped(RegExp(r'\s+([:;])\s+'), (match) => '${match[1]} ')
      .replaceFirst(RegExp(r'\s*[/:;]\s*$'), '')
      .trim();
  return title.isEmpty ? otherwise : title;
}

class LibraryRecord {
  LibraryRecord.fromJson(this.raw);

  final Map<String, dynamic> raw;

  Map<String, dynamic> get pnx => object(raw['pnx']);

  Map<String, dynamic> get display => object(pnx['display']);

  String get id => libraryText(object(pnx['control'])['recordid']);

  String get title => libraryText(display['title']);

  /// The people who made it, or whoever else the catalogue credits.
  String get author {
    final creators = libraryNames(display['creator']);
    return (creators.isEmpty ? libraryNames(display['contributor']) : creators)
        .join('; ');
  }

  /// Everyone credited besides the [author].
  String get contributor {
    final creators = libraryNames(display['creator']);
    return creators.isEmpty
        ? ''
        : libraryNames(display['contributor'])
              .where((name) => !creators.contains(name))
              .join('; ');
  }

  String get date => libraryText(display['creationdate']);

  String get type => libraryText(display['type']);

  String get publisher => libraryText(display['publisher']);

  String get availability =>
      libraryText(object(raw['delivery'])['availability']).replaceAll('_', ' ');

  Map<String, dynamic> get location =>
      object(object(raw['delivery'])['bestlocation']);

  List<({String label, String url})> get links =>
      records(object(raw['delivery'])['link'])
          .where((l) => l['linkType'] != 'thumbnail')
          .map(
            (l) => (
              label: libraryText(l['displayLabel']),
              url: libraryText(l['linkURL']),
            ),
          )
          .where((l) => ['https', 'http'].contains(Uri.tryParse(l.url)?.scheme))
          .toList();

  String get citation => [
    for (final part in [
      author,
      if (date.isNotEmpty) '($date)',
      libraryTitle(title, otherwise: title),
      publisher,
    ])
      if (part.isNotEmpty) RegExp(r'[.?!]$').hasMatch(part) ? part : '$part.',
  ].join(' ');
}

class LibrarySearch {
  const LibrarySearch(this.records, this.total);

  final List<LibraryRecord> records;
  final int total;
}
