import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:ridge/core/home_widgets/home_widgets.dart';
import 'package:ridge/theme/ridge_colors.dart';
import 'package:ridge/ui/landscape/ridge_line.dart';

/// The home-screen widgets are drawn by Android, from copies of a few things
/// that belong to Ridge's own theme. These copies must not drift.
void main() {
  const res = 'android/app/src/main/res';
  String read(String path) => File(path).readAsStringSync();
  Map<String, String> values(String path, String tag) => {
    for (final match in RegExp(
      '<$tag name="([^"]+)"[^>]*>([^<]*)</$tag>',
    ).allMatches(read(path)))
      match[1]!: match[2]!,
  };

  test('the colours are those of the theme', () {
    String hex(Color color) =>
        '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
    void check(String folder, RidgeColors c) {
      final colors = values('$res/$folder/widget_colors.xml', 'color');
      final expected = {
        'canvas': c.canvas,
        'surface': c.surface,
        'line': c.line,
        'ink': c.ink,
        'ink2': c.ink2,
        'ink3': c.ink3,
        'sun': c.sun,
      };
      for (final MapEntry(:key, :value) in expected.entries) {
        expect(colors['widget_$key'], hex(value), reason: '$folder $key');
      }
    }

    check('values', RidgeColors.day);
    check('values-night', RidgeColors.night);
  });

  test('the names and descriptions are those in Ridge', () {
    final strings = values('$res/values/widget_strings.xml', 'string');
    final kotlin = read('android/app/src/main/kotlin/za/ridge/HomeWidgets.kt');
    for (final kind in HomeWidgetKind.values) {
      final key = kind.name.replaceAllMapped(
        RegExp('[A-Z]'),
        (letter) => '_${letter[0]!.toLowerCase()}',
      );
      expect(strings['widget_$key'], kind.title);
      expect(strings['widget_${key}_about'], '${kind.description}.');
      expect(kotlin, contains('("${kind.name}", '));
    }
  });

  test('every widget can be picked, with a picture for day and night', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    for (final kind in HomeWidgetKind.values) {
      final key = kind.name == 'upNext' ? 'up_next' : kind.name;
      final name = kind.name[0].toUpperCase() + kind.name.substring(1);
      final receiver = RegExp('<receiver[^>]*"\\.${name}Widget"[^>]*>')
          .firstMatch(manifest)![0]!;
      // The You page offers all four.
      expect(receiver, isNot(contains('enabled="false"')));

      final about = read('$res/xml/widget_$key.xml');
      expect(about, contains('"@drawable/widget_preview_$key"'));
      expect(about, contains('"@string/widget_${key}_about"'));
      for (final folder in ['drawable-xhdpi', 'drawable-night-xhdpi']) {
        final picture = File('$res/$folder/widget_preview_$key.webp');
        expect(picture.existsSync(), isTrue, reason: picture.path);
      }
    }
  });

  test('the ridge is the one that Ridge draws', () {
    final points = [
      for (final point in values(
        '$res/values/widget_strings.xml',
        'string',
      )['widget_ridge']!.split(' '))
        [for (final number in point.split(',')) double.parse(number)],
    ];
    final bounds = mountainContour().getBounds();
    double least(int i) =>
        points.map((p) => p[i]).reduce((a, b) => a < b ? a : b);
    expect(least(1), closeTo(bounds.top, .1));
    expect(points.first, [0, 92]);
    expect(points.last.first, 400);
  });

  test('a launcher can inflate every layout', () {
    const allowed = {
      'framelayout',
      'linearlayout',
      'relativelayout',
      'imageview',
      'textview',
    };
    final layouts = Directory('$res/layout')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.split('/').last.startsWith('widget_'));
    expect(layouts, isNotEmpty);
    for (final file in layouts) {
      final tags = html
          .parse(file.readAsStringSync().replaceAll('/>', '></x>'))
          .body!
          .querySelectorAll('*')
          .map((element) => element.localName)
          .toSet();
      expect(tags.difference(allowed), isEmpty, reason: file.path);
      // Fonts of an app do not load there either.
      expect(file.readAsStringSync(), isNot(contains('@font/')));
    }
  });
}
