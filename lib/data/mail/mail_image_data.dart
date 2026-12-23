import 'dart:convert';
import 'dart:typed_data';

import '../picture_type.dart';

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
  if (!_rasterTypes.contains(type)) type = pictureTypeOf(bytes) ?? type;
  if (!_rasterTypes.contains(type)) return null;

  return 'data:$type;base64,${base64Encode(bytes)}';
}
