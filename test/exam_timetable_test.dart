import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/exams/exam_timetable.dart';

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
}
