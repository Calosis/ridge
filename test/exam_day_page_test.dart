import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/exams/exam_changes.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/exams/day/exam_day_card.dart';
import 'package:ridge/features/exams/day/exam_day_page.dart';
import 'package:ridge/ui/landscape/exam/exam_desk_painter.dart';
import 'package:ridge/ui/landscape/exam/exam_sky_painter.dart';

import 'gallery/gallery.dart';
import 'support/exam_day_fixtures.dart';
import 'support/exam_day_pages.dart';

final _eve = DateTime.utc(2026, 10, 19, 19, 5);
final _morning = DateTime.utc(2026, 10, 20, 6, 50);
final _day = DateTime.utc(2026, 10, 20);

/// High enough to build every part of the page.
const _whole = Size(412, 3600);

void main() {
  setUpAll(loadGalleryFonts);

  Future<CampusStore> home(
    WidgetTester tester,
    DateTime now, {
    List<StudentEvent>? exams,
    List<StudentEvent> events = const [],
    List<PersonalEntry> own = const [],
    StudentSession session = StudentSession.active,
    String? stop = 'CLAREMONT',
    String? rules = examRulesText,
  }) async {
    final store = await examDayStore(
      tester,
      now: now,
      exams: exams ?? [examOn('2026-10-20')],
      own: own,
      session: session,
      stop: stop,
      rules: rules,
    );
    await pumpGallery(
      tester,
      examDayHome(store, now, events: events),
      size: _whole,
    );
    return store;
  }

  Future<CampusStore> page(
    WidgetTester tester,
    DateTime now, {
    List<StudentEvent>? exams,
    List<PersonalEntry> own = const [],
    StudentSession session = StudentSession.active,
    String? stop = 'CLAREMONT',
    String? rules = examRulesText,
    void Function(CampusStore store)? prepare,
    bool metered = false,
    Future<http.Response> Function(http.Request request)? answer,
  }) async {
    final store = await examDayStore(
      tester,
      now: now,
      exams: exams ?? [examOn('2026-10-20')],
      own: own,
      session: session,
      stop: stop,
      rules: rules,
      metered: metered,
      answer: answer,
    );
    prepare?.call(store);
    await pumpGallery(tester, examDayPage(store, now, day: _day), size: _whole);
    return store;
  }

  Finder said(String text) => find.textContaining(text, findRichText: true);

  group('Home', () {
    testWidgets('holds the exam from the evening before', (tester) async {
      await home(tester, DateTime.utc(2026, 10, 19, 16, 59));
      expect(find.byType(ExamDayCard), findsNothing);
      await tester.pumpWidget(const SizedBox());

      await home(tester, _eve);
      expect(find.text('Exam tomorrow'), findsOneWidget);
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('Sports Centre'), findsOneWidget);
      expect(find.text('114'), findsOneWidget);
      expect(find.text('Be at Claremont by 07:45'), findsOneWidget);
      expect(
        find.text('for Jammie 1 at 07:50, to be there by 08:30'),
        findsOneWidget,
      );
      await tester.tap(find.byType(ExamDayCard));
      await tester.pumpAndSettle();
      expect(find.byType(ExamDayPage), findsOneWidget);
    });

    testWidgets('keeps what is left of the evening right below it', (
      tester,
    ) async {
      await home(
        tester,
        DateTime.utc(2026, 10, 19, 17, 10),
        events: [
          StudentEvent.fromJson({
            'desc1': 'INF2011S/WKS',
            'courseCode': 'INF2011S',
            'start': '2026-10-19T18:00:00+02:00',
            'end': '2026-10-19T19:30:00+02:00',
            'locationDescription': 'Kramer',
          }, calendar: 'Class timetable'),
        ],
      );
      final exam = tester.getRect(find.byType(ExamDayCard));
      final workshop = tester.getRect(find.text('Kramer').first);
      expect(workshop.top, greaterThan(exam.bottom));
      expect(workshop.top - exam.bottom, lessThan(300));
    });

    testWidgets('lets go of it when it is over, and asks nothing', (
      tester,
    ) async {
      await home(tester, DateTime.utc(2026, 10, 20, 11, 14));
      expect(find.text('Exam now'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await home(tester, DateTime.utc(2026, 10, 20, 11, 15));
      expect(find.byType(ExamDayCard), findsNothing);
      expect(said('How did'), findsNothing);
    });

    testWidgets('goes on to the second exam of the day', (tester) async {
      final exams = [
        examOn('2026-10-20'),
        examOn(
          '2026-10-20',
          code: 'STA2004F',
          subject: 'Statistical theory',
          from: '14:00',
          to: '16:15',
          seat: '88',
        ),
      ];
      await home(tester, _morning, exams: exams);
      expect(
        find.text('After that Statistical theory at 14:00'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());

      await home(tester, DateTime.utc(2026, 10, 20, 11, 20), exams: exams);
      expect(find.text('14:00'), findsOneWidget);
      expect(find.text('88'), findsOneWidget);
      expect(said('After that'), findsNothing);
    });

    testWidgets('says that there is no seat yet, and what to do', (
      tester,
    ) async {
      await home(tester, _eve, exams: [examOn('2026-10-20', seat: 'N/A')]);
      expect(find.text('Not listed yet'), findsOneWidget);
      expect(
        find.text('No seat from UCT yet. Pull down to look again.'),
        findsOneWidget,
      );
    });

    testWidgets('has the seat without a connection', (tester) async {
      await home(tester, _morning, session: StudentSession.unconfirmed);
      expect(find.text('114'), findsOneWidget);
      expect(find.text('Be at Claremont by 07:45'), findsOneWidget);
    });

    testWidgets('loses it when the student signs out', (tester) async {
      final store = await home(tester, _eve);
      await tester.runAsync(store.studentPortal.signOut);
      await tester.pumpAndSettle();
      expect(find.byType(ExamDayCard), findsNothing);
    });

    testWidgets('marks an exam that was typed in', (tester) async {
      await home(tester, _eve, exams: const [], own: [_typed]);
      expect(find.byType(ExamDayCard), findsOneWidget);
      expect(find.text('STA2020S · Added by you'), findsOneWidget);
      expect(find.text('Your seat'), findsNothing);
      // Once, and not again as an event of tomorrow.
      expect(find.text('Statistics exam'), findsNothing);
    });

    testWidgets('can be used without seeing it', (tester) async {
      final handle = tester.ensureSemantics();
      await home(tester, _eve);
      final card = find.semantics.byLabel(RegExp('Exam tomorrow'));
      expect(card, findsAtLeast(1));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
    });
  });

  group('The page', () {
    testWidgets('has the way, the hours and UCT’s rules', (tester) async {
      await page(tester, _eve);
      expect(find.text('Be at the Claremont stop by'), findsOneWidget);
      expect(find.text('to be at the venue by 08:30'), findsOneWidget);
      expect(find.text('Get off at Upper Campus South'), findsOneWidget);
      // Ridge's own margin and guess never pass for UCT's.
      expect(
        said('Ridge estimates the walk, and adds half an hour of its own'),
        findsOneWidget,
      );
      expect(said('Last updated'), findsNothing);

      expect(find.text('Doors open'), findsOneWidget);
      expect(find.text('08:45'), findsOneWidget);
      expect(find.text('You may leave from now'), findsOneWidget);
      expect(find.text('Nobody leaves any more'), findsOneWidget);

      expect(find.text('Your student card'), findsOneWidget);
      expect(
        said('required to present their student registration cards'),
        findsOneWidget,
      );
      expect(said('No student in this venue shall have'), findsOneWidget);
      expect(find.text('You can go in until 10:00'), findsOneWidget);
    });

    testWidgets('makes no list without the rules', (tester) async {
      await page(tester, _eve, rules: null);
      expect(find.text('Your student card'), findsNothing);
      expect(find.text('Doors open'), findsNothing);
      expect(find.text('Load the rules'), findsOneWidget);
      expect(find.text('Read them at UCT'), findsOneWidget);
      // The timetable itself says this much.
      expect(find.text('The exam starts'), findsOneWidget);
    });

    testWidgets('asks before it takes half a megabyte that costs money', (
      tester,
    ) async {
      var asked = 0;
      await page(
        tester,
        _eve,
        rules: null,
        metered: true,
        answer: (_) async {
          asked++;
          return http.Response('', 503);
        },
      );
      expect(asked, 0);
      await tester.tap(find.text('Load the rules'));
      await tester.pumpAndSettle();
      expect(asked, greaterThan(0));
      expect(find.text('Load the rules'), findsOneWidget);
    });

    testWidgets('says what UCT changed', (tester) async {
      await page(
        tester,
        _eve,
        prepare: (store) => store.studentPortal.examChanges = [
          ExamChange(
            exam: ExamChange.keyOf(examOn('2026-10-20')),
            part: ExamPart.venue,
            before: 'Kramer',
            noticed: DateTime.utc(2026, 10, 18, 9),
          ).toJson(),
        ],
      );
      expect(said('Kramer'), findsWidgets);
    });

    testWidgets('doesn’t ask where somebody is', (tester) async {
      final store = await page(tester, _eve, stop: null);
      expect(find.text('Where do you leave from?'), findsOneWidget);
      expect(find.text('Be at the Claremont stop by'), findsNothing);
      await tester.tap(find.text('Choose a place'));
      await tester.pumpAndSettle();
      expect(find.text('Use my location'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Claremont');
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await tester.tap(find.text('Claremont').last);
      await tester.pumpAndSettle();
      expect(store.examWatch.start.place?.name, 'Claremont');
      expect(find.text('Be at the Claremont stop by'), findsOneWidget);
    });

    testWidgets('stays honest when the good bus has gone', (tester) async {
      await page(tester, DateTime.utc(2026, 10, 20, 8, 5));
      expect(find.text('The next Jammie is there at about'), findsOneWidget);
      expect(find.text('08:49'), findsWidgets);
      expect(said('half an hour'), findsNothing);
    });

    testWidgets('says how old the bus times are', (tester) async {
      final store = await examDayStore(
        tester,
        now: _eve,
        exams: [examOn('2026-10-20')],
        busAge: const Duration(days: 3),
      );
      await pumpGallery(
        tester,
        examDayPage(store, _eve, day: _day),
        size: _whole,
      );
      expect(said('Last updated 3 days ago'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(tester, examDayHome(store, _eve), size: _whole);
      expect(said('Last updated 3 days ago'), findsWidgets);
    });

    testWidgets('has no way to an exam that is online', (tester) async {
      await page(
        tester,
        _eve,
        exams: [examOn('2026-10-20', venue: 'Online', seat: 'N/A')],
      );
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('The way there'), findsNothing);
      expect(find.text('Find the venue'), findsNothing);
      expect(find.text('Your seat'), findsNothing);
      expect(find.text('Your student card'), findsNothing);
    });

    testWidgets('gives no way to a venue that isn’t on the map', (
      tester,
    ) async {
      await page(
        tester,
        _eve,
        exams: [examOn('2026-10-20', venue: 'Example Hall 9')],
      );
      expect(find.text('Example Hall 9'), findsOneWidget);
      expect(find.text('The way there'), findsNothing);
    });

    testWidgets('knows the building of a hall that has a number', (
      tester,
    ) async {
      for (final (venue, known) in [
        ('Sports Centre Hall 2', true),
        ('Kramer LT 3', true),
        ('Hall 2', false),
        ('Sports Centre Annexe', false),
      ]) {
        await page(tester, _eve, exams: [examOn('2026-10-20', venue: venue)]);
        expect(
          find.text('The way there'),
          known ? findsOneWidget : findsNothing,
          reason: venue,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('waits for a venue', (tester) async {
      await page(tester, _eve, exams: [examOn('2026-10-20', venue: '')]);
      expect(find.text('Not listed yet'), findsOneWidget);
      expect(find.text('Find the venue'), findsNothing);
    });

    testWidgets('has everything about the second one too', (tester) async {
      await page(tester, _morning, own: [_typed.copyWith(from: 840, to: 960)]);
      expect(find.text('Later today'), findsOneWidget);
      expect(find.text('14:00 to 16:00'), findsOneWidget);
      expect(find.text('STA2020S · Added by you'), findsOneWidget);
      expect(find.text('Example Hall'), findsOneWidget);
    });

    testWidgets('is quiet when it is over', (tester) async {
      await page(tester, DateTime.utc(2026, 10, 20, 11, 30));
      expect(find.text('This exam is over.'), findsOneWidget);
      expect(find.text('The way there'), findsNothing);
      expect(find.text('Your student card'), findsNothing);
    });

    testWidgets('says so when the exam has moved away', (tester) async {
      await page(tester, _eve, exams: [examOn('2026-10-22')]);
      expect(find.text('No exam on this day'), findsOneWidget);
    });

    testWidgets('paints a hall only for a hall', (tester) async {
      bool paints<T>() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .any((paint) => paint.painter is T);
      for (final (venue, hall) in [
        ('Sports Centre', true),
        ('Example Hall 2', true),
        ('New Lecture Theatre', false),
        ('Computer Lab 2', false),
        ('Online', false),
        ('', false),
      ]) {
        await page(tester, _eve, exams: [examOn('2026-10-20', venue: venue)]);
        expect(paints<ExamDeskPainter>(), hall, reason: venue);
        expect(paints<ExamSkyPainter>(), !hall, reason: venue);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('can be used without seeing it', (tester) async {
      final handle = tester.ensureSemantics();
      await page(tester, _eve);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  });
}

final _typed = PersonalEntry(
  id: 'typed',
  title: 'Statistics exam',
  day: _day,
  from: 540,
  to: 660,
  courseCode: 'STA2020S',
  place: 'Example Hall',
);
