import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

void main() {
  for (final still in [false, true]) {
    testWidgets('RidgeResize follows its child (reduced motion: $still)', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      var height = 40.0;
      late StateSetter change;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                change = setState;
                return RidgeResize(
                  child: SizedBox(key: const Key('child'), height: height),
                );
              },
            ),
          ),
        ),
      );
      double shown() => tester.getSize(find.byType(RidgeResize)).height;
      expect(shown(), 40);

      change(() => height = 200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(shown(), still ? 200 : inExclusiveRange(40, 200));
      await tester.pumpAndSettle();
      expect(shown(), 200);
      expect(tester.takeException(), isNull);
    });
  }
}
