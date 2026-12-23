import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/exams/exam_timetable.dart';

import 'exam_site_fixture.dart';

void main() {
  test(
    'imports SAST exam time and total duration, retaining seat and venue',
    () {
      final result = parseExamTimetable(
        '''<nav>2026 Year-end exams timetable</nav>
<div class="card"><div class="card-header">Friday, 20 November INF2011S Paper 1 <span>14:00 PM</span></div>
<div class="card-body">Systems Design &amp; Development<br>Total duration: 3hrs<br>INF Dept<br>Seat#: N/A</div></div>''',
      );
      expect(result.single.start, DateTime.utc(2026, 11, 20, 12));
      expect(result.single.end, DateTime.utc(2026, 11, 20, 15));
      expect(result.single.details, contains('Seat#: N/A'));
    },
  );
  test('does not interpret login or changed markup as an empty timetable', () {
    expect(
      () => parseExamTimetable('<form>Microsoft sign in</form>'),
      throwsFormatException,
    );
    expect(
      () => parseExamTimetable('<nav>2026 exams</nav>'),
      throwsFormatException,
    );
  });

  // Made up, besides UCT's own words: see `examNothingPage`.
  const heading = '<nav>2027 exams timetable for SAMPLE001</nav>';
  test('UCT’s list without exams is an answer of its own', () {
    for (final page in [
      '$heading<form><input type="hidden" name="__VIEWSTATE" value="x"></form>',
      '$heading<div>No exams found.</div><footer>Privacy policy</footer>',
      '$heading<p>You have no scheduled examinations</p><a href="/">Back</a>',
      '<h2>Exam timetable</h2><p>Your timetable has not yet been released.</p>',
      '<title>Exam timetable</title><p>The timetable will be published soon.</p>',
      '$heading<div class="card">There are no exams for you</div>',
    ]) {
      expect(parseExamTimetable(page), isEmpty, reason: page);
    }
  });
  test('UCT’s words for no exams are an answer, whatever its scripts say', () {
    expect(parseExamTimetable(examNothingPage), isEmpty);
    expect(mentionsExams(examNothingPage), isFalse);
    final period = examPeriodOf(examNothingPage)!;
    expect(period.name, '2027 Supplementary and Deferred exams');
    expect((period.cycle, period.year), (ExamCycle.supplementary, 2027));
    expect(period.code, '2027S');
    expect(examPeriodOf(examListPage())!.year, 2027);
    expect(parseExamTimetable(examListPage()), hasLength(1));
  });
  test('a page that proves nothing is never an empty timetable', () {
    for (final page in [
      // Not a page that Ridge knows.
      '',
      '<p>No exams found.</p>',
      '<nav>Exam timetable</nav>',
      '$heading<div>Something new</div>',
      // Signing in, or a step before the list.
      '$heading<input type="password">',
      '$heading<p>No exams found</p><input type="checkbox"> I agree',
      '$heading<p>Examinations policy</p>',
      '$heading<input type="submit" value="Accept">',
      '$heading<button>Continue</button>',
      // Something went wrong.
      '$heading<p>No exams found because of an error.</p>',
      '$heading<p>No timetable is available during maintenance.</p>',
      // Exams, on a page that has changed.
      '$heading<table><tr><td>ABC1234S</td></tr></table><p>No exams found</p>',
      '$heading<div>Seat#: 12</div>',
      '$heading<p>If no exams are listed, contact the exams office.</p>',
    ]) {
      expect(
        () => parseExamTimetable(page),
        throwsFormatException,
        reason: page,
      );
    }
  });
}
