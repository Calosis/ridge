import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';

import 'gallery.dart';
import 'landscape_headers.dart';

/// Contact sheets of the campus landscape, for looking at.
///
///     flutter test test/gallery/landscape_gallery_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true \
///       --dart-define=RIDGE_GALLERY_DIR=/tmp/ridge-landscape
///
/// Without the define it only checks that every scene paints.
const _capture = bool.fromEnvironment('RIDGE_SCREENSHOTS');
const _directory = String.fromEnvironment(
  'RIDGE_GALLERY_DIR',
  defaultValue: '/tmp/ridge-landscape',
);

const _light = Brightness.light;
const _dark = Brightness.dark;

DateTime _at(double hour, {int month = 11, int day = 15}) =>
    DateTime.utc(2026, month, day, hour.floor(), ((hour % 1) * 60).round());

class _Tile {
  const _Tile(
    this.label, {
    required this.date,
    this.brightness = _light,
    this.weather,
    this.view = LandscapeView.today,
    this.width = 400,
    this.height = 320,
    this.title,
  });

  final String label;
  final DateTime date;
  final Brightness brightness;
  final CampusWeatherKind? weather;
  final LandscapeView view;
  final double width;
  final double height;

  /// A page title instead of the Today greeting.
  final String? title;

  /// How much of the page to show underneath.
  double get below => 36;

  Widget build() => Theme(
    data: ridgeTheme(brightness),
    child: Builder(
      builder: (context) => DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyMedium!,
        child: _picture(context),
      ),
    ),
  );

  Widget _picture(BuildContext context) {
    final sky = CampusSky.at(date)
        .forAppearance(brightness)
        .forWeather(weather);
    final ink = sky.text;
    return ColoredBox(
      color: context.rc.canvas,
      child: SizedBox(
        width: width,
        height: height + below,
        child: ClipRect(
          child: Column(
            children: [
              CampusLandscape(
                date: date,
                height: height,
                weather: weather,
                view: view,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    title == null ? 62 : 64,
                    20,
                    0,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title ?? 'Good day,\nThandi.',
                          style: RidgeType.title.copyWith(
                            fontSize: title == null ? 38 : 32,
                            color: ink,
                          ),
                        ),
                        SizedBox(height: title == null ? 10 : 5),
                        Text(
                          title == null ? '22°C' : 'Week 12 of 13',
                          style: TextStyle(
                            fontSize: title == null ? 22 : 13.5,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: below,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      label,
                      style: TextStyle(
                        fontFamily: RidgeType.family,
                        fontSize: 11,
                        color: context.rc.ink2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final _sheets = <String, (int columns, List<_Tile>)>{
  'preview': (
    2,
    [
      for (final (name, hour) in const [
        ('Morning 07:30', 7.5),
        ('Midday 12:30', 12.5),
        ('Golden hour 18:50', 18.85),
        ('Dusk 19:55', 19.9),
        ('Night 22:30', 22.5),
      ])
        for (final brightness in [_light, _dark])
          _Tile(name, date: _at(hour), brightness: brightness),
    ],
  ),
  'detail': (
    1,
    [
      _Tile('10:00', date: _at(10), weather: CampusWeatherKind.partlyCloudy),
      _Tile('08:10', date: _at(8.17)),
      _Tile(
        '18:20',
        date: _at(18.33),
        view: LandscapeView.amathuba,
        height: 190,
      ),
      _Tile('21:30', date: _at(21.5), brightness: _dark),
    ],
  ),
  'preview-short': (
    2,
    [
      for (final (name, view) in _views.skip(1))
        for (final (hour, brightness) in const [
          (9.0, _light),
          (15.0, _dark),
          (18.75, _light),
          (21.5, _dark),
        ])
          _Tile(
            '$name ${hour.floor()}h',
            date: _at(hour),
            view: view,
            title: name,
            height: 199,
            brightness: brightness,
          ),
    ],
  ),
  'preview-weather': (
    2,
    [
      for (final (weather, day, evening) in const [
        (CampusWeatherKind.partlyCloudy, 10.0, 18.6),
        (CampusWeatherKind.overcast, 11.0, 14.0),
        (CampusWeatherKind.fog, 8.0, 21.5),
        (CampusWeatherKind.rain, 13.0, 22.5),
        (CampusWeatherKind.snow, 9.0, 21.0),
        (CampusWeatherKind.thunderstorm, 15.0, 20.0),
      ]) ...[
        _Tile(
          '${weather.name} ${day.floor()}h',
          date: _at(day),
          weather: weather,
        ),
        _Tile(
          '${weather.name} ${evening.floor()}h',
          date: _at(evening),
          weather: weather,
          brightness: _dark,
        ),
      ],
    ],
  ),
  'hours_light': (4, _hours(_light)),
  'hours_dark': (4, _hours(_dark)),
  'weather': (
    4,
    [
      for (final weather in CampusWeatherKind.values)
        for (final hour in const [10.0, 22.5])
          for (final brightness in [_light, _dark])
            _Tile(
              '${weather.name} ${hour.floor()}h',
              date: _at(hour),
              weather: weather,
              brightness: brightness,
            ),
    ],
  ),
  'views': (
    4,
    [
      for (final (name, view) in _views)
        for (final (hour, brightness) in const [
          (9.0, _light),
          (18.85, _light),
          (15.0, _dark),
          (21.5, _dark),
        ])
          _Tile(
            '$name ${hour.floor()}h',
            date: _at(hour),
            view: view,
            title: name,
            height: 190,
            brightness: brightness,
          ),
    ],
  ),
  'widths': (
    1,
    [
      for (final (width, height) in const [
        (320.0, 304.0),
        (412.0, 320.0),
        (800.0, 320.0),
        (900.0, 190.0),
        (320.0, 150.0),
      ])
        _Tile(
          '${width.toInt()} x ${height.toInt()}',
          date: _at(17.5),
          width: width,
          height: height,
          title: height < 200 ? 'Schedule' : null,
          view: height < 200 ? LandscapeView.schedule : LandscapeView.today,
        ),
    ],
  ),
  'seasons': (
    4,
    [
      for (final month in const [3, 6, 9, 12])
        for (final hour in const [8.5, 12.5, 17.3, 20.0])
          _Tile('month $month, $hour', date: _at(hour, month: month, day: 21)),
    ],
  ),
};

const _views = [
  ('Today', LandscapeView.today),
  ('Schedule', LandscapeView.schedule),
  ('Amathuba', LandscapeView.amathuba),
  ('Hub', LandscapeView.hub),
];

List<_Tile> _hours(Brightness brightness) => [
  for (final hour in const [
    0.0, 4.2, 5.0, 5.4, 5.8, 6.5, 7.5, 9.0, //
    11.0, 12.5, 14.0, 16.0, 17.5, 18.5, 19.0, 19.4, //
    19.7, 20.0, 20.5, 21.5,
  ])
    _Tile(
      '${hour.floor()}:${((hour % 1) * 60).round().toString().padLeft(2, '0')}',
      date: _at(hour),
      brightness: brightness,
    ),
];

/// The skyline at the sizes the loader, notices and empty states use.
Widget _marks(Brightness brightness) => Theme(
  data: ridgeTheme(brightness),
  child: Builder(
    builder: (context) => ColoredBox(
      color: context.rc.canvas,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          spacing: 28,
          children: [
            for (final (width, height) in const [
              (210.0, 70.0),
              (110.0, 32.0),
              (75.0, 24.0),
              (31.0, 14.0),
            ])
              SizedBox(
                width: width,
                height: height,
                child: RidgeLine(color: context.rc.primary),
              ),
            const SizedBox(
              width: 100,
              height: 32,
              child: RidgeLine(start: .2, progress: .7),
            ),
          ],
        ),
      ),
    ),
  ),
);

Future<void> _save(WidgetTester tester, GlobalKey key, String name) async {
  if (!_capture) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(
      pixelRatio:
          const {
            'preview': 2.0,
            'preview-short': 2.0,
            'preview-weather': 2.0,
            'views': 1.5,
            'preview-sizes': 1.5,
            'sizes-weather': 1.5,
            'detail': 4.0,
            'marks': 4.0,
          }[name] ??
          1,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(_directory).create(recursive: true);
    await File('$_directory/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    // The real headers would not fit with the wide test font.
    await loadGalleryFonts();
    if (!_capture) return;
    for (final file in Directory('assets/fonts').listSync()) {
      final font = file.uri.pathSegments.last;
      if (!font.endsWith('.ttf')) continue;
      await (FontLoader(
        font.replaceAll('.ttf', ''),
      )..addFont(rootBundle.load('assets/fonts/$font'))).load();
    }
  });

  for (final MapEntry(key: name, value: (columns, tiles)) in _sheets.entries) {
    testWidgets('Landscape sheet: $name', (tester) async {
      final rows = [
        for (var i = 0; i < tiles.length; i += columns)
          tiles.sublist(i, (i + columns).clamp(0, tiles.length)),
      ];
      final size = Size(
        name == 'widths' ? 900 : tiles.first.width * columns,
        rows.fold(0, (h, row) => h + row.first.height + row.first.below),
      );
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Material(
            child: RepaintBoundary(
              key: key,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final row in rows)
                    Row(children: [for (final tile in row) tile.build()]),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _save(tester, key, name);
      await tester.pumpWidget(const SizedBox());
    });
  }

  // Real pages, since their titles and buttons decide what the mountain has to
  // stay clear of.
  for (final MapEntry(key: name, value: weathers) in const {
    'preview-sizes': <CampusWeatherKind?>[null, null, null],
    'sizes-weather': <CampusWeatherKind?>[
      CampusWeatherKind.partlyCloudy,
      CampusWeatherKind.rain,
      CampusWeatherKind.thunderstorm,
    ],
  }.entries) {
    testWidgets('Landscape sheet: $name', (tester) async {
      const devices = {
        'phone': 380.0,
        'phone-side': 170.0,
        'foldable': 300.0,
        'tablet': 420.0,
        'tablet-side': 290.0,
      };
      const width = 2620.0;
      tester.view.physicalSize = const Size(width, 5200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final morning = _at(8.5), day = _at(14.5), evening = _at(18.7);
      final night = _at(21.5);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: const Color(0xFF5A5A5A),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final MapEntry(key: device, value: height)
                        in devices.entries)
                      for (final (page, date, brightness, weather) in [
                        (LandscapePage.today, morning, _light, weathers[0]),
                        (LandscapePage.today, night, _dark, weathers[1]),
                        (LandscapePage.schedule, evening, _light, weathers[0]),
                        (LandscapePage.amathuba, day, _dark, weathers[2]),
                        (LandscapePage.hub, morning, _light, weathers[1]),
                        (LandscapePage.schedule, night, _dark, weathers[2]),
                      ])
                        LandscapeHeader(
                          page,
                          device: device,
                          date: date,
                          brightness: brightness,
                          weather: weather,
                          height: height,
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _save(tester, key, name);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Landscape sheet: marks', (tester) async {
    tester.view.physicalSize = const Size(720, 236);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: Column(children: [_marks(_light), _marks(_dark)]),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await _save(tester, key, 'marks');
  });
}
