import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/portal/student_models.dart' show uctTime;
import 'package:ridge/features/amathuba/course_labels.dart';
import 'package:ridge/features/amathuba/update_row.dart';

void main() {
  test('the day of an update is the day on campus, long or short', () {
    final date = uctTime(DateTime.utc(2026, 11, 6, 22, 30));
    expect(dayName(date), 'Saturday 7 November');
    expect(dayName(date, short: true), 'Sat 7 Nov');
  });

  test('a post preview keeps a space between its paragraphs', () {
    expect(
      discussionPreview(
        '<p>Is the cut-off wrong?</p><p>I measured <b>4</b>.2 V</p>'
        '<ul><li>twice</li><li>today</li></ul>',
      ),
      'Is the cut-off wrong? I measured 4.2 V twice today',
    );
    expect(discussionPreview('One<br/>two<BR>three'), 'One two three');
    expect(discussionPreview('  plain   text\n'), 'plain text');
    // Not a block, only a tag that starts with the same letter.
    expect(discussionPreview('pre<param>fix'), 'prefix');
  });
}
