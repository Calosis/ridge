import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/study/focus_timer.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/study/study_planner.dart';
import 'package:ridge/features/study/focus/focus_page.dart';
import 'package:ridge/features/study/marks/need_page.dart';
import 'package:ridge/features/study/marks/part_bar.dart';
import 'package:ridge/features/study/plan/study_plan_page.dart';
import 'package:ridge/features/study/study_planner_page.dart';

import 'gallery.dart';
import 'study_fixture.dart';

void main() {
  setUpAll(loadGalleryFonts);

  /// The page on one phone, or on one of the [galleryDevices].
  Future<void> show(
    WidgetTester tester,
    Brightness brightness,
    Widget Function(StudyFixture fixture) page, {
    StudyFixture? fixture,
    List<MarkPlan> plans = const [],
    String device = 'phone',
    bool settle = true,
  }) async {
    final spec = galleryDevices[device]!;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final use = fixture ?? await studyFixture(plans: plans);
    await pumpGallery(
      tester,
      page(use),
      brightness: brightness,
      size: spec.size,
      insets: spec.insets,
      textScale: spec.text,
      settle: settle,
      builder: use.builder,
    );
  }

  Future<void> scroll(WidgetTester tester, double by) async {
    await tester.drag(
      find.byType(CustomScrollView).first,
      Offset(0, -by),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
  }

  Widget need(StudyFixture fixture) =>
      NeedPage.course(studyCourse, store: fixture.store, grades: studyGrades);

  for (final device in galleryDevices.keys) {
    galleryTest('what do I need on $device', (tester, brightness, look) async {
      await show(tester, brightness, need, plans: [studyPlan], device: device);
      await shoot(tester, 'study-need-$device-$look');
      await scroll(tester, 420);
      await shoot(tester, 'study-need-scrolled-$device-$look');
      await scroll(tester, 2000);
      await shoot(tester, 'study-need-end-$device-$look');
    });
  }

  galleryTest('playing with a mark', (tester, brightness, look) async {
    await show(tester, brightness, need, plans: [studyPlan]);
    await tester.ensureVisible(find.byType(PartBar).last);
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byType(PartBar).last);
    await tester.dragFrom(
      Offset(bar.left + bar.width * .5, bar.center.dy),
      Offset(bar.width * .32, 0),
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'study-need-played-$look');
  });

  galleryTest('before the weights', (tester, brightness, look) async {
    await show(tester, brightness, need);
    await shoot(tester, 'study-need-start-$look');
    await tester.tap(find.text('Enter the weights'));
    await tester.pumpAndSettle();
    await shoot(tester, 'study-need-weights-$look');
    await tester.enterText(find.byType(TextField).at(0), '20');
    await tester.enterText(find.byType(TextField).at(1), '15');
    await tester.tap(find.text('Exam'));
    await tester.pumpAndSettle();
    await shoot(tester, 'study-need-weights-more-$look');
  });

  galleryTest('one part', (tester, brightness, look) async {
    await show(tester, brightness, need, plans: [studyPlan]);
    await scroll(tester, 300);
    await tester.tap(find.text('Assignments'));
    await tester.pumpAndSettle();
    await shoot(tester, 'study-need-part-$look');
  });

  galleryTest('out of reach', (tester, brightness, look) async {
    await show(
      tester,
      brightness,
      (fixture) => NeedPage.plan('plan-sta', store: fixture.store),
      plans: [statsPlan.copyWith(target: 75)],
    );
    await shoot(tester, 'study-need-reach-$look');
  });

  final exam = StudyExam.of(studyExams.first);

  Future<StudyFixture> planning({int planned = 0}) async {
    final fixture = await studyFixture();
    fixture.portal.classes = studyClasses;
    await fixture.store.personal.saveEntries([
      for (var i = 0; i < planned; i++)
        PersonalEntry.between(
          id: 'session-$i',
          title: 'Study CSC2002S',
          start: DateTime.utc(2026, 11, 3 + 2 * i, 8),
          end: DateTime.utc(2026, 11, 3 + 2 * i, 9),
          kind: PersonalKind.study,
          courseCode: 'CSC2002S',
          link: exam.link,
        ),
    ]);
    return fixture;
  }

  Widget plan(StudyFixture fixture) =>
      StudyPlanPage(store: fixture.store, exam: exam);

  for (final device in galleryDevices.keys) {
    galleryTest('study plan on $device', (tester, brightness, look) async {
      await show(
        tester,
        brightness,
        plan,
        fixture: await planning(),
        device: device,
      );
      await shoot(tester, 'study-plan-$device-$look');
      await scroll(tester, 480);
      await shoot(tester, 'study-plan-scrolled-$device-$look');
    });
  }

  galleryTest('a plan in the calendar', (tester, brightness, look) async {
    await show(tester, brightness, plan, fixture: await planning(planned: 4));
    await shoot(tester, 'study-plan-kept-$look');
    await scroll(tester, 500);
    await shoot(tester, 'study-plan-kept-scrolled-$look');
  });

  galleryTest('moving a session', (tester, brightness, look) async {
    await show(tester, brightness, plan, fixture: await planning());
    await scroll(tester, 560);
    await tester.tap(find.text('Friday 6 November'));
    await tester.pumpAndSettle();
    await shoot(tester, 'study-plan-move-$look');
  });

  galleryTest('classes unknown', (tester, brightness, look) async {
    final fixture = await planning();
    fixture.portal.failure = const PortalException('offline');
    await show(tester, brightness, plan, fixture: fixture);
    await scroll(tester, 300);
    await shoot(tester, 'study-plan-unknown-$look');
  });

  Future<StudyFixture> focusing({
    int minutesIn = 0,
    int rounds = 1,
    bool paused = false,
    bool history = true,
  }) async {
    final fixture = await studyFixture(plans: [studyPlan, statsPlan]);
    final focus = fixture.store.study.focus, now = focus.now;
    if (history) {
      for (final (course, minutes, weeks) in [
        ('CSC2002S', 110, 0),
        ('STA2020S', 45, 0),
        ('CSC2002S', 75, 1),
      ]) {
        await focus.start(
          FocusSession(
            course: course,
            focus: Duration(minutes: minutes),
            startedAt: now.subtract(Duration(days: 1 + 7 * weeks)),
          ),
        );
        focus.refresh();
      }
      focus.acknowledge();
    }
    if (minutesIn > 0) {
      await focus.start(
        FocusSession(
          course: 'CSC2002S',
          focus: const Duration(minutes: 50),
          rest: Duration(minutes: rounds > 1 ? 10 : 0),
          rounds: rounds,
          startedAt: now.subtract(Duration(minutes: minutesIn, seconds: 24)),
        ),
      );
      if (paused) await focus.pause();
      focus.refresh();
    }
    return fixture;
  }

  Widget focus(StudyFixture fixture) => FocusPage(store: fixture.store);

  for (final device in galleryDevices.keys) {
    galleryTest('focus timer on $device', (tester, brightness, look) async {
      final running = await focusing(minutesIn: 31, rounds: 2);
      await show(
        tester,
        brightness,
        focus,
        fixture: running,
        device: device,
        settle: false,
      );
      await shoot(tester, 'study-focus-$device-$look');
      running.store.study.focus.stop();
    });

    galleryTest('focus set-up on $device', (tester, brightness, look) async {
      await show(
        tester,
        brightness,
        focus,
        fixture: await focusing(),
        device: device,
      );
      await shoot(tester, 'study-focus-setup-$device-$look');
      await scroll(tester, 900);
      await shoot(tester, 'study-focus-setup-end-$device-$look');
    });
  }

  galleryTest('focus states', (tester, brightness, look) async {
    for (final (name, minutes, rounds, paused) in [
      ('break', 54, 2, false),
      ('paused', 20, 1, true),
      ('done', 50, 1, false),
    ]) {
      final fixture = await focusing(
        minutesIn: minutes,
        rounds: rounds,
        paused: paused,
      );
      await show(tester, brightness, focus, fixture: fixture, settle: false);
      await shoot(tester, 'study-focus-$name-$look');
      fixture.store.study.focus.stop();
      await tester.pumpWidget(const SizedBox());
    }
  });

  Widget planner(StudyFixture fixture) =>
      StudyPlannerPage(store: fixture.store);

  for (final device in galleryDevices.keys) {
    galleryTest('study planner on $device', (tester, brightness, look) async {
      await show(
        tester,
        brightness,
        planner,
        fixture: await focusing(),
        device: device,
      );
      await shoot(tester, 'study-planner-$device-$look');
      await scroll(tester, 700);
      await shoot(tester, 'study-planner-end-$device-$look');
    });
  }

  galleryTest('study planner for a visitor', (tester, brightness, look) async {
    await show(
      tester,
      brightness,
      planner,
      fixture: await studyFixture(signedIn: false),
    );
    await shoot(tester, 'study-planner-visitor-$look');
    await tester.tap(find.text('Add an exam or test'));
    await tester.pumpAndSettle();
    await shoot(tester, 'study-planner-exam-$look');
  });

  galleryTest('a study plan with UCT’s own dates', (
    tester,
    brightness,
    look,
  ) async {
    final fixture = await studyFixture(
      now: DateTime.utc(2026, 10, 20, 8),
      dates: true,
    );
    fixture.portal
      ..authenticated = false
      ..state = StudentSession.unconfirmed;
    await show(
      tester,
      brightness,
      (fixture) => StudyPlanPage(
        store: fixture.store,
        exam: StudyExam.of(studyExams.first),
      ),
      fixture: fixture,
    );
    await shoot(tester, 'study-plan-dates-$look');
  });
}
