import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/schedule/student_timetable.dart';
import 'package:ridge/data/study/focus_timer.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/study/study_planner.dart';
import 'package:ridge/features/study/focus/focus_page.dart';
import 'package:ridge/features/study/marks/need_page.dart';
import 'package:ridge/features/study/marks/part_bar.dart';
import 'package:ridge/features/study/plan/study_plan_page.dart';
import 'package:ridge/features/study/study_entries.dart';
import 'package:ridge/features/study/study_planner_page.dart';
import 'package:ridge/ui/ridge_live.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart';
import 'gallery/study_fixture.dart';
import 'support/spoken.dart';

void main() {
  setUpAll(loadGalleryFonts);

  Future<void> show(WidgetTester tester, StudyFixture fixture, Widget page) =>
      pumpGallery(tester, page, builder: fixture.builder);

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == label,
    ),
    matching: find.byType(EditableText),
  );

  group('What do I need?', () {
    Widget page(StudyFixture fixture) =>
        NeedPage.course(studyCourse, store: fixture.store, grades: studyGrades);

    testWidgets('from no weights to an answer', (tester) async {
      final fixture = await studyFixture();
      await show(tester, fixture, page(fixture));
      expect(find.text('What counts, and how much'), findsOneWidget);
      // Opening the page saves nothing.
      expect(fixture.store.study.marks.plans, isEmpty);

      await tester.tap(find.text('Enter the weights'));
      await tester.pumpAndSettle();
      // The name suggests a weight, and it is only used when asked.
      expect(find.text('0 of 100%'), findsOneWidget);
      await tester.tap(find.text('Use 20% from its name'));
      await tester.pumpAndSettle();
      expect(find.text('20 of 100%'), findsOneWidget);
      await tester.enterText(
        field('Weight of Assignment 1: Collections'),
        '20',
      );
      await tester.tap(find.text('Exam'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Weight of Exam'), '60');
      await tester.pumpAndSettle();
      expect(find.text('100 of 100%'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // 52 and 78 for 20 each are 26 points; 50 needs 24 of the last 60.
      expect(find.text('40%'), findsOneWidget);
      expect(find.text('needed in Exam to finish on 50%'), findsOneWidget);
      expect(find.text('So far'), findsOneWidget);
      expect(find.text('65%'), findsWidgets);

      await tester.tap(find.text('70%'));
      await tester.pumpAndSettle();
      expect(find.text('needed in Exam to finish on 70%'), findsOneWidget);
      expect(find.text('74%'), findsOneWidget);

      final plan = fixture.store.study.marks.plans.single;
      expect(plan.amathubaId, 'course-csc');
      expect(plan.target, 70);
      // Amathuba's marks are linked, never copied.
      final saved = await const FlutterSecureStorage().readAll();
      expect(saved.values.join(), contains('"grade":"g1"'));
      expect(saved.values.join(), isNot(contains('typed')));
    });

    testWidgets('says where every mark came from', (tester) async {
      final fixture = await studyFixture(plans: [studyPlan]);
      await show(tester, fixture, page(fixture));
      expect(find.text('20% · from Amathuba'), findsOneWidget);
      expect(find.text('5% · you typed this'), findsOneWidget);
      expect(find.text('60% · still to come · minimum 40%'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('This is an estimate.'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
    });

    testWidgets('a mark to play with moves the forecast', (tester) async {
      final handle = tester.ensureSemantics();
      final fixture = await studyFixture(plans: [studyPlan]);
      await show(tester, fixture, page(fixture));
      expect(
        find.bySemanticsLabel(RegExp('If you carry on like this.*65%')),
        findsOneWidget,
      );
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(PartBar).last);
      await tester.tapAt(Offset(bar.left + bar.width * .9, bar.center.dy));
      await tester.pumpAndSettle();
      final slider = find.semantics.byLabel('What if: Exam');
      String value() => slider.evaluate().single.value;
      expect(value(), '90%');
      // 26.05 earned and 54 more.
      expect(
        find.bySemanticsLabel(RegExp('With these marks.*80%')),
        findsOneWidget,
      );

      // It clicks into place at the needed 73.25, rounded up.
      await tester.tapAt(Offset(bar.left + bar.width * .725, bar.center.dy));
      await tester.pumpAndSettle();
      expect(value(), '74%');
      expect(
        find.bySemanticsLabel(RegExp('With these marks.*70%')),
        findsOneWidget,
      );
      tester.semantics.increase(slider);
      await tester.pumpAndSettle();
      expect(value(), '79%');

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(value(), '65%');
      // None of that was saved.
      expect(
        fixture.store.study.marks.plans.single.toJson(),
        studyPlan.toJson(),
      );
      handle.dispose();
    });

    testWidgets('a mark can be corrected, and put back', (tester) async {
      final fixture = await studyFixture(plans: [studyPlan]);
      await show(tester, fixture, page(fixture));
      Future<void> type(String mark) async {
        await tester.tap(find.text('Class test 1'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Class test 1 (20%)'), mark);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
      }

      await type('27/45');
      expect(find.text('20% · you typed this'), findsOneWidget);
      expect(
        fixture.store.study.marks.plans.single.parts.first.marks.single.typed,
        60,
      );
      await type('');
      expect(find.text('20% · from Amathuba'), findsOneWidget);
    });

    testWidgets('a failed read is never an estimate', (tester) async {
      final fixture = await studyFixture(plans: [studyPlan]);
      var tries = 0;
      await show(
        tester,
        fixture,
        NeedPage.plan(
          studyPlan.id,
          store: fixture.store,
          readGrades: (id, {required fresh}) async {
            if (tries++ == 0) throw const AmathubaException('No connection.');
            return studyGrades;
          },
        ),
      );
      expect(find.text('Your Amathuba marks haven’t loaded'), findsOneWidget);
      expect(find.textContaining('needed in'), findsNothing);
      expect(find.textContaining('If it goes on'), findsNothing);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('needed in Exam to finish on 70%'), findsOneWidget);
    });

    testWidgets('signing out empties a page that is still open', (
      tester,
    ) async {
      final fixture = await studyFixture(plans: [studyPlan]);
      await show(tester, fixture, page(fixture));
      expect(find.text('Class test 1'), findsOneWidget);
      await fixture.store.study.signedOut();
      await tester.pumpAndSettle();
      expect(find.text('This course isn’t here any more'), findsOneWidget);
      expect(find.text('Class test 1'), findsNothing);
    });

    testWidgets('an out-of-reach target offers the next one', (tester) async {
      final fixture = await studyFixture(
        plans: [
          const MarkPlan(
            id: 'low',
            code: 'MAM1000W',
            target: 75,
            parts: [
              CoursePart(
                id: 'work',
                name: 'Year mark',
                weight: 60,
                marks: [PlanMark(id: 'a', typed: 40)],
              ),
              CoursePart(id: 'exam', name: 'Exam', weight: 40),
            ],
          ),
        ],
      );
      await show(tester, fixture, NeedPage.plan('low', store: fixture.store));
      expect(find.text('64%'), findsOneWidget);
      expect(find.text('is the most you can still get'), findsOneWidget);
      await tester.tap(find.text('Aim for 60%'));
      await tester.pumpAndSettle();
      expect(find.text('needed in Exam to finish on 60%'), findsOneWidget);
      expect(find.text('90%'), findsOneWidget);
    });

    testWidgets('the card on the marks page answers by itself', (tester) async {
      final fixture = await studyFixture();
      await show(
        tester,
        fixture,
        Scaffold(
          body: WhatDoINeedCard(
            store: fixture.store,
            course: studyCourse,
            grades: studyGrades,
          ),
        ),
      );
      expect(find.textContaining('See what mark you need'), findsOneWidget);
      await fixture.store.study.marks.save(studyPlan);
      await tester.pumpAndSettle();
      expect(find.text('74% in Exam to finish on 70%'), findsOneWidget);
    });
  });

  group('A study plan', () {
    final exam = StudyExam.of(studyExams.first);

    testWidgets('is only saved when the student says so', (tester) async {
      final fixture = await studyFixture();
      fixture.portal.classes = studyClasses;
      final personal = fixture.store.personal;
      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam),
      );
      expect(personal.entries, isEmpty);
      expect(find.text('Add 8 sessions to your calendar'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -560));
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel('Leave out Tuesday 3 November, 11:00–12:00'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Left out'), findsOneWidget);
      expect(find.text('Add 7 sessions to your calendar'), findsOneWidget);
      await tester.tap(find.text('Left out'));
      await tester.pumpAndSettle();
      expect(find.text('Add 8 sessions to your calendar'), findsOneWidget);
      await tester.tap(
        find.bySemanticsLabel('Leave out Tuesday 3 November, 11:00–12:00'),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Friday 6 November'));
      await tester.pumpAndSettle();
      // Statistics is on until 16:45 that Friday.
      expect(find.text('14:00–15:00'), findsNothing);
      await tester.tap(find.text('19:00–20:00'));
      await tester.pumpAndSettle();
      expect(find.text('19:00–20:00'), findsOneWidget);

      await tester.tap(find.text('Add 7 sessions to your calendar'));
      await tester.pumpAndSettle();
      final planned = plannedFor(exam, personal.entries);
      expect(planned, hasLength(7));
      expect(planned.map((session) => hhmm(session.start)).toSet(), {
        '11:00',
        '19:00',
      });
      expect(find.text('In your calendar'), findsOneWidget);
      expect(find.text('Suggested'), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(personal.entries, isEmpty);
    });

    testWidgets('fewer free times than wanted is said', (tester) async {
      final fixture = await studyFixture(now: DateTime.utc(2026, 11, 11, 17));
      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam),
      );
      expect(find.text('Add 2 sessions to your calendar'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.bySemanticsLabel('More'));
        await tester.pumpAndSettle();
      }
      expect(find.text('6 sessions'), findsOneWidget);
      expect(find.textContaining('fit before the exam'), findsOneWidget);
    });

    testWidgets('UCT’s own dates are shown with their source, once known', (
      tester,
    ) async {
      final early = DateTime.utc(2026, 10, 20, 8);
      final without = await studyFixture(now: early);
      await show(
        tester,
        without,
        StudyPlanPage(store: without.store, exam: exam),
      );
      expect(find.textContaining('consolidation'), findsNothing);
      expect(find.text('Add 8 sessions to your calendar'), findsOneWidget);

      final fixture = await studyFixture(now: early, dates: true);
      await tester.pumpWidget(const SizedBox());
      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam),
      );
      expect(
        find.textContaining('28 October: consolidation begins'),
        findsOneWidget,
      );
      expect(find.text('Add 8 sessions to your calendar'), findsOneWidget);
      await tester.scrollUntilVisible(find.byType(LiveSourceLine), 300);
      expect(find.byType(LiveSourceLine), findsOneWidget);
    });

    testWidgets('a public holiday is named', (tester) async {
      final fixture = await studyFixture(
        now: DateTime.utc(2026, 9, 20, 8),
        dates: true,
      );
      await show(
        tester,
        fixture,
        StudyPlanPage(
          store: fixture.store,
          exam: StudyExam.of(
            studyEvent(
              'CSC2002S',
              '2026-09-30T09:00',
              '2026-09-30T11:15',
              exam: 'Computer Science 2002',
            ),
          ),
        ),
      );
      expect(find.textContaining('24 September: Heritage Day'), findsOneWidget);
    });

    testWidgets('a day is one button, which says what it is', (tester) async {
      final semantics = tester.ensureSemantics();
      final fixture = await studyFixture(
        now: DateTime.utc(2026, 9, 20, 8),
        dates: true,
      );
      await show(
        tester,
        fixture,
        StudyPlanPage(
          store: fixture.store,
          exam: StudyExam.of(
            studyEvent(
              'CSC2002S',
              '2026-09-30T09:00',
              '2026-09-30T11:15',
              exam: 'Computer Science 2002',
            ),
          ),
        ),
      );
      expectApart(
        tester,
        buttons: [RegExp(r'Thursday 24 September,.* Heritage Day')],
      );
      expect(spoken(tester).where((stop) => stop.words.isEmpty), isEmpty);
      semantics.dispose();
    });

    testWidgets('a visitor is told what Ridge cannot know', (tester) async {
      final fixture = await studyFixture(signedIn: false);
      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam),
      );
      expect(
        find.textContaining('Sign in to fit them around your classes too.'),
        findsOneWidget,
      );
    });
  });

  group('Without a confirmed session, a study plan', () {
    final exam = StudyExam.of(studyExams.first);

    testWidgets('says that UCT cannot be reached, and reads classes later', (
      tester,
    ) async {
      final fixture = await studyFixture();
      final portal = fixture.portal
        ..authenticated = false
        ..state = StudentSession.unconfirmed;
      portal.classes = studyClasses;
      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam),
      );
      expect(find.byType(RidgeOfflineNote), findsOneWidget);
      expect(find.textContaining('sign in'), findsNothing);
      await tester.tap(find.text('Try again'));
      expect(portal.asked, 1);

      portal.confirm();
      await tester.pumpAndSettle();
      expect(find.byType(RidgeOfflineNote), findsNothing);
      expect(find.text('Suggested'), findsOneWidget);
    });

    testWidgets('keeps clear of the classes that the phone has kept', (
      tester,
    ) async {
      final fixture = await studyFixture();
      final portal = fixture.portal
        // Only the evenings are free from Monday on.
        ..classes = [
          for (var day = 2; day <= 12; day++)
            studyEvent(
              'CSC2002S',
              '2026-11-${'$day'.padLeft(2, '0')}T08:00',
              '2026-11-${'$day'.padLeft(2, '0')}T17:30',
            ),
        ];
      final classes = StudentTimetable(
        portal,
        now: () => campusInstant(studyNow),
      );
      addTearDown(classes.dispose);
      await classes.fetch(DateTime.utc(2026, 10, 26), weeks: 2);
      await classes.fetch(DateTime.utc(2026, 11, 9), weeks: 2);
      await classes.open();
      portal
        ..authenticated = false
        ..state = StudentSession.unconfirmed;

      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam, classes: classes),
      );
      await tester.scrollUntilVisible(
        find.textContaining('pdated '),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.textContaining('sessions to your calendar'));
      await tester.pumpAndSettle();
      final planned = plannedFor(exam, fixture.store.personal.entries);
      expect(planned.length, greaterThan(5));
      for (final session in planned) {
        if (session.day.day > 1) {
          expect(session.campusStart.hour, greaterThanOrEqualTo(17));
        }
      }
    });

    testWidgets('asks for a new sign-in only when UCT ended it', (
      tester,
    ) async {
      final fixture = await studyFixture();
      fixture.portal
        ..authenticated = false
        ..state = StudentSession.ended;
      await show(
        tester,
        fixture,
        StudyPlanPage(store: fixture.store, exam: exam),
      );
      expect(find.text('Your UCT sign-in ended'), findsOneWidget);
      expect(find.byType(RidgeOfflineNote), findsNothing);
    });
  });

  group('The focus timer', () {
    testWidgets('runs, pauses and ends', (tester) async {
      final fixture = await studyFixture();
      final timer = fixture.store.study.focus;
      await show(
        tester,
        fixture,
        FocusPage(store: fixture.store, courseCode: 'CSC2002S', minutes: 25),
      );
      await tester.tap(find.text('Start 25 min'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('25:00'), findsOneWidget);
      expect(timer.current!.course, 'CSC2002S');
      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.text('End'));
      await tester.pumpAndSettle();
      expect(find.text('Ended'), findsOneWidget);
      expect(timer.current, isNull);
      expect(find.text('Start 25 min'), findsOneWidget);
    });

    testWidgets('says so when notifications are not allowed', (tester) async {
      final fixture = await studyFixture();
      (fixture.store.study.focus.alerts as QuietAlerts).granted = false;
      await show(tester, fixture, FocusPage(store: fixture.store));
      await tester.tap(find.text('Notify me'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Notifications are off'), findsOneWidget);
      expect(fixture.store.study.focus.wantsAlerts, isFalse);
    });

    testWidgets('shows a session that is running, and leaves no timer', (
      tester,
    ) async {
      final fixture = await studyFixture();
      final timer = fixture.store.study.focus;
      await timer.start(
        FocusSession(
          focus: const Duration(minutes: 25),
          startedAt: timer.now.subtract(const Duration(minutes: 5)),
        ),
      );
      await timer.pause();
      await show(
        tester,
        fixture,
        FocusPage(store: fixture.store, courseCode: 'STA2020S', minutes: 50),
      );
      expect(find.text('20:00'), findsOneWidget);
      expect(timer.current!.course, isEmpty);
    });
  });

  testWidgets('a visitor can plan for an exam of their own', (tester) async {
    final fixture = await studyFixture(signedIn: false);
    await show(tester, fixture, StudyPlannerPage(store: fixture.store));
    await tester.tap(find.text('Add an exam or test'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Course code'), 'mam1000w');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose the day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add and plan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sessions to your calendar'), findsOneWidget);
    final typed = StudyExam.typedIn(fixture.store.personal).single;
    expect(typed.course, 'MAM1000W');
    expect(hhmm(typed.start), '09:00');
  });
}
