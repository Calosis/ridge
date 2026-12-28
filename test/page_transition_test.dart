import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_package_theme.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:ridge/ui/ridge_zoom.dart';
import 'package:transition_lab/transition_lab.dart';

/// Opens and closes a page at night, and collects every bright surface that is
/// painted on the way.
Future<Set<Color>> _flashes(
  WidgetTester tester,
  void Function(BuildContext context) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(Brightness.dark),
      builder: (_, child) => RidgePackageTheme(child: child!),
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => ZoomSource(
              tag: 'source',
              child: TextButton(
                onPressed: () => open(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  final bright = <Color>{};
  var frames = 0;
  Future<void> watch() async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      frames++;
      for (final box in tester.widgetList<ColoredBox>(
        find.byType(ColoredBox),
      )) {
        if (box.color.a > 0 && box.color.computeLuminance() > .3) {
          bright.add(box.color);
        }
      }
    }
  }

  await tester.tap(find.text('Open'));
  await watch();
  await tester.pumpAndSettle();
  expect(find.text('Second'), findsOneWidget);
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await watch();
  await tester.pumpAndSettle();
  expect(find.text('Second'), findsNothing);
  expect(frames, 60);
  return bright;
}

const _second = Scaffold(body: Center(child: Text('Second')));

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('A page opens at night without a flash on \${platform.name}', (
      tester,
    ) async {
      expect(
        await _flashes(tester, (context) => ridgePush(context, _second)),
        isEmpty,
      );
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('A page zooms open at night without a flash', (tester) async {
    expect(
      await _flashes(
        tester,
        (context) => Navigator.of(context)
            .push(RidgeZoomRoute<void>(tag: 'source', builder: (_) => _second)),
      ),
      isEmpty,
    );
  });
}
