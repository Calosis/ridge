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
    bool settles = true,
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
    settles
        ? await tester.pumpAndSettle()
        : await tester.pump(const Duration(seconds: 1));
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

  testWidgets('while the answer takes long, nobody hears that nothing is due', (
    tester,
  ) async {
    LearningSnapshot waiting(
      List<AmathubaActivity>? work, {
      DateTime? readAt,
      bool remembered = false,
      bool loading = true,
    }) => LearningSnapshot(
      work: work,
      now: _now,
      onOpen: (_) {},
      onWork: (_) {},
      loading: loading,
      checking: loading,
      remembered: remembered,
      oldSince: readAt,
    );
    final nothing = find.text('Nothing due in the next 7 days');
    final looking = find.text('Still looking for your deadlines');
    final yesterday = _now.subtract(const Duration(days: 1));

    await show(tester, waiting(null), settles: false);
    expect(looking, findsOneWidget);
    expect(nothing, findsNothing);

    // From the last time Ridge ran: what is past its time may be handed in, and
    // what is not in it may be new.
    await show(
      tester,
      waiting(remembered: true, readAt: yesterday, [
        _activity('Handed in?', _now.subtract(const Duration(hours: 1))),
        _activity('Essay', _now.add(const Duration(days: 9))),
      ]),
    );
    expect(
      find.text('Updated yesterday. Still checking for changes.'),
      findsOneWidget,
    );
    expect(find.text('Essay'), findsOneWidget);
    expect(find.text('Handed in?'), findsNothing);
    expect(nothing, findsNothing);

    await show(
      tester,
      waiting(remembered: true, readAt: yesterday, [
        _activity('Handed in?', _now.subtract(const Duration(hours: 1))),
      ]),
      settles: false,
    );
    expect(looking, findsOneWidget);
    expect(nothing, findsNothing);

    // Without an answer the list stays, with its age and no promise.
    await show(
      tester,
      waiting(loading: false, remembered: true, readAt: DateTime.now(), [
        _activity('Essay', _now.add(const Duration(days: 9))),
      ]),
    );
    expect(find.textContaining('Updated '), findsOneWidget);
    expect(find.textContaining('checking'), findsNothing);
    expect(find.text('Essay'), findsOneWidget);
    expect(nothing, findsNothing);

    // Amathuba said so, but days ago.
    await show(
      tester,
      waiting(const [], readAt: _now.subtract(const Duration(days: 3))),
    );
    expect(nothing, findsNothing);
    await show(
      tester,
      waiting(const [], readAt: _now.subtract(const Duration(minutes: 9))),
    );
    expect(nothing, findsOneWidget);
    expect(tester.takeException(), isNull);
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
    // What can still be handed in leads, then what is overdue, then the rest.
    expect(top('Practical report'), lessThan(top('Late tutorial')));
    expect(top('Late tutorial'), lessThan(top('Essay')));
    expect(find.text('After the holidays'), findsNothing);
    // Lateness is said, not only coloured.
    expect(find.bySemanticsLabel(RegExp('3 days overdue')), findsOneWidget);
    expect(find.text('3\u2009d'), findsOneWidget);
    expect(find.text('overdue'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('5 hours left'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('5 hours left')), findsOneWidget);
    expect(find.text('Due today, 15:00'), findsOneWidget);
    // The time goes under the course where the two don't fit on one line.
    expect(
      find.textContaining(RegExp(r'^CSC2002S( · |\n)Thursday, 10:00$')),
      findsOneWidget,
    );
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
