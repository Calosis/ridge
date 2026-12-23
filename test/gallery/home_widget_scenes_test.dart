import 'package:material_ui/material_ui.dart';
import 'package:ridge/ui/campus_landscape.dart';

import 'gallery.dart';

/// The pictures of Table Mountain behind the date on the Today widget.
///
/// A launcher cannot run Ridge's landscape painter, so the widget carries the
/// scenes as pictures made by that painter. After a change to the landscape,
/// render them again and convert them to WebP in
/// android/app/src/main/res/drawable-nodpi and drawable-night-nodpi:
///
///     flutter test test/gallery/home_widget_scenes_test.dart \
///       --dart-define=RIDGE_SCREENSHOTS=true --dart-define=RIDGE_SHOTS=scenes
///
/// The widget crops the sides and never the foot, where the front hill has the
/// colour of the page below. So each picture is wider than the header it is for.
void main() {
  // The names that _skyFrames in widget_timeline.dart uses.
  final hours = {
    'dawn': 6.1,
    'day': 11.0,
    'golden': 18.75,
    'night': 22.5,
    'navy': 11.0,
  };
  // The table stands to the right of the date.
  const shapes = {
    '': (
      size: Size(420, 120),
      view: LandscapeView(center: .5, zoom: .86, anchor: .64, sink: .06),
    ),
    '_wide': (
      size: Size(840, 120),
      view: LandscapeView(
        center: .5,
        zoom: .86,
        anchor: .7,
        sink: .06,
        wide: WideFraming(center: .5, anchor: .7, zoom: .8, sink: .06),
      ),
    ),
  };

  for (final MapEntry(key: scene, value: hour) in hours.entries) {
    for (final MapEntry(key: suffix, value: shape) in shapes.entries) {
      galleryTest('the $scene sky$suffix', (tester, brightness, look) async {
        await pumpGallery(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: CampusLandscape(
              date: DateTime.utc(
                2026,
                11,
                15,
                hour.floor(),
                (hour % 1 * 60).round(),
              ),
              height: shape.size.height,
              campusLight: scene != 'navy',
              view: shape.view,
              child: const SizedBox.shrink(),
            ),
          ),
          brightness: brightness,
          size: shape.size,
          insets: EdgeInsets.zero,
          settle: false,
        );
        tester.view
          ..physicalSize = shape.size * 3
          ..devicePixelRatio = 3;
        await tester.pump();
        await shoot(tester, 'widget_sky_$scene$suffix-$look');
      });
    }
  }
}
