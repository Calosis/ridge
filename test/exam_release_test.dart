import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/exams/exam_outlook.dart';
import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/exams/exam_season_words.dart';

import 'exam_year_fixture.dart';

ExamNotice notice(String chosen, String text) =>
    parseExamNotice(LiveReply.text(examSitePage(chosen: chosen, notice: text)));

/// A page as Word writes it, with tags inside words and index entries in
/// comments.
String manual({String title = 'Dates by which timetable is to be published'}) {
  String line(String text) =>
      '<p class=MsoNormal><span lang=EN-GB>$text<!--[if supportFields]><span>'
      ' XE &quot;May&quot; </span><![endif]--></span></p>';
  return '<html><body><p class=MsoToc2>10.9 $title 25</p>'
      '<h2><span>10.8 Final</span> date</h2>${line('1st week in January')}'
      '<h2><span>10.9 $title</span></h2>'
      '${line('June examinations')}'
      '${line('2nd week in March</span><span>\tFirst provisional timetable published')}'
      '${line('1st week in May\tFinal timetable published')}'
      '${line('October/November examinations')}'
      '${line('2nd week in August\tFirst provisional timetable published')}'
      '${line('3rd week in September\tFinal timetable published')}'
      '${line('Supplementary/deferred examinations')}'
      '${line('Final timetable published')}'
      '<h2>10.10 Authority</h2>${line('1st week in July Final timetable')}'
      '</body></html>';
}

void main() {
  group('UCT’s notice', () {
    test('names a day for the final timetable', () {
      for (final (text, day) in [
        (
          'The mid-year examinations are scheduled for 23 May 2027 - 12 June '
              '2027. The first provisional timetable will be published by '
              '8 March 2027. The final timetable will be published by 25 April '
              '2027.',
          DateTime.utc(2027, 4, 25),
        ),
        (
          'Please do not make travel arrangements until the final timetable '
              'has been released on 30 April 2027.',
          DateTime.utc(2027, 4, 30),
        ),
        (
          'The final timetable will be available from Friday 30th of April 2027.',
          DateTime.utc(2027, 4, 30),
        ),
      ]) {
        final read = notice('2027 Mid-year exams', text);
        expect(read.finalOn, day, reason: text);
        expect(read.stage, isNull, reason: text);
        expect(read.quote, isEmpty);
      }
    });

    test('says which timetable is out', () {
      for (final (text, stage) in [
        (
          'The first provisional timetable has now been published.',
          ExamStage.provisional,
        ),
        (
          'The final provisional timetable for June 2027 is now available.',
          ExamStage.provisional,
        ),
        (
          'The final timetable for the 2027 mid-year examination has now been published.',
          ExamStage.finalVersion,
        ),
        (
          'The Examinations Office has published the final timetable.',
          ExamStage.finalVersion,
        ),
        ('The timetable has been published.', ExamStage.published),
        // Not yet, or only if.
        (
          'Once the final timetable has been published, no changes are made.',
          null,
        ),
        ('The provisional timetable has not been published.', null),
      ]) {
        expect(notice('2027 Mid-year exams', text).stage, stage, reason: text);
      }
      final both = notice(
        '2027 Mid-year exams',
        'The cycle is scheduled for 19 May - 7 June 2027. The second '
            'provisional timetable has now been published. Do not travel until '
            'the final timetable has been released on 30 April 2027.',
      );
      expect(both.stage, ExamStage.provisional);
      expect(both.finalOn, DateTime.utc(2027, 4, 30));
      expect(
        (both.first, both.last),
        (DateTime.utc(2027, 5, 19), DateTime.utc(2027, 6, 7)),
      );
    });

    test('is quoted rather than guessed at', () {
      for (final (chosen, text) in [
        // Left over from the exams before.
        (
          '2027 Year-end exams',
          'The final mid-year timetable has now been published.',
        ),
        // A day that cannot be one for a timetable.
        (
          '2027 Mid-year exams',
          'The final timetable will be published on 3 June 2028.',
        ),
        ('2027 Mid-year exams', 'The timetable moves to a new website in May.'),
        ('2027 Whole year', 'The final timetable has been published.'),
      ]) {
        final read = notice(chosen, text);
        expect((read.stage, read.finalOn), (null, null), reason: text);
        expect(read.quote, text);
      }
    });

    test('may be empty, and may not be another page', () {
      final read = notice('2027 Year-end exams', '');
      expect((read.stage, read.finalOn, read.quote), (null, null, ''));
      expect(
        () => parseExamNotice(LiveReply.text('<p>Sign in</p>')),
        throwsFormatException,
      );
    });
  });

  test('the weeks are cut out of the exam rules', () {
    final kept = keepExamManual(utf8.encode(manual()));
    final read = parseExamManual(LiveReply.text(utf8.decode(kept)));
    expect(read.rules, isNull);
    final weeks = read.weeks!;
    expect(weeks.finals, {
      ExamCycle.midYear: const MonthWeek(5, 1),
      ExamCycle.yearEnd: const MonthWeek(9, 3),
    });
    expect(weeks.provisional[ExamCycle.midYear], const MonthWeek(3, 2));
    expect(const MonthWeek(9, 3).firstIn(2027), DateTime.utc(2027, 9, 15));
    expect(const MonthWeek(8, 5).lastIn(2027), DateTime.utc(2027, 8, 31));
    expect(
      () => keepExamManual(utf8.encode(manual(title: 'Dates of meetings'))),
      throwsFormatException,
    );
  });

  group('the exam year', () {
    Future<ExamOutlook> on(
      DateTime day, {
      String? site,
      bool weeks = true,
      bool calendar = true,
    }) async {
      final live = await examYearLive(
        site: site,
        weeks: weeks,
        calendar: calendar,
      );
      addTearDown(live.dispose);
      await live.openExamSeasons(day);
      return live.examOutlook(day);
    }

    test(
      'in December shows January to a few and both semesters to all',
      () async {
        final now = DateTime.utc(2026, 12, 22, 17);
        final year = await on(now);
        expect(year.extra!.first, DateTime.utc(2027, 1, 11));
        expect(year.extra!.stage, ExamStage.published);
        expect(year.semesters.map((s) => s.key), [
          'midYear-2027',
          'yearEnd-2027',
        ]);
        expect(year.semesters.map((s) => s.first), [
          DateTime.utc(2027, 5, 19),
          DateTime.utc(2027, 10, 20),
        ]);
        // January's timetable is not the one that everybody waits for.
        expect(year.semesters.first.stage, isNull);
        expect(
          releaseState(year.semesters.first, now).title,
          'Usually the first week of May',
        );
      },
    );

    test('expects a timetable only near its time', () async {
      final empty = examSitePage(chosen: '2027 Mid-year exams');
      Future<String?> due(int month, int day) async {
        final date = DateTime.utc(2027, month, day);
        return (await on(date, site: empty)).expectedOn(date)?.key;
      }

      expect(await due(2, 10), isNull);
      expect(await due(4, 20), isNull);
      expect(await due(4, 21), 'midYear-2027');
      expect(await due(6, 7), 'midYear-2027');
      expect(await due(6, 8), isNull);
      expect(await due(8, 20), isNull);
      expect(await due(9, 5), 'yearEnd-2027');
      expect(await due(11, 9), isNull);
      // As soon as UCT says that one is out, whenever that is.
      final early = await on(
        DateTime.utc(2027, 3, 10),
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice: 'The first provisional timetable has now been published.',
        ),
      );
      expect(early.expectedOn(DateTime.utc(2027, 3, 10))?.key, 'midYear-2027');
    });

    test('goes on after the last exam UCT has published', () async {
      final day = DateTime.utc(2027, 12, 1);
      final year = await on(
        day,
        site: examSitePage(chosen: '2027 Year-end exams'),
      );
      expect(year.semesters.map((s) => (s.key, s.first)), [
        ('midYear-2028', null),
        ('yearEnd-2028', null),
      ]);
    });

    test('while exams are on speaks of the ones after', () async {
      final now = DateTime.utc(2027, 5, 25, 9);
      final year = await on(now);
      expect(year.semesters.map((s) => s.hasBegunBy(now)), [true, false]);
      expect(
        releaseState(year.semesters.first, now).title,
        'Exams until 7 June',
      );
    });

    test('knows what is out before the calendar has been read', () async {
      final live = await examYearLive(
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice: 'The final timetable has now been published.',
        ),
      );
      addTearDown(live.dispose);
      await live.examNotice.open();
      final year = live.examOutlook(DateTime.utc(2027, 5, 10));
      expect(
        year.seasonOf(DateTime.utc(2027, 5, 21))?.stage,
        ExamStage.finalVersion,
      );
      expect(year.seasonOf(DateTime.utc(2027, 10, 21)), isNull);
    });

    test('counts UCT’s own day before the usual week', () async {
      final now = DateTime.utc(2027, 4, 12);
      final year = await on(
        now,
        site: examSitePage(
          chosen: '2027 Mid-year exams',
          notice: 'The final timetable will be published by 30 April 2027.',
        ),
      );
      final next = year.semesters.first;
      expect(releaseState(next, now).title, 'Out on 30 April');
      expect(
        releaseState(next, DateTime.utc(2027, 4, 30, 9)).title,
        'Due today',
      );
      expect(
        releaseWords(year.semesters.last, now),
        'Usually the third week of September',
      );
    });

    test('invents nothing that no page says', () async {
      final day = DateTime.utc(2026, 12, 22);
      final site = examSitePage();
      final dates = await on(day, site: site, weeks: false);
      expect(dates.semesters.first.due, isNull);
      expect(
        releaseState(dates.semesters.first, day).title,
        'Not announced yet',
      );
      expect(dates.expectedOn(day), isNull);
      expect(
        (await on(day, site: site, weeks: false, calendar: false)).isEmpty,
        isTrue,
      );
    });

    test('asks for the exam rules only when they are needed', () async {
      final day = DateTime.utc(2026, 12, 22);
      final live = await examYearLive(weeks: false);
      addTearDown(live.dispose);
      await live.openExamSeasons(day, mayAsk: () async => false);
      expect(live.examManual.value, isA<LiveWaiting<ExamManual>>());
      await live.openExamSeasons(day);
      expect(live.examManual.value, isA<LiveMissing<ExamManual>>());
      expect(live.academicYear, isNotNull);
    });
  });
}
