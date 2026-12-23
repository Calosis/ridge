import 'package:http/http.dart' as http;

import '../../data/mail/mail_image_data.dart';
import '../transport/public_file_reader.dart';

/// Remote images use a separate, credential-free client. The rendered document
/// can load only embedded image data, never scripts, frames or network resources.
class MailImageLoader {
  MailImageLoader({http.Client? client})
    : _reader = PublicFileReader(client: client);

  final PublicFileReader _reader;

  static Uri? imageUri(String value) => PublicFileReader.address(value);

  Future<String?> load(String value) async {
    final uri = imageUri(value);
    if (uri == null) return null;

    final http.Response response;
    try {
      response = await _reader.read(uri);
    } on FileTooBig {
      return null;
    } on AddressRefused {
      return null;
    }
    if (response.statusCode != 200) return null;

    return mailImageData(
      response.headers['content-type'] ?? '',
      response.bodyBytes,
    );
  }

  void close() => _reader.close();
}
