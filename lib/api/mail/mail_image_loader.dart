import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../data/mail/mail_image_data.dart';

/// Remote images use a separate, credential-free client. The rendered document
/// can load only embedded image data, never scripts, frames or network resources.
class MailImageLoader {
  MailImageLoader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  bool closed = false;

  static Uri? imageUri(String value) {
    var uri = Uri.tryParse(value);
    if (uri?.scheme == 'http') uri = uri!.replace(scheme: 'https');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443) {
      return null;
    }

    final h = uri.host.toLowerCase();
    if (!h.contains('.') ||
        h == 'localhost' ||
        h.endsWith('.localhost') ||
        h.endsWith('.local') ||
        h.contains(':') ||
        RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(h)) {
      return null;
    }

    return uri;
  }

  Future<String?> load(String value) async {
    Uri? uri = imageUri(value);
    for (var i = 0; i < 5 && uri != null && !closed; i++) {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Accept'] = 'image/*';
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 12));
      if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
        final location = response.headers['location'];
        await response.stream.drain<void>();
        uri = location == null
            ? null
            : imageUri(uri.resolve(location).toString());
        continue;
      }
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        return null;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 12),
      )) {
        if (closed || bytes.length + chunk.length > 8 * 1024 * 1024) {
          return null;
        }
        bytes.add(chunk);
      }
      if (closed) return null;
      return mailImageData(
        response.headers['content-type'] ?? '',
        bytes.takeBytes(),
      );
    }
    return null;
  }

  void close() {
    closed = true;
    _client.close();
  }
}
