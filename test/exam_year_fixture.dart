import 'dart:convert';

import 'package:http/testing.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/live/live_storage.dart';

/// The first page of UCT's exam site: which exams are chosen, and its notice.
String examSitePage({
  String chosen = '2027 Supplementary and Deferred exams',
  String notice = '',
}) =>
    '<html><body><form action="./">'
    '<select id="ctl00_ddlAcadPeriod" disabled="disabled">'
    '<option value="2016M">2016 Mid-year exams</option>'
    '<option selected="selected" value="x">$chosen</option></select>'
    '<span id="ctl00_NoticesPlaceHolder_lblNotice1">$notice</span>'
    '<span id="ctl00_NoticesPlaceHolder_lblNotice2"></span>'
    '</form></body></html>';

const decemberNotice =
    'The Supplementary and Deferred (SUPP/DE) examination period is scheduled '
    'from 11 to 15 January 2027. The timetable has been published. UCT wishes '
    'students all the best for the upcoming examinations!';

/// The section of the exam rules that Ridge keeps, as lines of text.
const examWeeksText =
    '# 10.9 Dates by which timetable is to be published\n'
    'June examinations\n'
    '2nd week in March First provisional timetable published\n'
    '1st week in May Final timetable published\n'
    'October/November examinations\n'
    '2nd week in August First provisional timetable published\n'
    '3rd week in September Final timetable published\n'
    'Supplementary/deferred examinations\n'
    'Final timetable published';

/// UCT's exam year 2027 as it is read from official pages, made up in part:
/// supplementary exams in January, exams from 19 May and from 20 October.
/// Nothing is asked of the network.
Future<LiveData> examYearLive({
  String? site,
  bool weeks = true,
  bool calendar = true,
  DateTime? checkedAt,
}) async {
  final storage = LiveStorage.memory();
  final checked = checkedAt ?? DateTime.now().toUtc();
  Future<void> save(LiveSource<Object> source, String page) => storage.write(
    source.id,
    SavedReply(
      address: source.uri,
      checkedAt: checked,
      bytes: utf8.encode(page),
    ),
  );
  if (calendar) {
    await save(termsSource, _page(_terms));
    await save(
      academicDaysSource,
      _page([for (var month = 1; month <= 12; month++) _month(month)].join()),
    );
  }
  await save(examNoticeSource, site ?? examSitePage(notice: decemberNotice));
  if (weeks) await save(examManualSource, examWeeksText);
  return LiveData(
    storage: storage,
    client: MockClient((_) async => throw Exception('No connection')),
  );
}

String _page(String content) =>
    '<html><body><main><div class="region-content">$content</div></main>'
    '</body></html>';

const _terms =
    '<table>'
    '<tr><th></th><th>2027</th></tr>'
    '<tr><td>1st quarter</td><td>8 February to 19 March</td></tr>'
    '<tr><td>2nd quarter</td><td>30 March to 7 June</td></tr>'
    '<tr><td>3rd quarter</td><td>12 July to 20 August</td></tr>'
    '<tr><td>4th quarter</td><td>30 August to 17 December</td></tr>'
    '</table>';

const _names = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

String _month(int month) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final rows = StringBuffer();
  bool within(DateTime day, (int, int) from, (int, int) to) =>
      !day.isBefore(DateTime.utc(2027, from.$1, from.$2)) &&
      !day.isAfter(DateTime.utc(2027, to.$1, to.$2));
  for (
    var day = DateTime.utc(2027, month);
    day.month == month;
    day = day.add(const Duration(days: 1))
  ) {
    final programme = day.weekday > DateTime.friday
        ? ''
        : within(day, (1, 11), (1, 15))
        ? 'Supp Exams day 1'
        : within(day, (5, 19), (6, 7)) || within(day, (10, 20), (11, 8))
        ? 'Exams day 1'
        : within(day, (6, 28), (7, 2))
        ? 'Supp Exams day 1'
        : '';
    rows.write(
      '<tr><td>${day.day}</td><td>${weekdays[day.weekday - 1]}</td>'
      '<td>$programme</td><td></td></tr>',
    );
  }
  return '<table><tr><th>${_names[month - 1]} 2027</th><th></th>'
      '<th>Student programme</th><th>Meetings</th></tr>$rows</table>';
}
