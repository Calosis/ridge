import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/exam_celebrations.dart';
import 'package:ridge/data/exams/exam_changes.dart';
import 'package:ridge/data/exams/exam_entry.dart';
import 'package:ridge/data/exams/exam_outlook.dart';
import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/exams/exam_sync.dart';
import 'package:ridge/data/exams/exam_timetable.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/exams/exam_cards.dart';
import 'package:ridge/features/exams/exam_completion.dart';
import 'package:ridge/features/exams/exams_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../academic_year_fixture.dart';
import '../exam_site_fixture.dart' show examSentence;
import '../exam_year_fixture.dart';
import 'gallery.dart';

/// Synthetic examinations. No student's timetable is used here.
StudentEvent exam(
  String code,
  String subject,
  String date, {
  String from = '09:00',
  String to = '11:15',
  String venue = 'Sports Centre Hall 2',
  String seat = '214',
  int paper = 1,
}) => StudentEvent.fromJson({
  'description1': '$code Exam',
  'description2': '$code Paper $paper',
  'description3':
      '$subject\nReading time: 0hrs 15min\nWriting time: 2hrs\nTotal duration: 2hrs 15min\n$venue\nSeat#: $seat',
  'courseCode': code,
  'start': '${date}T$from:00+02:00',
  'end': '${date}T$to:00+02:00',
}, calendar: 'Examinations');

final _plan = [
  exam('MAM1000W', 'Mathematics 1000', '2026-10-28', seat: '88'),
  exam('CSC2002S', 'Computer Science 2002', '2026-11-13'),
  exam(
    'STA2020S',
    'Applied Statistics',
    '2026-11-17',
    from: '14:00',
    to: '16:15',
    venue: 'Jameson Hall Annexe, Upper Campus',
    seat: '1047',
  ),
  exam(
    'INF2011S',
    'Systems Analysis, Design and Development Project',
    '2026-11-18',
    seat: 'N/A',
    paper: 2,
  ),
];

class _Portal extends StudentPortal {
  /// Someone who signed in here before.
  StudentSession? state;

  @override
  StudentSession get session => state ?? super.session;
  @override
  bool get offline => state == StudentSession.unconfirmed;
}

class _WaitingSession implements ExamSession {
  @override
  Future<String> readTimetable() => Completer<String>().future;

  @override
  void close() {}
}

void main() {
  setUpAll(loadGalleryFonts);

  Future<ExamSync> show(
    WidgetTester tester,
    Brightness brightness, {
    List<StudentEvent>? exams,
    DateTime? now,
    DateTime? checked,
    bool signedIn = true,
    bool loaded = true,
    void Function(ExamSync sync)? prepare,
    Size size = phone,
    double textScale = 1,
    bool settle = true,
    StudentSession? state,
    LiveData? live,
    EdgeInsets insets = const EdgeInsets.only(top: 36, bottom: 24),
  }) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final at = now ?? DateTime.utc(2026, 11, 1, 10, 18);
    final portal = _Portal()
      ..authenticated = true
      ..personId = 'example-account';
    if (loaded) {
      portal.updateExams(exams ?? _plan);
      portal.examsUpdated =
          checked ?? at.subtract(const Duration(hours: 2, minutes: 4));
    }
    portal
      ..authenticated = signedIn && state == null
      ..state = state;
    final store = CampusStore(
      preferences,
      portal: portal,
      live: live ?? await academicYearLive(),
    );
    final sync = ExamSync(portal, _WaitingSession.new);
    prepare?.call(sync);
    final clock = CampusClock()..value = at;
    addTearDown(() {
      clock.dispose();
      sync.dispose();
      store.dispose();
    });
    await pumpGallery(
      tester,
      ExamsPage(sync: sync, store: store),
      brightness: brightness,
      size: size,
      insets: insets,
      textScale: textScale,
      settle: settle,
      builder: (context, child) => ExamCelebrationScope(
        celebrations: ExamCelebrations(preferences, portal),
        child: ClockScope(clock: clock, child: child!),
      ),
    );
    return sync;
  }

  galleryTest('the plan', (tester, brightness, look) async {
    await show(tester, brightness);
    await shoot(tester, 'exams-plan-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -460));
    await tester.pumpAndSettle();
    await shoot(tester, 'exams-plan-scrolled-$look');
    await tester.scrollUntilVisible(
      find.text('Past exams'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Past exams'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await shoot(tester, 'exams-past-$look');
  });

  galleryTest('details', (tester, brightness, look) async {
    await show(tester, brightness);
    await tester.tap(find.text('Computer Science 2002'));
    await tester.pumpAndSettle();
    await shoot(tester, 'exams-detail-$look');
  });

  galleryTest('while it is on', (tester, brightness, look) async {
    await show(tester, brightness, now: DateTime.utc(2026, 11, 13, 9, 50));
    await shoot(tester, 'exams-now-$look');
  });

  galleryTest('stale and expired', (tester, brightness, look) async {
    await show(
      tester,
      brightness,
      checked: DateTime.utc(2026, 10, 28, 8),
      prepare: (sync) => sync.needsInteraction = true,
    );
    await shoot(tester, 'exams-stale-$look');
  });

  galleryTest('nothing yet, and nothing left', (
    tester,
    brightness,
    look,
  ) async {
    await show(tester, brightness, signedIn: false, loaded: false);
    await shoot(tester, 'exams-visitor-$look');
    await tester.pumpWidget(const SizedBox());
    for (final state in [StudentSession.unconfirmed, StudentSession.ended]) {
      await show(tester, brightness, state: state);
      await shoot(tester, 'exams-${state.name}-$look');
      await tester.pumpWidget(const SizedBox());
    }
    await show(tester, brightness, now: DateTime.utc(2026, 11, 20, 10));
    await shoot(tester, 'exams-done-$look');
    await tester.pumpWidget(const SizedBox());
    await show(
      tester,
      brightness,
      loaded: false,
      prepare: (sync) => sync.needsInteraction = true,
    );
    await shoot(tester, 'exams-none-$look');
    await tester.pumpWidget(const SizedBox());
    await show(tester, brightness, exams: const []);
    await shoot(tester, 'exams-unpublished-$look');
  });

  galleryTest('the months without exams', (tester, brightness, look) async {
    void nothing(ExamSync sync) => sync
      ..none = true
      ..period = const ExamPeriod(
        name: '2027 Supplementary and Deferred exams',
        cycle: ExamCycle.supplementary,
        year: 2027,
      );
    Future<void> scene(
      String name, {
      required DateTime now,
      LiveData? live,
      List<StudentEvent> exams = const [],
      bool loaded = true,
      bool signedIn = true,
      void Function(ExamSync sync)? prepare,
    }) async {
      await show(
        tester,
        brightness,
        now: now,
        exams: exams,
        loaded: loaded,
        signedIn: signedIn,
        prepare: prepare,
        live: live ?? await examYearLive(),
      );
      // UCT's calendar is big enough to be read in another isolate.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'exams-$name-$look');
      if (name != 'december') await tester.pumpWidget(const SizedBox());
    }

    final december = DateTime.utc(2026, 12, 22, 17, 20);
    await scene('december', now: december, prepare: nothing);
    await tester.scrollUntilVisible(
      find.text('Where this comes from'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Where this comes from'));
    await tester.pumpAndSettle();
    await shoot(tester, 'exams-sources-$look');
    await tester.pumpWidget(const SizedBox());

    await scene(
      'question',
      now: december,
      loaded: false,
      prepare: (sync) => sync
        ..needsInteraction = true
        ..agreement = const ExamAgreement(examSentence),
    );
    await scene(
      'december-visitor',
      now: december,
      loaded: false,
      signedIn: false,
    );
    await scene(
      'announced',
      now: DateTime.utc(2027, 4, 12, 9),
      live: await examYearLive(
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice:
              'The 2027 mid-year examination cycle is scheduled for 19 May - '
              '7 June 2027. The second provisional timetable has now been '
              'published. Please do not make travel arrangements until the '
              'final timetable has been released on 30 April 2027.',
        ),
      ),
    );
    await scene(
      'provisional',
      now: DateTime.utc(2027, 4, 12, 9),
      exams: [
        exam('CSC2002S', 'Computer Science 2002', '2027-05-21'),
        exam('STA2020S', 'Applied Statistics', '2027-05-28', seat: '1047'),
      ],
      prepare: (sync) => sync.portal.examChanges = [
        ExamChange(
          exam: 'CSC2002S Paper 1',
          part: ExamPart.venue,
          before: 'Jameson Hall',
          noticed: DateTime.utc(2027, 4, 12),
        ).toJson(),
      ],
      live: await examYearLive(
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice:
              'The second provisional timetable has now been published. Please '
              'do not make travel arrangements until the final timetable has '
              'been released on 30 April 2027.',
        ),
      ),
    );
    await scene('between', now: DateTime.utc(2027, 5, 9, 9));
  });

  for (final (name, size, scale) in const [
    ('phone', phone, 1.0),
    ('large', Size(360, 2100), 2.0),
  ]) {
    galleryTest('the cards of other pages on $name', (
      tester,
      brightness,
      look,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final live = await examYearLive(
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice:
              'The examination cycle is scheduled for 19 May - 7 June 2027. '
              'The first provisional timetable has now been published.',
        ),
        calendar: false,
      );
      final store = CampusStore(
        await SharedPreferences.getInstance(),
        portal: _Portal()..authenticated = true,
        live: live,
      );
      final clock = CampusClock()..value = DateTime.utc(2027, 5, 21, 10);
      addTearDown(() {
        clock.dispose();
        store.dispose();
      });
      await live.examNotice.open();
      await pumpGallery(
        tester,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // On now, still to come, and over.
              for (final day in const ['21', '28', '20'])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ExamCard(
                    event: exam(
                      'CSC2002S',
                      'Computer Science 2002',
                      '2027-05-$day',
                    ),
                    store: store,
                    note: 'Venue changed. It was Jameson Hall.',
                  ),
                ),
            ],
          ),
        ),
        brightness: brightness,
        size: size,
        textScale: scale,
        builder: (context, child) => ClockScope(clock: clock, child: child!),
      );
      expect(find.text('Provisional'), findsNWidgets(2));
      await shoot(tester, 'exams-cards-$name-$look');
    });
  }

  galleryTest('completion', (tester, brightness, look) async {
    await show(tester, brightness, now: DateTime.utc(2026, 11, 13, 11, 20));
    await tester.scrollUntilVisible(
      find.text('Past exams'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past exams'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Computer Science 2002'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Computer Science 2002'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await shoot(tester, 'exams-complete-climb-$look');
    await tester.pumpAndSettle();
    await shoot(tester, 'exams-complete-$look');
  });

  for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
    galleryTest('every state on $device', (tester, brightness, look) async {
      Future<void> open({DateTime? now, bool visitor = false}) => show(
        tester,
        brightness,
        now: now,
        signedIn: !visitor,
        loaded: !visitor,
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
      );

      await open();
      await shoot(tester, 'exams-$device-$look');
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -420),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'exams-$device-scrolled-$look');
      await tester.pumpWidget(const SizedBox());

      await open(visitor: true);
      await shoot(tester, 'exams-$device-visitor-$look');
      await tester.pumpWidget(const SizedBox());

      // The months without exams, and UCT's question on top.
      await show(
        tester,
        brightness,
        now: DateTime.utc(2026, 12, 22, 17, 20),
        loaded: false,
        prepare: (sync) => sync.agreement = const ExamAgreement(examSentence),
        size: spec.size,
        insets: spec.insets,
        textScale: spec.text,
        live: await examYearLive(),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'exams-$device-question-$look');
      await tester.scrollUntilVisible(
        find.text('Remind me'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await shoot(tester, 'exams-$device-remind-$look');
    });
  }

  galleryTest('turning keeps the fold open', (tester, brightness, look) async {
    await show(tester, brightness);
    await tester.scrollUntilVisible(
      find.text('Past exams'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past exams'));
    await tester.pumpAndSettle();
    expect(find.text('Mathematics 1000'), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800) * 2;
    await tester.pumpAndSettle();
    await shoot(tester, 'exams-turned-$look');
    expect(find.text('Mathematics 1000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
