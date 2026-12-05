import 'dart:convert';
import 'dart:typed_data';

const _rasterTypes = {
  'image/png',
  'image/jpeg',
  'image/jpg',
  'image/gif',
  'image/webp',
  'image/bmp',
  'image/avif',
  'image/x-icon',
  'image/vnd.microsoft.icon',
};

String? mailImageData(String contentType, Uint8List bytes) {
  var type = contentType.split(';').first.trim().toLowerCase();
  // Exchange occasionally labels inline raster files as octet-stream.
  if (!_rasterTypes.contains(type)) {
    if (bytes.length >= 8 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71) {
      type = 'image/png';
    } else if (bytes.length >= 3 &&
        bytes[0] == 255 &&
        bytes[1] == 216 &&
        bytes[2] == 255) {
      type = 'image/jpeg';
    } else if (bytes.length >= 6 &&
        ascii.decode(bytes.take(3).toList(), allowInvalid: true) == 'GIF') {
      type = 'image/gif';
    } else if (bytes.length >= 12 &&
        ascii.decode(bytes.take(4).toList(), allowInvalid: true) == 'RIFF' &&
        ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP') {
      type = 'image/webp';
    }
  }
  if (!_rasterTypes.contains(type)) return null;

  return 'data:$type;base64,${base64Encode(bytes)}';
}
