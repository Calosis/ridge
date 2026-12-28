import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The icon in every size, without a Mac or a phone. If something is missing
/// here, run `python3 tools/generate_ridge_branding.py`.
const _icons = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
const _res = 'android/app/src/main/res';

/// Width, height, and whether a PNG can be see-through, from its first bytes.
({int width, int height, bool clear}) _png(String path) {
  final bytes = File(path).readAsBytesSync();
  expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: path);
  final head = ByteData.sublistView(bytes);
  final colours = bytes[25];
  return (
    width: head.getUint32(16),
    height: head.getUint32(20),
    clear:
        colours == 4 || colours == 6 || latin1.decode(bytes).contains('tRNS'),
  );
}

/// The same of a lossless WebP. A lossy one starts in another way.
({int width, int height, bool clear}) _webp(String path) {
  final bytes = File(path).readAsBytesSync();
  expect(latin1.decode(bytes.sublist(8, 16)), 'WEBPVP8L', reason: path);
  final head = ByteData.sublistView(bytes).getUint32(21, Endian.little);
  return (
    width: (head & 0x3fff) + 1,
    height: (head >> 14 & 0x3fff) + 1,
    clear: head >> 28 & 1 == 1,
  );
}

void main() {
  final entries =
      ((jsonDecode(File('$_icons/Contents.json').readAsStringSync())
                  as Map<String, dynamic>)['images']
              as List)
          .cast<Map<String, dynamic>>();

  String look(Map<String, dynamic> entry) =>
      ((entry['appearances'] as List?)?.single as Map?)?['value'] as String? ??
      'light';

  test('every icon the iPhone asks for is there, in its exact size', () {
    for (final entry in entries) {
      final name = entry['filename'] as String;
      final points = double.parse((entry['size'] as String).split('x').first);
      final scale = int.parse((entry['scale'] as String).replaceAll('x', ''));
      final picture = _png('$_icons/$name');
      expect(picture.width, (points * scale).round(), reason: name);
      expect(picture.height, picture.width, reason: name);
      expect(picture.clear, isFalse, reason: '$name must not be see-through');
    }
  });

  test('light, dark and tinted come in the same sizes', () {
    Set<String> sizes(String wanted) => {
      for (final entry in entries)
        if (entry['idiom'] == 'universal' && look(entry) == wanted)
          '${entry['size']} ${entry['scale']}',
    };
    expect(sizes('light'), contains('1024x1024 1x'));
    expect(sizes('dark'), sizes('light'));
    expect(sizes('tinted'), sizes('light'));
    expect(
      entries.where((entry) => entry['idiom'] == 'ios-marketing').map(look),
      ['light'],
    );
  });

  test('no icon lies around that the iPhone never uses', () {
    final named = {for (final entry in entries) entry['filename']};
    final there = {
      for (final file in Directory(_icons).listSync())
        if (file.path.endsWith('.png')) file.uri.pathSegments.last,
    };
    expect(there, named);
  });

  test('Android has every layer and start screen in every size', () {
    const densities = {
      'mdpi': 1.0,
      'hdpi': 1.5,
      'xhdpi': 2.0,
      'xxhdpi': 3.0,
      'xxxhdpi': 4.0,
    };
    densities.forEach((density, times) {
      final sizes = {
        'mipmap-$density/ic_launcher': 48,
        for (final layer in ['background', 'foreground', 'monochrome'])
          'drawable-$density/ic_launcher_$layer': 108,
        'drawable-$density/splash': 288,
      };
      sizes.forEach((name, dp) {
        final picture = _webp('$_res/$name.webp');
        expect(picture.width, (dp * times).round(), reason: name);
        expect(picture.height, picture.width, reason: name);
      });
      expect(
        _webp('$_res/drawable-$density/ic_launcher_background.webp').clear,
        isFalse,
        reason: 'a phone would show black through the back layer',
      );
    });
  });
}
