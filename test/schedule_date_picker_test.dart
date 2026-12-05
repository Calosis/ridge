import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/features/schedule/schedule_date_picker.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_time_picker.dart';

void main() {
  final today = DateTime.utc(2026, 11, 16);
  DateTime? result;
  final boundary = GlobalKey();

  setUpAll(() async {
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;
    for (final font in ['Geist', 'Fraunces']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  Future<void> open(
    WidgetTester tester, {
    DateTime? initial,
    Size size = const Size(390, 844),
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool reduceMotion = false,
  }) async {
    result = null;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduceMotion,
          ),
          child: RepaintBoundary(key: boundary, child: child!),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () async {
                  result = await showScheduleDatePicker(
                    context: context,
                    initialDate: initial ?? today,
                    today: today,
                  );
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'selection stays in picker until confirmed, returning a calendar date',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('18'));
      await tester.pumpAndSettle();
      expect(find.text('Wednesday, 18 November 2026'), findsOneWidget);
      expect(result, isNull);
      await tester.tap(find.text('Show day'));
      await tester.pumpAndSettle();
      expect(result, DateTime.utc(2026, 11, 18));
    },
  );

  testWidgets('close discards changes', (tester) async {
    await open(tester);
    await tester.tap(find.text('18'));
    await tester.tap(find.byTooltip('Close date picker'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('Choose a date'), findsNothing);
  });

  testWidgets(
    'swipe crosses year boundary; Today returns to the current month',
    (tester) async {
      await open(tester, initial: DateTime.utc(2026, 12, 31));
      await tester.drag(find.byType(PageView), const Offset(-350, 0));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Monday, 16 November 2026'), findsOneWidget);
      await tester.tap(find.text('Show day'));
      await tester.pumpAndSettle();
      expect(result, today);
    },
  );

  testWidgets(
    'year shortcut supports leap days without changing selection on browse',
    (tester) async {
      await open(tester, initial: DateTime.utc(2026, 2, 16));
      await tester.tap(find.text('February 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2028'));
      await tester.pumpAndSettle();
      expect(find.text('February 2028'), findsOneWidget);
      expect(find.text('Monday, 16 February 2026'), findsOneWidget);
      await tester.tap(find.text('29'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show day'));
      await tester.pumpAndSettle();
      expect(result, DateTime.utc(2028, 2, 29));
    },
  );

  testWidgets('month navigation stops at both bounds', (tester) async {
    await open(tester, initial: DateTime.utc(2000, 1, 1));
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Previous month',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Close date picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('January 2000'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('2031'),
      200,
      scrollable: find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('2031'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 11; i++) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    expect(find.text('December 2031'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Next month',
            ),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'restricted shuttle dates cannot browse outside the allowed months',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: ScheduleDatePicker(
              initialDate: today,
              today: today,
              firstDate: today,
              lastDate: today.add(const Duration(days: 60)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Previous month',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('15'));
      await tester.pumpAndSettle();
      expect(find.text('Monday, 16 November 2026'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(700, 0));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
    },
  );

  testWidgets('time picker returns the chosen hour and minute', (tester) async {
    TimeOfDay? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showRidgeTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 13, minute: 45),
                );
              },
              child: const Text('Time'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();
    expect(find.text('24-hour time · SAST'), findsOneWidget);
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(picked, const TimeOfDay(hour: 13, minute: 45));
    expect(tester.takeException(), isNull);
  });

  for (final variant in [
    ('light', const Size(390, 844), 1.0, Brightness.light),
    ('dark', const Size(390, 844), 1.0, Brightness.dark),
    ('large-text', const Size(320, 740), 1.5, Brightness.light),
    ('landscape', const Size(740, 390), 1.0, Brightness.light),
  ]) {
    testWidgets('picker layout ${variant.$1}', (tester) async {
      await open(
        tester,
        size: variant.$2,
        scale: variant.$3,
        brightness: variant.$4,
        reduceMotion: true,
      );
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('RIDGE_SCREENSHOTS')) {
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('/tmp/date-picker-${variant.$1}.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.ensureVisible(find.text('Show day'));
      await tester.tap(find.text('Show day'));
      await tester.pumpAndSettle();
      expect(result, today);
      expect(tester.takeException(), isNull);
    });
  }
}
