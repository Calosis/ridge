import 'package:http/http.dart' as http;

import '../transport/public_http_client.dart';

class PublishedTimetableClient {
  PublishedTimetableClient({http.Client? client})
    : _http = PublicHttpClient(client: client);

  final PublicHttpClient _http;

  static bool supports(Uri uri) =>
      uri.scheme == 'https' && uri.host == 'docs.google.com';

  Future<List<int>> workbook(Uri source) async {
    if (!supports(source)) {
      throw const FormatException('Invalid timetable host');
    }

    return _http.get(
      source,
      timeout: const Duration(seconds: 15),
      maxBytes: 2000000,
      unavailableMessage: 'Timetable source unavailable',
    );
  }

  Future<List<int>> sheet(Uri source, String gid) => workbook(
    source.replace(
      path: '${source.path}/sheet',
      queryParameters: {'headers': 'false', 'gid': gid},
    ),
  );

  void close() => _http.close();
}
