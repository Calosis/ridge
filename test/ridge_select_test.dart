import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_date_picker.dart';
import 'package:ridge/ui/ridge_select.dart';
import 'package:ridge/ui/ridge_time_picker.dart';

void main() {
  testWidgets(
    'Android date and time sheets fill a phone and float on a tablet',
    (tester) async {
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
      for (final (label, width) in const [
        ('Date', 412.0),
        ('Time', 412.0),
        ('Date', 720.0),
        ('Time', 720.0),
      ]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        final surface = find.byWidgetPredicate(
          (widget) =>
              widget is Material &&
              widget.shape == theme.bottomSheetTheme.shape,
        );
        // The route's own surface is behind the one that is seen.
        final bounds = tester.getRect(surface.last);
        if (width < 600) {
          // No gap for the page to show through on any side.
          expect(bounds.left, 0);
          expect(bounds.right, width);
          expect(bounds.bottom, 900);
        } else {
          expect(bounds.left, greaterThan(0));
          expect(bounds.right, width - bounds.left);
          expect(bounds.bottom, lessThanOrEqualTo(900));
        }
        Navigator.of(tester.element(surface.last)).pop();
        await tester.pumpAndSettle();
      }
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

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
      expect(find.byIcon(PhosphorIconsBold.check), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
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
    expect(find.text('Nothing by that name'), findsOneWidget);
    await tester.enterText(search, 'COURSE 14');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Course 14 · Introduction to art history'));
    await tester.pumpAndSettle();
    expect(selected, 14);
    expect(tester.takeException(), isNull);
  });
}
