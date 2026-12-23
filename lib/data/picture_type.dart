import 'dart:convert';
import 'dart:typed_data';

/// What kind of picture [bytes] are, from the bytes themselves and not from
/// what a site says about them. Null when they are no picture at all, such as
/// a sign-in page.
String? pictureTypeOf(Uint8List bytes) {
  bool at(int start, List<int> marks) {
    if (bytes.length < start + marks.length) return false;
    for (final (index, mark) in marks.indexed) {
      if (bytes[start + index] != mark) return false;
    }
    return true;
  }

  bool says(int start, String word) => at(start, ascii.encode(word));

  if (at(0, const [137, 80, 78, 71])) return 'image/png';
  if (at(0, const [255, 216, 255])) return 'image/jpeg';
  if (says(0, 'GIF8')) return 'image/gif';
  if (says(0, 'RIFF') && says(8, 'WEBP')) return 'image/webp';
  if (says(0, 'BM') && bytes.length > 26) return 'image/bmp';
  if (at(0, const [0, 0, 1, 0])) return 'image/x-icon';
  if (says(4, 'ftypavi')) return 'image/avif';
  if (says(4, 'ftyphei') || says(4, 'ftyphev') || says(4, 'ftypmif1')) {
    return 'image/heic';
  }

  final start = utf8.decode(
    Uint8List.sublistView(bytes, 0, bytes.length < 1024 ? bytes.length : 1024),
    allowMalformed: true,
  );
  return _drawing.hasMatch(start) ? 'image/svg+xml' : null;
}

final _drawing = RegExp(
  r'^\uFEFF?\s*(?:<\?xml[^>]*>\s*)?(?:<!--.*?-->\s*|<!DOCTYPE svg[^>]*>\s*)*<svg[\s>]',
  dotAll: true,
  caseSensitive: false,
);
