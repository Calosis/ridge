import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/learning_api.dart';
import 'package:ridge/data/amathuba/amathuba_overview.dart';
import 'package:ridge/data/personal/personal_models.dart' show campusInstant;
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/features/amathuba/amathuba_marks_page.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/courses/course_marks.dart';
import 'package:ridge/features/amathuba/marks/course_standing.dart';
import 'package:ridge/features/amathuba/marks/mark_book.dart';
import 'package:ridge/features/amathuba/marks/mark_names.dart';
import 'package:ridge/features/amathuba/marks/mark_page.dart';
import 'package:ridge/features/amathuba/marks/mark_row.dart';
import 'package:ridge/features/amathuba/marks/marks_climb.dart';
import 'package:ridge/features/amathuba/marks/marks_none.dart';
import 'package:ridge/features/amathuba/marks/marks_range.dart';
import 'package:ridge/features/study/marks/need_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/climb/climb_art.dart';
import 'package:ridge/ui/landscape/range/range_painters.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/amathuba_fixtures.dart';
import 'support/course_marks_fixture.dart';

List<AmathubaGrade> _grades(List<MadeUpMark> marks) => [
  for (final mark in marks) madeUpGrade(mark),
];

final _yesterday = (
  date: marksNow.subtract(const Duration(days: 1)),
  fresh: true,
);

Finder _painted(bool range) => find.byWidgetPredicate(
  (w) =>
      w is CustomPaint &&
      (range ? w.painter is RangePainter : w.painter is ClimbPainter),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('the book of a course', () {
    test('says nothing about the course without weights', () {
      final book = MarkBook(_grades(plainMarks), news: {'m5': _yesterday});
      expect(book.outlook, isNull);
      expect(book.marks.map((mark) => mark.weight), everyElement(isNull));
      expect(book.numbers.map((mark) => mark.id), ['m1', 'm2', 'm3', 'm5']);
      expect(book.average!.value, closeTo(78.5, .001));
      expect(book.average!.included, 4);
      expect(book.fresh!.id, 'm5');
    });

    test('knows what each mark counts once the student has typed that in', () {
      final book = MarkBook(_grades(plainMarks), plan: weighed);
      expect(book.outlook!.marked, 40);
      expect(book.marks.last.weight, 15);
      // Three assignments share 20, and nobody said how.
      expect(book.marks.first.part!.part.name, 'Assignments');
      expect(book.marks.first.weight, isNull);
      expect(book.fresh, isNull);
    });

    test('holds nothing new when the newest mark was seen', () {
      final book = MarkBook(
        _grades(plainMarks),
        news: {
          'm5': (date: marksNow, fresh: false),
          'm3': (date: marksNow.subtract(const Duration(days: 9)), fresh: true),
        },
      );
      expect(book.newest!.id, 'm5');
      expect(book.fresh, isNull);
    });
  });

  group('a short name', () {
    test('leaves out what the page of the course says already', () {
      for (final (name, short) in [
        (
          'Lab 2 Closed Practical: Thursday 3rd September',
          'Lab 2 Closed Practical',
        ),
        (
          'Operating Systems Closed Practical C: Tuesday 15th September',
          'Operating Systems Closed Practical C',
        ),
        (
          'CSC2002S 2026 Kernel Assignment submission',
          'Kernel Assignment submission',
        ),
        ('2nd test 2026 - Requires LockDown Browser', '2nd test'),
        (' LAB 2026 class quiz #9', 'LAB class quiz #9'),
        (
          'LAB1 Assignment: Threads [due 24 August 23:55 SAST]',
          'LAB1 Assignment',
        ),
        ('csc2002s_2026_Test_1 (rewrite)', 'Test 1'),
      ]) {
        expect(shortMarkName(name, course: 'CSC2002S'), short, reason: name);
      }
    });

    test('keeps whatever means something', () {
      for (final name in [
        'Q1: Threads', // "Q1" alone says too little.
        'Quiz due 23:55',
        'Pre-class test',
        'Essay 2026-08-24',
        'STA2005S Test',
        'CSC2002S',
        '(Bonus)',
        '2026',
        '',
      ]) {
        expect(shortMarkName(name, course: 'CSC2002S'), name);
      }
    });

    test('says what differs when several are called the same', () {
      expect(
        shortMarkNames([
          'Closed Practical: Thursday 3rd September',
          'Closed Practical: Tuesday 15th September',
          'Class test (Threads)',
          'Class test (Memory)',
          'Quiz',
          'Essay',
          'Essay',
        ]),
        [
          'Closed Practical Thursday 3rd',
          'Closed Practical Tuesday 15th',
          'Class test Threads',
          'Class test Memory',
          'Quiz',
          'Essay',
          'Essay',
        ],
      );
    });
  });

  group('the marks beside each other', () {
    MarkNews ago(int days, {bool fresh = false}) =>
        (date: marksNow.subtract(Duration(days: days)), fresh: fresh);
    MarkBook book(Map<String, MarkNews> news) =>
        MarkBook(_grades(longMarks), news: news);

    test('are called the latest only when all have a date', () {
      final some = book({'l9': ago(1), 'l2': ago(4)});
      expect(some.pick(2).title, 'Your latest two');
      expect(some.pick(2).marks.map((mark) => mark.id), ['l2', 'l9']);
      expect(some.pick(1).title, 'Your latest');
      expect(some.pick(3).title, 'The last three on the list');
      expect(some.pick(3).marks.map((mark) => mark.id), ['l7', 'l8', 'l9']);
    });

    test('always hold the new one', () {
      final news = book({'l1': ago(1, fresh: true)}).pick(3);
      expect(news.title, 'Your new mark and the last two on the list');
      expect(news.marks.map((mark) => mark.id), ['l1', 'l8', 'l9']);
    });

    test('say so when they are all there are', () {
      final all = MarkBook(_grades(plainMarks.take(3).toList())).pick(3);
      expect(all.title, 'Your three marks');
      // One of the five is a word.
      expect(
        MarkBook(_grades(plainMarks)).pick(4).title,
        'The four with a number',
      );
    });
  });

  group('a course next to others', () {
    AmathubaCourse course({bool marks = true}) => AmathubaCourse.fromJson({
      'organization': {
        'id': graphId(1),
        'name': 'CSC2002S 2026 | Computer Science 2002',
        'code': 'CSC2002S_2026',
        'homeUrl': courseHome(1),
        'hasGradesEnabled': marks,
        'isActive': true,
      },
    });
    CourseStanding of(List<MadeUpMark> marks, {MarkPlan? plan}) =>
        CourseStanding.of(course(), grades: _grades(marks), plan: plan);

    test('has its average, and says to a screen reader what that is', () {
      final standing = of(plainMarks);
      expect(standing.figure, '78.5%');
      expect(standing.plain, isTrue);
      expect(
        standing.heard,
        'Computer Science 2002, 78.5%, average of 4 of your 5 marks',
      );
      expect(of(oneMark).heard, 'Computer Science 2002, 77.5%, one mark');
    });

    test('goes by the weights once there are some', () {
      final standing = of(plainMarks, plan: weighed);
      expect(standing.figure, '72%');
      expect(standing.plain, isFalse);
      expect(standing.note, 'By your weights, goal\u00A070%');
    });

    test('never shows a number that isn’t there', () {
      for (final (standing, word) in [
        (of(const []), 'No marks yet'),
        (of(wordMarks), '4 marks, no numbers'),
        (CourseStanding.of(course(marks: false)), 'Not on Amathuba'),
        (CourseStanding.of(course(), failed: true), 'Didn’t load'),
      ]) {
        expect(standing.word, word);
        expect(standing.figure, isNull);
        expect(standing.height, isNull);
      }
      final loading = CourseStanding.of(course());
      expect(loading.loading, isTrue);
      expect(loading.word ?? loading.figure, isNull);
    });
  });

  group('the page of all courses', () {
    testWidgets('has those with a mark first, and moves nothing meanwhile', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final first = Completer<void>(), rest = Completer<void>();
      final (overview, fixture) = (await tester.runAsync(() async {
        final overview = AmathubaOverviewController(
          await allMarksClient(
            courses: eightCourses,
            newest: false,
            waiting: {
              for (final (id, _, _, _) in eightCourses)
                id: id == 1 ? first.future : rest.future,
            },
          ),
          now: () => campusInstant(marksNow),
        );
        await overview.refresh();
        return (overview, await marksFixture());
      }))!;
      addTearDown(overview.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          builder: fixture.builder,
          home: AmathubaMarksPage(overview: overview, store: fixture.store),
        ),
      );
      Future<void> wait() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 4)),
          );
        }
      }

      Map<String, Rect> places() => {
        for (final (_, _, name, _) in eightCourses)
          name: tester.getRect(find.text(name)),
      };

      await wait();
      final before = places();
      expect(find.bySemanticsLabel(RegExp('Loading')), findsNWidgets(7));
      first.complete();
      await wait();
      expect(find.text('82.3%'), findsOneWidget);
      expect(places(), before);

      rest.complete();
      await wait();
      await tester.pumpAndSettle();
      final after = places();
      (double, double) at(String name) => (after[name]!.top, after[name]!.left);
      bool ahead(String a, String b) =>
          at(a).$1 < at(b).$1 || at(a).$1 == at(b).$1 && at(a).$2 < at(b).$2;
      for (final word in ['Macroeconomics II', 'Business Ethics']) {
        expect(ahead('Linear Models', word), isTrue, reason: word);
      }
      expect(ahead('Computer Science 2002', 'Linear Models'), isTrue);
      expect(find.text('4 marks, no numbers'), findsOneWidget);
      expect(find.textContaining('not weighted'), findsNothing);
      await tester.tap(find.text('Linear Models'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AmathubaCoursePage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  });

  group('the climb', () {
    const climb = Climb(
      stretches: [
        ClimbStretch(share: 20, mark: .6),
        ClimbStretch(share: 30, mark: 0),
        ClimbStretch(share: 50),
      ],
      summit: 70,
      goal: true,
    );

    test('is as long as the weights and as high as the points', () {
      expect(climb.walked, 50);
      expect(climb.earned, closeTo(12, .001));
      expect(climb.behind, 2);
      expect(climb.highest, 70);
    });

    test('makes room for points over 100', () {
      const bonus = Climb(
        stretches: [ClimbStretch(share: 100, mark: 1.1)],
        summit: 110,
      );
      final layout = ClimbLayout(width: 360, high: 150, top: bonus.highest);
      expect(layout.y(110), closeTo(-ClimbLayout.valley - 150, .001));
    });
  });

  test('a mark reads as Amathuba gives it', () {
    String? points(String value) =>
        pointsOf(madeUpGrade(('x', 'Test', value, '')));
    expect(points('27 / 45'), '27 / 45');
    expect(points('27/45'), '27 / 45');
    expect(points('78 %'), isNull);
    expect(points('Complete'), isNull);
  });

  test('a day is named from the campus clock', () {
    DateTime ago(int days) => announced('x', 'x', days).date!;
    expect(releasedOn(ago(0), marksNow), 'Today');
    expect(releasedOn(ago(1), marksNow), 'Yesterday');
    expect(releasedOn(ago(6), marksNow), 'Wed 14 Oct');
    expect(releasedOn(ago(400), marksNow), endsWith('2025'));
  });

  group('the marks tab', () {
    Future<void> show(
      WidgetTester tester,
      List<MadeUpMark> marks, {
      MarkPlan? plan,
      Set<String> fresh = const {},
      bool still = false,
      bool enabled = true,
      double text = 1,
      Size size = const Size(412, 2400),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Without the weights of the course before.
      FlutterSecureStorage.setMockInitialValues({});
      final fixture = (await tester.runAsync(
        () => marksFixture(
          plan: plan,
          updates: [
            announced('m5', 'Class test 1', 1),
            announced('m3', 'Assignment 3', 6),
          ],
          fresh: fresh,
        ),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: still,
              textScaler: TextScaler.linear(text),
            ),
            child: fixture.builder(context, child),
          ),
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                CourseMarks(
                  grades: _grades(marks),
                  enabled: enabled,
                  course: marksCourse,
                  store: fixture.store,
                ),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('leads with where the course stands once weights are known', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await show(tester, plainMarks, plan: weighed);
      await tester.pumpAndSettle();
      expect(find.byType(MarksClimb), findsOneWidget);
      expect(find.bySemanticsLabel('72%, so far'), findsOneWidget);
      expect(find.text('40% of the course is marked'), findsOneWidget);
      expect(find.textContaining('60% is still open'), findsOneWidget);
      expect(find.textContaining('estimate'), findsOneWidget);
      // The plain average would be another answer to the same question.
      expect(find.text('78.5%'), findsNothing);
      expect(find.textContaining('of your 5 marks'), findsNothing);
      expect(
        find.bySemanticsLabel('You want to finish on 70%'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Exam, Counts 60% of the course, Still to come'),
        findsOneWidget,
      );

      // A stretch says what it is, and a second tap goes back to the whole.
      final work = find.bySemanticsLabel(
        'Assignments, 84.7%, Counts 20% of the course',
      );
      await tester.tapAt(tester.getCenter(work));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Assignments, 84.7%'), findsOneWidget);
      expect(
        find.text('Gives 16.9 of 20 points, average of 3'),
        findsOneWidget,
      );
      await tester.tapAt(tester.getCenter(work));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('72%, so far'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('lists the parts, their marks, and what has no part', (
      tester,
    ) async {
      await show(tester, plainMarks, plan: weighed);
      await tester.pumpAndSettle();
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Assignments'), lessThan(top('Assignment 1: Collections')));
      expect(top('Assignment 3: Thread pools'), lessThan(top('Design essay')));
      expect(find.text('Counts 5% · you typed this'), findsOneWidget);
      expect(find.text('Still open'), findsOneWidget);
      expect(top('Not in your weights'), lessThan(top('Practical attendance')));
      await tester.tap(find.text('Exam'));
      await tester.pumpAndSettle();
      expect(find.byType(NeedPage), findsOneWidget);
    });

    testWidgets('a new mark leads, and is new until it was opened here', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await show(tester, plainMarks, fresh: {'m5'});
      await tester.pumpAndSettle();
      expect(find.byType(MarksRange), findsOneWidget);
      expect(
        find.bySemanticsLabel('New mark, Class test 1, 60%, 27 / 45'),
        findsOneWidget,
      );
      expect(find.text('New'), findsOneWidget);
      expect(find.text('Average of 4 of your 5 marks'), findsOneWidget);
      expect(
        find.text('They count equally here, so it isn’t your course mark.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('m5')));
      await tester.pumpAndSettle();
      expect(find.byType(MarkPage), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('New'), findsNothing);
      // Once it was seen, the average leads.
      expect(
        find.bySemanticsLabel('average of 4 of your 5 marks, 78.5%'),
        findsOneWidget,
      );
      expect(find.text('Average of 4 of your 5 marks'), findsNothing);
      semantics.dispose();
    });

    testWidgets('marks in words have a list and no picture', (tester) async {
      await show(tester, wordMarks);
      await tester.pumpAndSettle();
      expect(find.byType(MarksRange), findsNothing);
      expect(find.byType(MarksClimb), findsNothing);
      expect(find.text('4 marks released'), findsOneWidget);
      expect(find.text('B+'), findsOneWidget);
      expect(find.textContaining('verage'), findsNothing);
    });

    testWidgets('before the first mark there is a place and the planner', (
      tester,
    ) async {
      await show(tester, const []);
      await tester.pumpAndSettle();
      expect(find.byType(MarksNone), findsOneWidget);
      expect(find.text('No marks yet'), findsOneWidget);
      expect(find.text('What do I need?'), findsOneWidget);

      await show(tester, const [], enabled: false);
      await tester.pumpAndSettle();
      expect(find.text('No marks on Amathuba'), findsOneWidget);
    });

    testWidgets('with reduced motion everything stands at once', (
      tester,
    ) async {
      for (final plan in [weighed, null]) {
        await show(tester, plainMarks, plan: plan, still: true);
        await tester.pump();
        final before = tester
            .widget<CustomPaint>(_painted(plan == null))
            .painter;
        await tester.pump(const Duration(seconds: 2));
        final after = tester
            .widget<CustomPaint>(_painted(plan == null))
            .painter;
        for (final painter in [before, after]) {
          expect(switch (painter) {
            final ClimbPainter climb => climb.walk.value,
            final RangePainter range => range.rise.value,
            _ => null,
          }, 1);
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('fits the smallest phone at every text size', (tester) async {
      for (final plan in [weighed, finished, steep, fine, null]) {
        for (final marks in [plainMarks, oddMarks, manyMarks]) {
          for (final text in [1.0, 1.5, 2.0, 3.0]) {
            await show(
              tester,
              marks,
              plan: plan,
              fresh: {'m5'},
              text: text,
              size: const Size(320, 568),
              still: true,
            );
            await tester.pump();
            final trouble = tester.takeException();
            expect(
              trouble is FlutterError ? trouble.toStringDeep() : trouble,
              isNull,
              reason: '${plan?.parts.length} parts, ${marks.length} at $text',
            );
            await tester.pumpWidget(const SizedBox());
          }
        }
      }
    });

    // The real fonts stay for whatever runs after these, so they are last.
    testWidgets('draws three mountains on a phone, with whole names', (
      tester,
    ) async {
      // How much room a name takes is the question here.
      await tester.runAsync(loadGalleryFonts);
      await show(tester, manyMarks);
      await tester.pumpAndSettle();
      final range = find.byType(MarksRange);
      final names = shortMarkNames([for (final mark in manyMarks) mark.$2]);
      final shown = [
        for (final text in tester.widgetList<Text>(
          find.descendant(of: range, matching: find.byType(Text)),
        ))
          if (names.contains(text.data)) text.data,
      ];
      expect(shown, hasLength(3));
      expect(shown, names.skip(names.length - 3));
      // The bell doesn't know the date of all three.
      expect(find.text('The last three on the list'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a long name stays whole, under a mountain and in the list', (
      tester,
    ) async {
      await tester.runAsync(loadGalleryFonts);
      await show(tester, longMarks, size: const Size(360, 2400));
      await tester.pumpAndSettle();
      for (final (_, name, _, _) in longMarks) {
        expect(
          find.widgetWithText(MarkRow, name.trim()),
          findsOneWidget,
          reason: name,
        );
      }
      expect(find.textContaining('…'), findsNothing);
      expect(find.text('Operating Systems Closed Practical C'), findsOneWidget);
      expect(find.text('2nd test'), findsOneWidget);
    });
  });

  testWidgets('one mark shows its value, its place and the letter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final book = MarkBook(_grades(plainMarks), plan: weighed);
    Future<void> show(BookMark mark) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: MarkPage(
            key: ValueKey(mark.id),
            mark: mark,
            course: marksCourse,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(book.marks[2]);
    expect(find.text('Lecturer feedback'), findsOneWidget);
    expect(find.byType(FeedbackLetter), findsOneWidget);
    expect(find.text('Assignments'), findsOneWidget);
    expect(find.text('Not an official result'), findsOneWidget);

    await show(book.marks[4]);
    expect(find.text('15% of the course'), findsOneWidget);
    expect(find.textContaining('No feedback yet'), findsOneWidget);
    expect(find.byType(FeedbackLetter), findsNothing);

    await show(book.marks[3]);
    expect(find.text('Complete'), findsOneWidget);
    expect(find.byType(MarksRange), findsNothing);
  });
}
