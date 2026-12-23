import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_date_picker.dart';
import 'package:ridge/ui/ridge_time_picker.dart';

void main() {
  final today = DateTime.utc(2026, 11, 16);
  DateTime? result;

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
          child: child!,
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
    await tester.tap(find.byTooltip('Close'));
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
          .widget<RidgeRoundButton>(
            find.widgetWithIcon(
              RidgeRoundButton,
              PhosphorIconsRegular.caretLeft,
            ),
          )
          .onTap,
      isNull,
    );
    await tester.tap(find.byTooltip('Close'));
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
          .widget<RidgeRoundButton>(
            find.widgetWithIcon(
              RidgeRoundButton,
              PhosphorIconsRegular.caretRight,
            ),
          )
          .onTap,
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
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showScheduleDatePicker(
                  context: context,
                  initialDate: today,
                  today: today,
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 60)),
                ),
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open picker'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RidgeRoundButton>(
              find.widgetWithIcon(
                RidgeRoundButton,
                PhosphorIconsRegular.caretLeft,
              ),
            )
            .onTap,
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
    expect(find.text('24-hour clock'), findsOneWidget);
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(picked, const TimeOfDay(hour: 13, minute: 45));

    // Turning a wheel changes only its own half.
    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();
    final wheels = find.byType(ListWheelScrollView);
    expect(wheels, findsNWidgets(2));
    await tester.drag(wheels.first, const Offset(0, -110));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(picked!.hour, greaterThan(13));
    expect(picked!.minute, 45);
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
      await tester.ensureVisible(find.text('Show day'));
      await tester.tap(find.text('Show day'));
      await tester.pumpAndSettle();
      expect(result, today);
      expect(tester.takeException(), isNull);
    });
  }
}
