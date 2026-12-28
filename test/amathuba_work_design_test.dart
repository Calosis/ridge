import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/course_tools_api.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/amathuba/assignment_deadline.dart';
import 'package:ridge/features/amathuba/amathuba_work_page.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignment_page.dart';
import 'package:ridge/features/amathuba/assignments/amathuba_assignments_pane.dart';
import 'package:ridge/features/amathuba/assignments/work_header.dart';
import 'package:ridge/features/amathuba/assignments/work_lead.dart';
import 'package:ridge/features/amathuba/work_row.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/work/work_desk.dart';

import 'support/amathuba_fixtures.dart';

/// Tuesday 20 October 2026, 18:40 in Cape Town.
final _now = DateTime.utc(2026, 10, 20, 18, 40);

/// [hour] is campus time.
String _at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 10, day, hour - 2, minute).toIso8601String();

AmathubaAssignment _assignment({String? due, String? start, String? close}) =>
    AmathubaAssignment.fromJson({
      'Id': 1,
      'Name': 'Essay plan',
      'DueDate': due,
      'DropboxType': 2,
      'Availability': {'StartDate': start, 'EndDate': close},
      'CustomInstructions': {'Html': ''},
      'Assessment': {'ScoreDenominator': 40},
      'Attachments': const <Object>[],
    });

Map<String, dynamic> _handedIn(String date) => {
  'Entity': {'EntityId': 42, 'EntityType': 'User'},
  'Status': 1,
  'Feedback': null,
  'Submissions': [
    {
      'Id': 9,
      'SubmissionDate': date,
      'SubmittedBy': {'DisplayName': 'Thandi Example'},
      'Files': [
        {'FileId': 1, 'FileName': 'plan.pdf', 'Size': 1200},
      ],
    },
  ],
};

AmathubaActivity _activity(String id, String? due, {String course = 'CSC'}) =>
    AmathubaActivity.fromJson({
      'id': id,
      'dueDate': due,
      'completed': false,
      'source': {
        'name': 'Work $id',
        'url': 'https://amathuba.uct.ac.za/d2l/le/activities/$id',
        'organization': {
          'id': graphId(1),
          'name': '${course}2002S 2026 | A course',
        },
      },
    });

Future<void> _pump(WidgetTester tester, Widget page, {bool still = false}) {
  tester.view.physicalSize = const Size(412, 892);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: still);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  // Paused, so that it stays at the time the test is about.
  final clock = CampusClock()
    ..didChangeAppLifecycleState(AppLifecycleState.paused)
    ..value = _now;
  addTearDown(clock.dispose);
  return tester.pumpWidget(
    ClockScope(
      clock: clock,
      child: MaterialApp(theme: ridgeTheme(Brightness.light), home: page),
    ),
  );
}

/// Lets [api] answer, whose requests take real time.
Future<void> _answers(WidgetTester tester, bool Function() arrived) async {
  for (var i = 0; i < 80 && !arrived(); i++) {
    await tester.pump(const Duration(milliseconds: 5));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
}

WorkDeskPainter _desk(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<WorkDeskPainter>()
    .single;

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('the answer of an assignment', () {
    (String, String?, String?, String?) said(
      AmathubaAssignment assignment, {
      AssignmentReceipt? receipt,
      bool marked = false,
    }) {
      final answer = WorkAnswer.of(assignment, receipt, _now, marked: marked);
      return (answer.line, answer.time, answer.left, answer.note);
    }

    test('is the deadline, to the minute, while it can be handed in', () {
      expect(said(_assignment(due: _at(21, 23, 59))), (
        'Due tomorrow,',
        '23:59',
        '29 hours left',
        null,
      ));
      expect(said(_assignment(due: _at(20, 19, 10))), (
        'Due today,',
        '19:10',
        '30 min left',
        null,
      ));
      // The weekday helps where the date alone stands.
      expect(said(_assignment(due: _at(31, 17))), (
        'Due 31 Oct,',
        '17:00',
        '10 days left',
        'Saturday',
      ));
      expect(said(_assignment()), ('No due date', null, null, null));
      expect(
        said(
          _assignment(due: _at(19, 12)),
          receipt: const AssignmentReceipt(ReceiptState.none),
        ),
        ('Was due yesterday,', '12:00', null, null),
      );
    });

    test('is what became of it afterwards', () {
      final due = _assignment(due: _at(11, 17));
      final date = DateTime.parse(_at(10, 21, 14));
      expect(
        said(
          due,
          receipt: AssignmentReceipt(ReceiptState.submitted, date: date),
        ),
        ('Handed in', null, null, 'Saturday 10 October, 21:14'),
      );
      expect(
        said(
          due,
          receipt: AssignmentReceipt(
            ReceiptState.submitted,
            date: date,
            score: 0,
          ),
          marked: true,
        ),
        ('Marked', null, null, 'Handed in 10 Oct, 21:14'),
      );
      // Amathuba can call something completed that nobody handed in.
      expect(
        said(due, receipt: const AssignmentReceipt(ReceiptState.completed)).$1,
        'Completed',
      );
    });

    test('never says handed in while nobody knows', () {
      for (final state in ReceiptState.values) {
        final answer = said(
          _assignment(due: _at(11, 17)),
          receipt: AssignmentReceipt(state),
        );
        expect(
          answer.$1 == 'Handed in',
          state == ReceiptState.submitted,
          reason: state.name,
        );
      }
    });
  });

  test('the desk shows no more than what Amathuba said', () {
    final open = _assignment(due: _at(21, 23, 59));
    WorkSheet sheet(ReceiptState state, {AmathubaAssignment? of, num? score}) =>
        workSheetOf(of ?? open, AssignmentReceipt(state, score: score), _now);
    expect(workSheetOf(open, null, _now), WorkSheet.still);
    expect(sheet(ReceiptState.checking), WorkSheet.still);
    expect(sheet(ReceiptState.unavailable), WorkSheet.still);
    expect(sheet(ReceiptState.refused), WorkSheet.still);
    expect(sheet(ReceiptState.completed), WorkSheet.still);
    expect(sheet(ReceiptState.none), WorkSheet.open);
    expect(sheet(ReceiptState.submitted), WorkSheet.given);
    expect(sheet(ReceiptState.submitted, score: 0), WorkSheet.marked);
    expect(
      sheet(ReceiptState.none, of: _assignment(due: _at(11, 17))),
      WorkSheet.still,
    );
    expect(
      sheet(
        ReceiptState.none,
        of: _assignment(due: _at(30, 17), start: _at(25, 8)),
      ),
      WorkSheet.shut,
    );
  });

  for (final still in const [false, true]) {
    testWidgets('the sheet goes into the tray once Amathuba has it'
        '${still ? ', without motion' : ''}', (tester) async {
      var records = <Map<String, dynamic>>[];
      Completer<void>? hold;
      final api = (await tester.runAsync(
        () => learningClient((request) async {
          await hold?.future;
          return learningResponse(
            request.url.path.endsWith('whoami')
                ? {'Identifier': 42}
                : request.url.path.contains('/submissions')
                ? records
                : const <Object>[],
          );
        }),
      ))!;
      await _pump(
        tester,
        still: still,
        AmathubaAssignmentPage(
          orgUnitId: orgUnit(1),
          assignment: _assignment(due: _at(21, 23, 59)),
          client: api,
          courseSeed: 'CSC2002S',
        ),
      );
      await _answers(tester, () => _desk(tester).sheet == WorkSheet.open);
      await tester.pumpAndSettle();
      expect(_desk(tester).sheet, WorkSheet.open);
      expect(find.text('Open Amathuba to hand in'), findsOneWidget);

      // The student goes to Amathuba's page, hands in and comes back.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const Scaffold(),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          ),
        ),
      );
      await tester.pumpAndSettle();
      records = [_handedIn(_at(20, 18, 39))];
      hold = Completer<void>();
      navigator.pop();
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(seconds: 3));
      // Until Amathuba has answered, nothing looks handed in.
      expect(_desk(tester).sheet, WorkSheet.open);
      expect(find.text('Handed in'), findsNothing);
      expect(find.text('Amathuba has 1 file'), findsNothing);

      hold.complete();
      await _answers(tester, () => _desk(tester).sheet == WorkSheet.given);
      expect(_desk(tester).sheet, WorkSheet.given);
      expect(_desk(tester).given, still ? 1 : lessThan(.2));
      await tester.pumpAndSettle();
      expect(_desk(tester).given, 1);
      expect(find.text('Handed in'), findsOneWidget);
      expect(find.text('Today, 18:39'), findsOneWidget);
      expect(find.text('Amathuba has 1 file'), findsOneWidget);
      expect(find.text('Open Amathuba to hand in'), findsNothing);
    });
  }

  testWidgets('words on the wall over the desk can be read', (tester) async {
    for (final brightness in Brightness.values) {
      late BuildContext context;
      await tester.pumpWidget(
        Theme(
          data: ridgeTheme(brightness),
          child: Builder(
            builder: (at) {
              context = at;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final hue in RidgeHue.values) {
        final paint = context.rc.paint(hue);
        // The painter only makes the pigment darker.
        final (a, b) = (
          paint.solid.computeLuminance(),
          paint.onSolid.computeLuminance(),
        );
        expect(
          (b + .05) / (a + .05),
          greaterThanOrEqualTo(4.5),
          reason: '$hue, ${brightness.name}',
        );
      }
    }
  });

  testWidgets('all work leads with the next deadline and then goes by day', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = (await tester.runAsync(
      () => learningClient((_) async => learningResponse([])),
    ))!;
    await _pump(
      tester,
      AmathubaWorkPage(
        client: api,
        initialItems: [
          _activity('later', _at(30, 9)),
          _activity('second', _at(22, 10)),
          _activity('third', _at(22, 17)),
          _activity('next', _at(21, 23, 59)),
          for (var i = 1; i < 7; i++) _activity('late $i', _at(20 - i, 12)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<WorkLead>(find.byType(WorkLead)).title, 'Work next');
    expect(
      find.bySemanticsLabel(
        RegExp(r'Work next\. Due tomorrow, 23:59\. 29 hours left\. CSC2002S'),
      ),
      findsOneWidget,
    );
    // What leads doesn't stand in the list once more.
    expect(find.text('Work next'), findsOneWidget);

    // A long list of overdue work leaves room for what is to come.
    expect(find.textContaining('Work late'), findsNWidgets(3));
    await tester.ensureVisible(find.text('Show all 6'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show all 6'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Work late'), findsNWidgets(6));

    await tester.scrollUntilVisible(
      find.text('Work later'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Two on one day share a leaf, and each still says its day aloud.
    final rows = tester.widgetList<WorkRow>(find.byType(WorkRow)).toList();
    expect(
      [
        for (final row in rows)
          if (!row.item.title.contains('late')) (row.item.title, row.dated),
      ],
      containsAllInOrder(const [('Work second', true), ('Work third', false)]),
    );
    expect(
      find.bySemanticsLabel(RegExp('Thursday 22 October')),
      findsNWidgets(2),
    );
    semantics.dispose();
  });
}
