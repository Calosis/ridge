import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_colors.dart';
import 'package:ridge/ui/landscape/landscape_view.dart';
import 'package:ridge/ui/landscape/scene_light.dart';

import 'gallery.dart';
import 'home_widget_pictures.dart';

/// The pictures on the home screen widgets: Table Mountain, the road with the
/// Jammie, the desk and the lecture hall.
///
/// A launcher cannot run Ridge's painters, so the widgets carry their scenes as
/// pictures made by them. After a change to one of them, draw them again and
/// convert them:
///
///     flutter test test/gallery/home_widget_scenes_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true --dart-define=RIDGE_SHOTS=scenes
///     python3 tools/home_widget_scenes.py scenes
///
/// A widget cuts off the sides of a picture and never its foot, so for every
/// scene there are some shapes to choose from.
void main() {
  // The names that _skyFrames in widget_timeline.dart uses.
  DateTime at(double hour) =>
      DateTime.utc(2026, 11, 15, hour.floor(), (hour % 1 * 60).round());
  final hours = {
    'dawn': at(6.1),
    'day': at(11),
    'golden': at(18.6),
    'night': at(22.5),
  };

  // The table stands to the right of the date.
  const skies = {
    '_tall': (
      size: Size(400, 160),
      view: LandscapeView(center: .5, zoom: .94, anchor: .60),
    ),
    '': (
      size: Size(400, 111),
      view: LandscapeView(
        center: .5,
        zoom: .9,
        anchor: .64,
        wide: WideFraming(
          center: .5,
          anchor: .625,
          zoom: .72,
          reach: .51,
          sink: 0,
        ),
      ),
    ),
    '_wide': (
      size: Size(700, 118),
      view: LandscapeView(
        center: .5,
        zoom: .9,
        anchor: .62,
        wide: WideFraming(
          center: .5,
          anchor: .64,
          zoom: .5,
          reach: .56,
          sink: 0,
        ),
      ),
    ),
  };
  for (final MapEntry(key: scene, value: hour) in {
    ...hours,
    'navy': null,
  }.entries) {
    for (final MapEntry(key: suffix, value: shape) in skies.entries) {
      galleryTest('the $scene sky$suffix', (tester, brightness, look) async {
        await _paint(
          tester,
          WidgetSky(
            hour: hour,
            paper:
                (brightness == Brightness.dark
                        ? RidgeColors.night
                        : RidgeColors.day)
                    .surface,
            brightness: brightness,
            view: shape.view,
            words: const Rect.fromLTWH(28, 14, 150, 56),
          ),
          shape.size,
          3,
        );
        await shoot(tester, 'widget_sky_$scene$suffix-$look');
      });
    }
  }

  // Pixels for each unit, so that nothing is larger than a phone shows it.
  const shapes = {
    '_small': (width: 184.0, scale: 2.7),
    '': (width: 276.0, scale: 3.9),
    '_wide': (width: 386.0, scale: 2.8),
  };
  for (final MapEntry(key: scene, value: hour) in hours.entries) {
    galleryTest('the road and the rooms, $scene', (
      tester,
      brightness,
      look,
    ) async {
      final light = SceneLight.at(hour, brightness);
      Future<void> save(
        String name,
        CustomPainter painter,
        double width,
        double scale,
      ) async {
        await _paint(
          tester,
          CustomPaint(painter: painter),
          Size(width, widgetPicture),
          scale,
        );
        await shoot(tester, '$name-$look');
      }

      for (final MapEntry(key: suffix, value: shape) in shapes.entries) {
        for (final (name, painter) in [
          ('road', WidgetRoadPainter(light)),
          ('desk', WidgetDeskPainter(light, life: false)),
          ('hall', WidgetHallPainter(light, life: false)),
        ]) {
          await save(
            'widget_${name}_$scene$suffix',
            painter,
            shape.width,
            shape.scale,
          );
        }
      }
      for (final (name, painter) in [
        ('bus', WidgetBusPainter(light)),
        ('work', WidgetDeskPainter(light, life: true)),
        ('class', WidgetHallPainter(light, life: true)),
      ]) {
        await save('widget_${name}_$scene', painter, widgetOver, 3.9);
      }
    });
  }
}

Future<void> _paint(
  WidgetTester tester,
  Widget picture,
  Size size,
  double scale,
) async {
  await pumpGallery(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(size: size, child: picture),
    ),
    size: size,
    insets: EdgeInsets.zero,
    settle: false,
  );
  tester.view
    ..physicalSize = size * scale
    ..devicePixelRatio = scale;
  await tester.pump();
}
