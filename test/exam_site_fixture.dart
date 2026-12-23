import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/data/exams/exam_sync.dart';

/// Made-up pages with the structure and the words of UCT's exam site. The
/// student number belongs to nobody.
const examStudent = 'ABCDEF001';

const examSentence =
    'I have read and understand the rules in the Exams policy manual';

const _bar =
    '<nav class="navbar">2027 Supplementary and Deferred exams<br>'
    'timetable for $examStudent</nav>';

/// Page code that knows the days of the week, as date pickers do.
const _code =
    '<script>var days = ["Monday", "Tuesday"]; var code = "ABC1234S";</script>';

/// UCT's page in front of the list.
String examEntryPage({
  String sentence = 'I have read and understand the rules in the ',
  String state = 'first',
  bool ticked = false,
}) =>
    '''
<html><head><title>UCT Examination timetable</title></head><body>
<form method="post" action="./StudentTimeTable.aspx" id="form1">
<input type="hidden" name="__EVENTTARGET" id="__EVENTTARGET" value="">
<input type="hidden" name="__VIEWSTATE" id="__VIEWSTATE" value="$state">
<h2>UCT Examination timetable</h2>
<label for="studentnumber">Student number:</label>
<input type="text" name="ctl00\$studentnumber" id="studentnumber" value="$examStudent" readonly>
<input type="checkbox" name="ctl00\$chkRules" id="chkRules"${ticked ? ' checked="checked"' : ''}>
<label for="chkRules">$sentence<a href="Exams%20Policy%20Manual.htm" target="_blank">Exams policy manual</a></label>
<input type="submit" name="ctl00\$btnContinue" id="btnContinue" value="Continue">
<div id="notices">The timetable has been published.</div>
</form>$_code</body></html>''';

/// The list, when UCT has nothing for this student.
const examNothingPage =
    '''
<html><body>$_bar
<form method="post" action="./StudentTimeTable_List.aspx">
<input type="hidden" name="__VIEWSTATE" value="list">
<small>Generated on 2026-12-22 15:15</small>
<div class="alert alert-warning">No timetable data was found for student number $examStudent for the exam period 2027S.</div>
</form>$_code</body></html>''';

String examListPage({
  String date = 'Monday, 11 January',
  String time = '09:00 AM',
  String venue = 'Example Hall',
  String seat = '14',
}) =>
    '''
<html><body>$_bar<form><div class="card">
<div class="card-header">$date <span>$time</span><br>ABC1234S Paper 1</div>
<div class="card-body">Example subject<br>Reading time: 0hrs 15min<br>
Writing time: 2hrs<br>Total duration: 2hrs 15min<br>$venue<br>Seat#: $seat</div>
</div></form>$_code</body></html>''';

/// The two pages as a site: the list is only for those who came through the
/// first page with the box ticked.
class FakeExamSite {
  FakeExamSite({this.list = examNothingPage, this.entry});

  String list;
  String? entry;
  bool through = false;

  /// What stands at the list's address before that.
  http.Response Function()? before;
  final asked = <http.Request>[];

  Iterable<String> get way =>
      asked.map((r) => '${r.method} ${r.url.path.split('_').last}');

  http.Client get client => MockClient((request) async {
    asked.add(request);
    http.Response page(String source) =>
        http.Response(source, 200, headers: {'content-type': 'text/html'});
    if (request.url.toString() == examListUrl) {
      if (through) return page(list);
      return before?.call() ??
          http.Response(
            '',
            302,
            headers: {'location': '/StudentTimeTable.aspx'},
          );
    }
    if (request.url.toString() != examStudentUrl) {
      throw StateError('Nobody else is to be asked: ${request.url}');
    }
    if (request.method == 'GET') return page(entry ?? examEntryPage());
    if (request.bodyFields['ctl00\$chkRules'] == 'on' &&
        request.bodyFields['ctl00\$btnContinue'] == 'Continue' &&
        request.bodyFields['__VIEWSTATE'] == 'first') {
      through = true;
      return http.Response(
        '',
        302,
        headers: {
          'location': '/StudentTimeTable_List.aspx',
          'set-cookie': 'way=through; path=/; HttpOnly',
        },
      );
    }
    return page(entry ?? examEntryPage());
  });
}
