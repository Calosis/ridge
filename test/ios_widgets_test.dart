import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/ridge_links.dart';
import 'package:ridge/core/home_widgets/home_widgets.dart';
import 'package:ridge/core/home_widgets/widget_facts.dart';
import 'package:ridge/core/home_widgets/widget_timeline.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/theme/ridge_colors.dart';
import 'package:ridge/ui/landscape/campus_sky.dart';
import 'package:ridge/ui/landscape/landscape_look.dart';
import 'package:ridge/ui/landscape/mountain_art.dart';
import 'package:ridge/ui/landscape/mountain_trace.dart';

/// The iPhone draws Ridge's widgets with its own code, from copies of a few
/// things that belong to the app. These copies must not drift.
///
/// After a change to the landscape, or to what the widget file holds, make the
/// copies again, and then run the Swift tests on a Mac:
///
///     flutter test test/ios_widgets_test.dart --dart-define=RIDGE_WRITE=true
const _write = bool.fromEnvironment('RIDGE_WRITE');

const _widgets = 'ios/RidgeWidgets';

String _read(String path) => File(path).readAsStringSync();

DateTime _sast(String text) => DateTime.parse('$text:00+02:00').toUtc();

/// A made-up student on a made-up Tuesday. It is what the widget gallery of an
/// iPhone shows before there is anything of the student's own, and what the
/// Swift tests read.
Map<String, dynamic> _sample() {
  WidgetEvent lecture(
    String code,
    String name,
    String start,
    String end,
    String place, {
    String detail = 'Lecture',
  }) => WidgetEvent(
    title: code,
    code: code,
    name: name,
    start: _sast(start),
    end: _sast(end),
    detail: detail,
    place: place,
  );
  ShuttleRoute route(String number, String to, List<List<String>> rows) =>
      ShuttleRoute(
        id: number,
        number: number,
        name: 'Route $number',
        notice: '',
        sourceUrl: 'https://example.org/$number',
        tabs: [
          Timetable(
            label: 'Mon - Fri',
            gid: '0',
            rows: [
              ['UPPER CAMPUS', 'ROCHESTER', to],
              ...rows,
            ],
          ),
        ],
        checkedAt: _sast('2026-10-20T08:12'),
      );

  final checked = _sast('2026-10-20T08:12');
  return jsonDecode(
    jsonEncode({
      ...widgetSnapshot(
        now: _sast('2026-10-20T10:20'),
        facts: WidgetFacts(
          owner: 'sample',
          classes: [
            lecture(
              'CSC2002S',
              'Parallel and concurrent programming',
              '2026-10-20T10:00',
              '2026-10-20T10:45',
              'Leslie Social 2A',
            ),
            lecture(
              'INF2011S',
              'Systems analysis',
              '2026-10-20T12:00',
              '2026-10-20T12:45',
              'Computer Science 302',
            ),
            lecture(
              'MAM2000W',
              'Mathematics',
              '2026-10-20T14:00',
              '2026-10-20T16:00',
              'Snape 3B',
              detail: 'Tutorial',
            ),
            lecture(
              'INF2011S',
              'Systems analysis',
              '2026-10-21T09:00',
              '2026-10-21T09:45',
              'Computer Science 302',
            ),
            lecture(
              'CSC2002S',
              'Parallel and concurrent programming',
              '2026-10-23T10:00',
              '2026-10-23T10:45',
              'Leslie Social 2A',
            ),
          ],
          classesAt: checked,
          classesUntil: _sast('2026-11-03T00:00'),
          exams: [
            WidgetEvent(
              title: 'STA1000S',
              code: 'STA1000S',
              name: 'Introductory statistics',
              detail: 'Exam',
              start: _sast('2026-10-30T09:00'),
              end: _sast('2026-10-30T12:00'),
              place: 'Sports Centre',
              exam: true,
            ),
          ],
          work: [
            WidgetWork(
              id: 'https://activity.example/1',
              title: 'Quiz 4: threads and locks',
              due: _sast('2026-10-20T23:59'),
              course: 'CSC2002S',
            ),
            WidgetWork(
              id: 'https://activity.example/2',
              title: 'Group report, first draft',
              due: _sast('2026-10-22T17:00'),
              course: 'INF2011S',
            ),
            WidgetWork(
              id: 'https://activity.example/3',
              title: 'Hand-in 1',
              due: _sast('2026-10-19T17:00'),
              course: 'MAM2000W',
            ),
          ],
          workAt: checked,
        ),
        entries: [
          WidgetEvent(
            id: 'rowing@2026-10-21',
            title: 'Rowing',
            start: _sast('2026-10-21T17:00'),
            end: _sast('2026-10-21T18:00'),
            hue: RidgeHue.kelp.name,
          ),
        ],
        tasks: [
          WidgetWork(
            id: 'books',
            title: 'Return library books',
            due: _sast('2026-10-23T23:59'),
            own: true,
            wholeDay: true,
          ),
        ],
        routes: [
          route('9A', 'CLAREMONT', [
            ['10:20', '10:31', '10:44'],
            ['10:50', '11:01', '11:14'],
            ['16:20', '16:31', '16:44'],
          ]),
          route('4', 'HIDDINGH CAMPUS', [
            ['10:35', '10:46', '11:05'],
            ['13:05', '13:16', '13:35'],
          ]),
        ],
        stop: 'UPPER CAMPUS',
      ),
      'facts': const {'owner': 'sample'},
    }),
  ) as Map<String, dynamic>;
}

/// Which keys hold what kind of value: "day.frames[].head: int". The words may
/// change without a new sample, the shape may not.
Set<String> _shape(Object? value, [String path = '']) => switch (value) {
  final Map<String, dynamic> map => {
    for (final MapEntry(:key, :value) in map.entries)
      ..._shape(value, path.isEmpty ? key : '$path.$key'),
  },
  final List<dynamic> list => {
    for (final item in list) ..._shape(item, '$path[]'),
  },
  _ => {'$path: ${value.runtimeType}'},
};

// The mountain

double _area(List<Offset> p) {
  var sum = 0.0;
  for (var i = 0; i < p.length; i++) {
    final a = p[i], b = p[(i + 1) % p.length];
    sum += a.dx * b.dy - b.dx * a.dy;
  }
  return sum.abs() / 2;
}

/// Leaves out every point that nobody can see at the size of a widget.
List<Offset> _reduce(List<Offset> points, double tolerance) {
  if (points.length < 3) return points;
  final a = points.first, b = points.last;
  var worst = 0.0, at = 0;
  for (var i = 1; i < points.length - 1; i++) {
    final line = b - a, to = points[i] - a;
    final off = line.distance == 0
        ? to.distance
        : (line.dx * to.dy - line.dy * to.dx).abs() / line.distance;
    if (off > worst) (worst, at) = (off, i);
  }
  if (worst <= tolerance) return [a, b];
  return [
    ..._reduce(points.sublist(0, at + 1), tolerance),
    ..._reduce(points.sublist(at), tolerance).skip(1),
  ];
}

/// Outlines in tenths of a unit: a start, then steps. y points down.
String _outline(String trace, {double tolerance = .45, double least = 9}) => [
  for (final outline in trace.split(';').where((o) => o.isNotEmpty))
    if (tracePoints(outline) case final points
        when points.length > 2 && _area(points) >= least)
      () {
        var x = 0, y = 0;
        return [
          for (final point in _reduce(points, tolerance))
            () {
              final nx = (point.dx * 10).round(), ny = (point.dy * 10).round();
              final step = '${nx - x},${ny - y}';
              (x, y) = (nx, ny);
              return step;
            }(),
        ].join(' ');
      }(),
].join(';');

String _hex(Color color) =>
    '0x${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// The colours of one scene, after MountainArt._paintMassif, SkyArt and
/// _DuneArt. The hours are those of the pictures that Android shows, in
/// test/gallery/home_widget_scenes_test.dart.
List<Color> _colours(String scene, Brightness brightness) {
  final hour = {'dawn': 6.1, 'day': 11.0, 'golden': 18.75, 'night': 22.5};
  final at = hour[scene] ?? 13.0;
  final date = DateTime.utc(2026, 11, 15, at.floor(), (at % 1 * 60).round());
  final sky = (scene == 'navy' ? CampusSky.brand : CampusSky.at(date))
      .forAppearance(brightness);
  final light = MountainLight.at(date, null);

  List<Color> rock(Color base, double depth, double haze) {
    Color far(Color c, [double more = 0]) =>
        Color.lerp(c, sky.bottom, math.min(1, depth + more))!;
    Color face(double tone, double strength) =>
        far(tone > 0 ? sky.light : sky.shade).withValues(
          alpha: (tone.abs() * strength * (1 - depth * .55)).clamp(0.0, .82),
        );
    return [
      far(base),
      far(base, haze),
      face(light.cliff, 1.1),
      face(light.east, 1.5),
      face(light.west, 1.5),
      face(light.eastSteep - light.east, 1.7),
      face(light.westSteep - light.west, 1.7),
    ];
  }

  final glow = sky.isDark ? Color.lerp(sky.sun, sky.bottom, .55)! : sky.sun;
  final dune = Color.lerp(sky.ridge, sky.bottom, .3)!;
  return [
    sky.top,
    sky.mid,
    sky.bottom,
    sky.sun,
    glow.withValues(alpha: sky.isDark ? .34 : .5),
    dune,
    Color.lerp(dune, sky.bottom, .55)!,
    ...rock(sky.back, .5, .3),
    ...rock(sky.ridge, .14, .5),
    ...rock(sky.ridge, .05, .5),
  ];
}

String _scenery() {
  final ridge = RegExp('<string name="widget_ridge"[^>]*>([^<]*)<').firstMatch(
    _read('android/app/src/main/res/values/widget_strings.xml'),
  )![1]!;
  final shapes = {
    'apostles': MountainTrace.apostles,
    'table': MountainTrace.table,
    'devilsPeak': MountainTrace.devilsPeak,
    'lionsHead': MountainTrace.lionsHead,
    'signalHill': MountainTrace.signalHill,
  };
  String faces(String trace) => _outline(trace, tolerance: .6, least: 14);
  final out = StringBuffer('''
// Made by test/ios_widgets_test.dart from Ridge's own landscape. Do not edit.
//
// Outlines are "x,y" in tenths of a unit: a start, then steps, with ";" between
// them. y is 0 on the horizon and points down. Table Mountain is traced from
// public elevation data (Terrain Tiles on AWS; SRTM courtesy of USGS).

enum SceneryData {
  /// The skyline in a box of 400 by 100, for covers and empty widgets.
  static let ridge =
    "$ridge"

  /// From back to front: the skyline, the cliffs, and the rock that turns left
  /// and right, with its steeper parts.
  static let massifs: [[String]] = [
''');
  for (final MapEntry(key: name, value: trace) in shapes.entries) {
    out.writeln('    // $name');
    out.writeln('    [');
    for (final outline in [
      _outline(trace.skyline),
      faces(trace.cliff),
      faces(trace.east),
      faces(trace.west),
      faces(trace.eastSteep),
      faces(trace.westSteep),
    ]) {
      out.writeln('      "$outline",');
    }
    out.writeln('    ],');
  }
  out.write('''
  ]

  /// Colours as 0xAARRGGBB: the sky from top to horizon, the sun or moon and
  /// its glow, the far hill at its top and foot. Then for the far mountains,
  /// the table and the near peaks each: rock, foot, cliff, left, right, steep
  /// left, steep right.
  static let colours: [String: [UInt32]] = [
''');
  for (final scene in ['dawn', 'day', 'golden', 'night', 'navy']) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final colours = _colours(scene, brightness).map(_hex).toList();
      out.writeln(
        '    "$scene${brightness == Brightness.dark ? ' dark' : ''}": [',
      );
      for (var i = 0; i < colours.length; i += 7) {
        out.writeln('      ${colours.skip(i).take(7).join(', ')},');
      }
      out.writeln('    ],');
    }
  }
  out.write('''
  ]
}
''');
  return '$out';
}

void main() {
  test('the scenery is the one that Ridge paints', () {
    final file = File('$_widgets/SceneryData.swift');
    if (_write) file.writeAsStringSync(_scenery());
    expect(
      file.readAsStringSync(),
      _scenery(),
      reason: 'Write it again with --dart-define=RIDGE_WRITE=true',
    );
  });

  test('the sample has the shape of what Ridge writes', () {
    final file = File('$_widgets/Sample.json');
    final now = _sample();
    if (_write) file.writeAsStringSync('${jsonEncode(now)}\n');
    expect(
      _shape(jsonDecode(file.readAsStringSync())),
      _shape(now),
      reason:
          'Write it again with --dart-define=RIDGE_WRITE=true, and check '
          'that WidgetSnapshot.swift knows the new key',
    );
  });

  // What the two sides have to agree on, because neither can see the other.

  final swift = {
    for (final file in Directory(_widgets).listSync(recursive: true))
      if (file is File && file.path.endsWith('.swift'))
        file.path.split('/').last: file.readAsStringSync(),
  };

  test('the widgets carry the names that Ridge uses', () {
    final kinds = RegExp(
      r'enum HomeWidget: String, CaseIterable \{\s*case ([^\n]+)',
    ).firstMatch(swift['WidgetSchedule.swift']!)![1]!;
    expect(kinds.split(', '), HomeWidgetKind.values.map((kind) => kind.name));
    for (final kind in HomeWidgetKind.values) {
      expect(swift['RidgeWidgets.swift'], contains('"${kind.title}"'));
      expect(swift['RidgeWidgets.swift'], contains('"${kind.description}."'));
    }
  });

  test('a tap reaches every place that Ridge knows, and no other', () {
    final places = RegExp(r'places: Set<String> = \[([^\]]+)\]')
        .firstMatch(_read('ios/Runner/RidgeLinks.swift'))![1]!;
    expect(
      RegExp('"([^"]+)"').allMatches(places).map((match) => match[1]).toSet(),
      {for (final place in RidgePlace.values) place.name},
    );
    final links = [
      for (final text in swift.values)
        ...RegExp('"(ridge://[^"]*)"').allMatches(text).map((m) => m[1]),
    ];
    expect(links, isNotEmpty);
    expect(links.map(RidgeLink.parse), everyElement(isNotNull));
    // Flutter would otherwise take a link for a route of its own.
    final info = _read('ios/Runner/Info.plist').replaceAll(RegExp(r'\s'), '');
    expect(info, contains('<string>ridge</string>'));
    expect(info, contains('<key>FlutterDeepLinkingEnabled</key><false/>'));
  });

  test('the app and its widgets share one folder, under one name', () {
    const app = 'za.ridge';
    final group = RegExp('static let group = "([^"]+)"')
        .firstMatch(swift['WidgetStore.swift']!)![1];
    expect(group, 'group.$app');
    for (final path in [
      'ios/Runner/Runner.entitlements',
      '$_widgets/RidgeWidgets.entitlements',
    ]) {
      final groups = RegExp('<string>([^<]*)</string>')
          .allMatches(_read(path))
          .map((match) => match[1]);
      expect(groups, [group], reason: path);
    }

    final ids = RegExp('PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);')
        .allMatches(_read('ios/Runner.xcodeproj/project.pbxproj'));
    final count = <String, int>{};
    for (final id in ids) {
      count.update(id[1]!, (n) => n + 1, ifAbsent: () => 1);
    }
    // One each for debug, profile and release.
    expect(count, {app: 3, '$app.widgets': 3, '$app.RunnerTests': 3});
    expect(_read('.github/workflows/ios.yml'), contains(' = $app.widgets\n'));
    for (final path in ['ios/Runner/Info.plist', '$_widgets/Info.plist']) {
      expect(
        _read(path),
        matches(r'<key>CFBundleDisplayName</key>\s*<string>Ridge</string>'),
      );
    }
  });

  test('the paper and ink are those of Ridge', () {
    final style = swift['WidgetStyle.swift']!.replaceAll('_', '');
    for (final (name, day, night) in [
      ('canvas', RidgeColors.day.canvas, RidgeColors.night.canvas),
      ('surface', RidgeColors.day.surface, RidgeColors.night.surface),
      ('line', RidgeColors.day.line, RidgeColors.night.line),
      ('ink', RidgeColors.day.ink, RidgeColors.night.ink),
      ('ink2', RidgeColors.day.ink2, RidgeColors.night.ink2),
      ('ink3', RidgeColors.day.ink3, RidgeColors.night.ink3),
    ]) {
      expect(
        style,
        contains('var $name: Color { own(${_hex(day)}, ${_hex(night)},'),
      );
    }
  });

  test('Xcode builds every file of the widgets', () {
    final project = _read('ios/Runner.xcodeproj/project.pbxproj');
    final info = _read('$_widgets/Info.plist');
    for (final file in Directory(
      _widgets,
    ).listSync(recursive: true).whereType<File>()) {
      final name = file.path.split('/').last;
      if (name == 'Info.plist' || name.endsWith('.entitlements')) {
        expect(project, contains('RidgeWidgets/$name;'));
      } else {
        final phase = name.endsWith('.swift') ? 'Sources' : 'Resources';
        expect(project, contains('/* $name in $phase */'));
      }
      if (name.endsWith('.ttf')) expect(info, contains('<string>$name<'));
    }
    // Whoever signs Ridge fills in a team of their own.
    expect(project, isNot(contains('DEVELOPMENT_TEAM')));
  });
}
