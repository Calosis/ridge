import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/exams/exam_timetable.dart';
import 'package:ridge/features/exams/exams_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_refresh.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const _source = '''<nav>2027 exams</nav><div class="card">
<div class="card-header">Monday, 13 December <span>09:00 AM</span><br>ABC1234S Paper 1</div>
<div class="card-body">Example subject<br>Total duration: 2hrs<br>Example Hall<br>Seat#: N/A</div></div>''';

class _PendingSession implements ExamSession {
  final result = Completer<String>();

  @override
  Future<String> readTimetable() => result.future;

  @override
  void close() {}
}

void main() {
  late StudentPortal portal;
  late ExamSync sync;
  late CampusClock clock;
  late List<_PendingSession> readers;
  setUp(() {
    portal = StudentPortal()..authenticated = true;
    portal.updateExams(parseExamTimetable(_source));
    portal.examsUpdated = DateTime.utc(2027, 12, 10, 8);
    clock = CampusClock()..value = DateTime.utc(2027, 12, 10, 10);
    readers = [];
    sync = ExamSync(portal, () {
      final reader = _PendingSession();
      readers.add(reader);
      return reader;
    });
  });
  tearDown(() {
    sync.dispose();
    portal.dispose();
    clock.dispose();
  });
  Future<void> show(WidgetTester tester, {bool reduced = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: ClockScope(
          clock: clock,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: ExamsPage(sync: sync),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final reduced in [false, true]) {
    testWidgets(
      'standalone refresh uses the mountain, reducedMotion=$reduced',
      (tester) async {
        await show(tester, reduced: reduced);
        await tester.pumpAndSettle();
        expect(find.byType(RidgeRefresh), findsOneWidget);
        expect(find.byType(RefreshIndicator), findsNothing);
        final status = find.byKey(const ValueKey('exam-connection-card'));
        final refresh = find.text('Refresh timetable');
        expect(find.descendant(of: status, matching: refresh), findsNothing);
        await tester.tap(status);
        expect(readers, isEmpty);
        await tester.tap(refresh);
        await tester.pump(const Duration(milliseconds: 200));
        expect(readers, hasLength(1));
        expect(
          find.byKey(const ValueKey('ridge-refresh-indicator')),
          findsOneWidget,
        );
        expect(find.byType(RidgeLoader), findsOneWidget);
        expect(find.text('Refreshing exams'), findsOneWidget);
        readers.single.result.complete(_source);
        await tester.pumpAndSettle();
        expect(sync.loading, isFalse);
        expect(
          find.byKey(const ValueKey('ridge-refresh-indicator')),
          findsNothing,
        );
        expect(find.text('ABC1234S'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'pull to refresh uses the same mountain and completes the update',
    (tester) async {
      await show(tester);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 260));
      await tester.pump(const Duration(milliseconds: 200));
      expect(readers, hasLength(1));
      expect(find.text('Refreshing exams'), findsOneWidget);
      expect(find.byType(RidgeLoader), findsOneWidget);
      readers.single.result.complete(_source);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(sync.loading, isFalse);
      expect(
        find.byKey(const ValueKey('ridge-refresh-indicator')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('initial loading shows the mountain and releases it on failure', (
    tester,
  ) async {
    portal.examEvents = [];
    portal.examsUpdated = null;
    final pending = sync.refresh();
    await show(tester);
    expect(find.text('Loading exams'), findsOneWidget);
    expect(find.byType(RidgeLoader), findsOneWidget);
    readers.single.result.completeError(StateError('Offline'));
    await pending;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ridge-refresh-indicator')), findsNothing);
    expect(sync.error, isNotNull);
    expect(find.text(sync.error!), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
