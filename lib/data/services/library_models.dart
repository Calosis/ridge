import '../content_json.dart';
import '../portal/student_models.dart' show plainText;

String libraryText(Object? value) {
  if (value is List) {
    return value.map(libraryText).where((s) => s.isNotEmpty).join('; ');
  }
  if (value is Map) return libraryText(value['_string'] ?? value['value']);

  return plainText(value).replaceAll(RegExp(r'\$\$[A-Z]'), ' ').trim();
}

class LibraryRecord {
  LibraryRecord.fromJson(this.raw);

  final Map<String, dynamic> raw;

  Map<String, dynamic> get pnx => object(raw['pnx']);

  Map<String, dynamic> get display => object(pnx['display']);

  String get id => libraryText(object(pnx['control'])['recordid']);

  String get title => libraryText(display['title']);

  String get author =>
      libraryText(display['creator'] ?? display['contributor']);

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

  String get citation =>
      '${author.isEmpty ? '' : '$author. '}${date.isEmpty ? '' : '($date). '}$title. $publisher';
}

class LibrarySearch {
  const LibrarySearch(this.records, this.total);

  final List<LibraryRecord> records;
  final int total;
}
