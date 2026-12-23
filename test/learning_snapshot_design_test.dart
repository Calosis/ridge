import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/features/amathuba/learning_snapshot.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 11, 15, 8);

AmathubaActivity _activity(
  String title,
  DateTime? due, {
  bool completed = false,
}) => AmathubaActivity.fromJson({
  'id': title,
  'completed': completed,
  'dueDate': due?.toIso8601String(),
  'source': {
    'name': title,
    'organization': {
      'id': 'graph-1-id',
      'name': 'CSC2002S 2026 | Computer Science 2002',
    },
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> show(
    WidgetTester tester,
    LearningSnapshot snapshot, {
    Size size = const Size(390, 700),
    double text = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(brightness),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: snapshot,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, size, text, brightness) in [
    ('day', const Size(390, 500), 1.0, Brightness.light),
    ('night', const Size(390, 500), 1.0, Brightness.dark),
    ('large text', const Size(320, 800), 1.5, Brightness.light),
  ]) {
    testWidgets('snapshot in $name leads to all work when nothing is due', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final filters = <AmathubaWorkFilter>[];
      await show(
        tester,
        LearningSnapshot(
          work: [
            _activity('Reading reflection', null),
            _activity('Finished report', _now, completed: true),
          ],
          now: _now,
          onOpen: (_) {},
          onWork: filters.add,
        ),
        size: size,
        text: text,
        brightness: brightness,
      );
      // A sentence instead of a row of zeros.
      expect(find.text('Nothing due in the next 7 days'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('Finished report'), findsNothing);
      expect(
        tester.getSemantics(find.text('1 activity without a due date')),
        isSemantics(
          label: '1 activity without a due date',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text('1 activity without a due date'));
      expect(filters.last, AmathubaWorkFilter.toDo);
      await tester.tap(find.text('All work'));
      expect(filters, hasLength(2));
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('unknown deadlines remain unknown and never read as nothing', (
    tester,
  ) async {
    var retries = 0;
    await show(
      tester,
      LearningSnapshot(
        work: null,
        now: _now,
        onOpen: (_) {},
        onWork: (_) {},
        error: 'Deadlines unavailable.',
        onRetry: () => retries++,
      ),
    );
    expect(find.textContaining('Your deadlines haven’t loaded yet'), findsOne);
    expect(find.text('Deadlines unavailable.'), findsOneWidget);
    expect(find.textContaining('Nothing due'), findsNothing);
    expect(find.text('0'), findsNothing);
    await tester.tap(find.text('Try again'));
    expect(retries, 1);
  });

  testWidgets('deadlines are listed by urgency with the time that is left', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final opened = <String>[];
    final filters = <AmathubaWorkFilter>[];
    LearningSnapshot snapshot(
      List<AmathubaActivity> work, {
      DateTime? oldSince,
    }) => LearningSnapshot(
      work: work,
      now: _now,
      onOpen: (item) => opened.add(item.title),
      onWork: filters.add,
      oldSince: oldSince,
    );
    final work = [
      _activity('Essay', _now.add(const Duration(days: 4))),
      _activity('Practical report', _now.add(const Duration(hours: 5))),
      _activity('Late tutorial', _now.subtract(const Duration(days: 3))),
      _activity('After the holidays', _now.add(const Duration(days: 20))),
    ];
    await show(tester, snapshot(work));
    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('Late tutorial'), lessThan(top('Practical report')));
    expect(top('Practical report'), lessThan(top('Essay')));
    expect(find.text('After the holidays'), findsNothing);
    // Lateness is said, not only coloured.
    expect(find.bySemanticsLabel(RegExp('3 days overdue')), findsOneWidget);
    expect(find.text('3\u2009d'), findsOneWidget);
    expect(find.text('overdue'), findsOneWidget);
    expect(find.text('hours'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('5 hours left')), findsOneWidget);
    expect(find.text('CSC2002S · Today, 15:00'), findsOneWidget);
    await tester.tap(find.text('Practical report'));
    expect(opened, ['Practical report']);

    // Several late ones take one row, and an older list says that it is older.
    await show(
      tester,
      snapshot([
        ...work,
        _activity('Late quiz', _now.subtract(const Duration(days: 1))),
      ], oldSince: DateTime.now().subtract(const Duration(days: 3))),
    );
    expect(
      find.text('Last updated 3 days ago. It may have changed since.'),
      findsOneWidget,
    );
    await tester.tap(find.text('2 overdue'));
    expect(filters, [AmathubaWorkFilter.overdue]);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
