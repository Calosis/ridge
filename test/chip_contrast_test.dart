import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/theme/ridge_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('choice and filter labels retain contrast in $brightness', (
      tester,
    ) async {
      var selected = true;
      final theme = ridgeTheme(brightness);
      final colors = theme.extension<RidgeColors>()!;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => Column(
                children: [
                  ChoiceChip(
                    label: const Text('All routes · 15'),
                    selected: selected,
                    onSelected: (value) => update(() => selected = value),
                  ),
                  FilterChip(
                    label: const Text('Filter'),
                    selected: selected,
                    onSelected: (value) => update(() => selected = value),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      Color foreground(String label) =>
          DefaultTextStyle.of(tester.element(find.text(label))).style.color!;
      double contrast(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return ((x > y ? x : y) + .05) / ((x < y ? x : y) + .05);
      }

      for (final label in ['All routes · 15', 'Filter']) {
        expect(foreground(label), colors.onPrimary);
        expect(
          contrast(foreground(label), colors.primary),
          greaterThanOrEqualTo(4.5),
        );
      }
      await tester.tap(find.text('All routes · 15'));
      await tester.pumpAndSettle();
      for (final label in ['All routes · 15', 'Filter']) {
        expect(foreground(label), colors.ink);
        expect(
          contrast(foreground(label), colors.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
