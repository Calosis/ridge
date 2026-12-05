import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_date_picker.dart';
import 'package:ridge/ui/ridge_select.dart';
import 'package:ridge/ui/ridge_time_picker.dart';

void main() {
  testWidgets('Android date and time sheets reach all three screen edges', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = ridgeTheme(Brightness.light);
    final date = DateTime.utc(2026, 11, 17);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showScheduleDatePicker(
                    context: context,
                    initialDate: date,
                    today: date,
                  ),
                  child: const Text('Date'),
                ),
                TextButton(
                  onPressed: () => showRidgeTimePicker(
                    context: context,
                    initialTime: const TimeOfDay(hour: 9, minute: 0),
                  ),
                  child: const Text('Time'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final label in ['Date', 'Time']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      final surface = find.byWidgetPredicate(
        (widget) =>
            widget is Material && widget.shape == theme.bottomSheetTheme.shape,
      );
      final bounds = tester.getRect(surface);
      expect(bounds.left, 0);
      expect(bounds.right, 720);
      expect(bounds.bottom, 900);
      Navigator.of(tester.element(surface)).pop();
      await tester.pumpAndSettle();
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  test('Android sheet corners meet the bottom edge', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final shape = ridgeTheme(Brightness.light).bottomSheetTheme.shape!;
    final outline = shape.getOuterPath(const Rect.fromLTWH(0, 0, 320, 240));
    expect(outline.contains(const Offset(1, 239)), isTrue);
    expect(outline.contains(const Offset(319, 239)), isTrue);
    expect(outline.contains(const Offset(1, 1)), isFalse);
    expect(outline.contains(const Offset(319, 1)), isFalse);
  });

  testWidgets(
    'keyboard opens the picker and only selection changes its value',
    (tester) async {
      String? value = 'south';
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => RidgeSelect<String>(
                label: 'Boarding at',
                sheetTitle: 'Boarding stop',
                value: value,
                options: const [
                  RidgeOption('south', 'Upper Campus South'),
                  RidgeOption('north', 'Upper Campus North'),
                ],
                onChanged: (next) => setState(() => value = next),
              ),
            ),
          ),
        ),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Boarding stop'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(find.byTooltip('Close picker'));
      await tester.pumpAndSettle();
      expect(value, 'south');

      await tester.tap(find.text('Upper Campus South'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upper Campus North'));
      await tester.pumpAndSettle();
      expect(value, 'north');
      expect(find.text('Upper Campus North'), findsOneWidget);
    },
  );

  testWidgets('compact fields can search full option labels on small screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(1.5),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Wrap(
            children: [
              const Chip(label: Text('Pinned')),
              RidgeSelect<int>(
                label: 'Course',
                compact: true,
                value: 0,
                options: [
                  const RidgeOption(0, 'All courses'),
                  for (var i = 1; i < 15; i++)
                    RidgeOption(i, 'Course $i · Introduction to art history'),
                ],
                onChanged: (value) => selected = value,
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('All courses'));
    await tester.pumpAndSettle();
    final search = find.byType(TextField);
    await tester.enterText(search, 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No options match'), findsOneWidget);
    await tester.enterText(search, 'COURSE 14');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Course 14 · Introduction to art history'));
    await tester.pumpAndSettle();
    expect(selected, 14);
    expect(tester.takeException(), isNull);
  });
}
