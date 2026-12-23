import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'reading.dart';

/// The file is larger than whoever asked for it can use.
class FileTooBig implements Exception {
  const FileTooBig();
}

/// The way there leads over an address that Ridge does not ask, or nobody
/// waits for the answer any more.
class AddressRefused implements Exception {
  const AddressRefused();
}

/// Reads a picture or a file from any site the way a stranger does. No sign-in,
/// cookie or word about where it was linked from goes along, and every address
/// on the way is looked at before it is asked.
class PublicFileReader {
  PublicFileReader({http.Client? client}) : _client = client ?? keptBriefly();

  final http.Client _client;
  bool closed = false;

  /// [value] if Ridge may ask it: a site on the open web, over https.
  static Uri? address(String value) {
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

  /// The last answer on the way from [from]. Only a good one has a body.
  Future<http.Response> read(
    Uri from, {
    int maxBytes = 8 * 1024 * 1024,
    String accept = 'image/*',
    Duration patience = const Duration(seconds: 12),
  }) async {
    var uri = address('$from');
    for (var hop = 0; hop < 5 && uri != null && !closed; hop++) {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers['Accept'] = accept;
      final response = await _client.send(request).timeout(patience);
      if (leadsOn(response.statusCode)) {
        final location = response.headers['location'];
        await response.stream.drain<void>();
        uri = location == null ? null : address('${uri.resolve(location)}');
        continue;
      }
      return http.Response.bytes(
        await bodyOf(
          response,
          maxBytes,
          patience: patience,
          stopped: () => closed,
        ),
        response.statusCode,
        headers: response.headers,
      );
    }
    throw const AddressRefused();
  }

  void close() {
    closed = true;
    _client.close();
  }
}

/// Whether an answer with this [status] names another address.
bool leadsOn(int status) => const {301, 302, 303, 307, 308}.contains(status);

/// What [response] brought, or [FileTooBig] as soon as that is clear. Nothing
/// is read of an answer that is not a good one.
Future<Uint8List> bodyOf(
  http.StreamedResponse response,
  int maxBytes, {
  required Duration patience,
  required bool Function() stopped,
}) async {
  if (response.statusCode != 200 || (response.contentLength ?? 0) > maxBytes) {
    await response.stream.listen((_) {}).cancel();
    if (response.statusCode == 200) throw const FileTooBig();
    return Uint8List(0);
  }

  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream.timeout(patience)) {
    if (stopped()) throw const AddressRefused();
    if (bytes.length + chunk.length > maxBytes) throw const FileTooBig();
    bytes.add(chunk);
  }
  if (stopped()) throw const AddressRefused();
  return bytes.takeBytes();
}
