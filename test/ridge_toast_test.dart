import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance() + .05, b.computeLuminance() + .05);
  return x > y ? x / y : y / x;
}

void main() {
  for (final brightness in Brightness.values) {
    test('Toast actions can be read (${brightness.name})', () {
      final toast = ridgeTheme(brightness).snackBarTheme;
      expect(
        _contrast(toast.actionTextColor!, toast.backgroundColor!),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  for (final reader in [false, true]) {
    testWidgets(
      'Undo leaves by itself unless a screen reader is on ($reader)',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(accessibleNavigation: reader);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(Brightness.light),
            home: const Scaffold(body: Text('Inbox')),
          ),
        );
        showRidgeToast(
          tester.element(find.text('Inbox')),
          'Archived',
          action: 'Undo',
          onAction: () {},
        );
        await tester.pumpAndSettle();
        expect(find.text('Undo'), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(find.text('Undo'), reader ? findsOneWidget : findsNothing);
      },
    );
  }

  // The window, the keyboard, and whether a page without a bar lies on top.
  for (final (name, size, keyboard, covered) in [
    ('phone', const Size(412, 915), 0.0, false),
    ('phone with the keyboard open', const Size(412, 915), 300.0, false),
    ('small phone', const Size(320, 640), 0.0, false),
    ('tablet', const Size(1280, 800), 0.0, false),
    ('page without a bar on top', const Size(412, 915), 0.0, true),
  ]) {
    testWidgets('A toast leaves the bar at the bottom alone ($name)', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1
        ..viewPadding = const FakeViewPadding(bottom: 24)
        ..padding = FakeViewPadding(bottom: keyboard > 0 ? 0 : 24)
        ..viewInsets = FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.reset);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: RidgePage(
            title: 'Plan',
            bottomBar: RidgeActionBar(
              child: RidgeButton(label: 'Save', onPressed: () => taps++),
            ),
            children: const [Text('Study')],
          ),
        ),
      );
      if (covered) {
        ridgePush(
          tester.element(find.text('Study')),
          const RidgePage(title: 'Topic', children: [Text('Threads')]),
        );
        await tester.pumpAndSettle();
      }
      showRidgeToast(
        tester.element(find.text(covered ? 'Threads' : 'Study')),
        'Left out',
        action: 'Undo',
        onAction: () {},
      );
      await tester.pumpAndSettle();
      if (covered) {
        // Back at its usual place, just above the system bar.
        expect(tester.getBottomLeft(find.text('Undo')).dy, greaterThan(840));
        return;
      }
      await tester.tap(find.text('Save'));
      expect(taps, 1);
      final undo = tester.getRect(find.text('Undo'));
      final save = tester.getRect(find.byType(RidgeActionBar));
      expect(undo.bottom, lessThan(save.top));
      expect(save.top - undo.bottom, lessThan(48));
    });
  }
}
