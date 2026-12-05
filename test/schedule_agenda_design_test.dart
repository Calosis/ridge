import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;
    for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  final events = [
    for (final row in [
      ('CSC2002S/LEC', 9, 10, ''),
      ('CSC2042S/LEC', 10, 11, ''),
      ('INF2011S/WKS', 14, 16, 'Leslie Social Sciences, room 2A'),
    ])
      StudentEvent.fromJson({
        'desc1': row.$1,
        'start': '2026-10-23T${row.$2.toString().padLeft(2, '0')}:00:00+02:00',
        'end': '2026-10-23T${row.$3.toString().padLeft(2, '0')}:00:00+02:00',
        'locCode': row.$4,
      }, calendar: 'Timetable PI'),
  ];
  for (final variant in [
    ('day', const Size(390, 540), 1.0, Brightness.light),
    ('night', const Size(390, 540), 1.0, Brightness.dark),
    ('large-text', const Size(320, 740), 1.5, Brightness.light),
  ]) {
    testWidgets(
      'compact agenda ${variant.$1} keeps times, duration and details readable',
      (tester) async {
        tester.view.physicalSize = variant.$2;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: ridgeTheme(variant.$4),
            home: MediaQuery(
              data: MediaQueryData(
                size: variant.$2,
                textScaler: TextScaler.linear(variant.$3),
              ),
              child: Scaffold(
                body: RepaintBoundary(
                  key: boundaryKey,
                  child: ColoredBox(
                    color: variant.$4 == Brightness.light
                        ? RidgeColors.day.canvas
                        : RidgeColors.night.canvas,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: ScheduleTimeline(
                        events: events,
                        date: DateTime.utc(2026, 10, 23),
                        now: DateTime.utc(2026, 11, 15),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('CSC2002S'), findsOneWidget);
        expect(find.text('Workshop · 2 hr'), findsOneWidget);
        expect(find.textContaining('2 hr'), findsOneWidget);
        expect(find.text('09:00'), findsOneWidget);
        expect(find.textContaining('09:00 ·'), findsNothing);
        final agenda = find.byType(ScheduleTimeline);
        if (variant.$3 == 1) {
          expect(tester.getSize(agenda).height, lessThan(280));
        }
        final row = find.byKey(
          ValueKey('schedule-row-${events.first.title}-${events.first.start}'),
        );
        expect(tester.widget<Material>(row).type, MaterialType.transparency);
        expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
        if (const bool.fromEnvironment('RIDGE_SCREENSHOTS')) {
          await tester.runAsync(() async {
            final image =
                await (boundaryKey.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('/tmp/schedule-agenda-${variant.$1}.png')
                .writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.tap(find.text('CSC2002S'));
        await tester.pumpAndSettle();
        expect(find.text('CSC2002S/LEC'), findsOneWidget);
        expect(find.text('09:00 – 10:00'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
