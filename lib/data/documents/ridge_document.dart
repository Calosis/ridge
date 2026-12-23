import 'dart:convert';

import 'package:flutter/foundation.dart';

enum DocumentKind {
  pdf,
  picture,

  /// A web page came instead of a file.
  page,

  /// Something Ridge cannot show, such as a Word file.
  other,
}

/// A picture or a document as it came, with the name it is saved under.
///
/// What it is, is read from its first bytes. A name and a content type are only
/// what somebody said about it.
@immutable
class RidgeDocument {
  RidgeDocument({
    required this.bytes,
    required this.name,
    this.contentType = 'application/octet-stream',
  }) : kind = _kindOf(bytes);

  final Uint8List bytes;
  final String name;
  final String contentType;
  final DocumentKind kind;

  static final _shown = RegExp(
    r'\.(pdf|png|jpe?g|jfif|gif|webp|bmp|heic|heif|avif)$',
    caseSensitive: false,
  );

  /// Whether Ridge can probably show a file, before it has been fetched. By
  /// its name, or by [contentType] when the name says nothing.
  static bool canShow(String name, [String contentType = '']) {
    final type = contentType.toLowerCase().split(';').first.trim();
    return _shown.hasMatch(name) ||
        type == 'application/pdf' ||
        const {
          'image/png',
          'image/jpeg',
          'image/jpg',
          'image/pjpeg',
          'image/gif',
          'image/webp',
          'image/bmp',
          'image/heic',
          'image/heif',
          'image/avif',
        }.contains(type);
  }

  static DocumentKind _kindOf(Uint8List bytes) {
    bool at(int offset, List<int> mark) =>
        bytes.length >= offset + mark.length &&
        listEquals(bytes.sublist(offset, offset + mark.length), mark);

    if (at(0, const [0x89, 0x50, 0x4e, 0x47]) ||
        at(0, const [0xff, 0xd8, 0xff]) ||
        at(0, ascii.encode('GIF8')) ||
        (at(0, ascii.encode('RIFF')) && at(8, ascii.encode('WEBP'))) ||
        (at(0, ascii.encode('BM')) && at(6, const [0, 0, 0, 0])) ||
        _isPhoneFormat(bytes)) {
      return DocumentKind.picture;
    }
    // A PDF may have something in front of it, for a kilobyte at most.
    final start = latin1.decode(
      Uint8List.sublistView(bytes, 0, bytes.length.clamp(0, 1024)),
    );
    if (start.contains('%PDF-')) return DocumentKind.pdf;
    return RegExp(
          r'^(\u00ef\u00bb\u00bf)?\s*(<!--.*?-->\s*)*<(!doctype html|html|head)\b',
          caseSensitive: false,
          dotAll: true,
        ).hasMatch(start)
        ? DocumentKind.page
        : DocumentKind.other;
  }

  /// HEIC, HEIF and AVIF, as phones take pictures.
  static bool _isPhoneFormat(Uint8List bytes) {
    if (bytes.length < 12) return false;
    final box = latin1.decode(Uint8List.sublistView(bytes, 4, 12));
    return box.startsWith('ftyp') &&
        const {
          'heic',
          'heix',
          'heif',
          'mif1',
          'msf1',
          'avif',
        }.contains(box.substring(4));
  }
}

/// What to call the file at [address] when the page that leads to it does not
/// say: "transcript request form 2026". Null when the address says nothing.
String? documentTitle(Uri address) {
  final last = address.pathSegments.where((part) => part.isNotEmpty).lastOrNull;
  final words = last
      ?.replaceFirst(RegExp(r'\.[a-z0-9]{2,5}$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[-_+\s]+'), ' ')
      .trim();
  if (words == null || !words.contains(RegExp('[A-Za-z]{2}'))) return null;
  return words.replaceRange(0, 1, words[0].toUpperCase());
}
