import 'dart:convert';

import 'package:http/testing.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/live/live_storage.dart';

/// Official pages that were read a moment ago and hold a made-up year: a
/// vacation from 29 August to 6 September 2026, Heritage Day on 24 September,
/// study days from 28 October and exams from 2 November.
///
/// Nothing is asked of the network. Set [read] to false for a phone that has
/// never been able to read the two pages. They were read [at] this moment.
Future<LiveData> academicYearLive({bool read = true, DateTime? at}) async {
  final storage = LiveStorage.memory();
  Future<void> save(LiveSource<Object> source, String page) => storage.write(
    source.id,
    SavedReply(
      address: source.uri,
      checkedAt: at ?? DateTime.now().toUtc(),
      bytes: utf8.encode(
        '<html><body><main><div class="region-content">$page</div></main>'
        '</body></html>',
      ),
    ),
  );
  if (read) {
    await save(termsSource, _terms);
    await save(academicDaysSource, [_month(9), _month(10), _month(11)].join());
  }
  return LiveData(
    storage: storage,
    client: MockClient((_) async => throw Exception('No connection')),
    now: at == null ? DateTime.now : () => at,
  );
}

const _terms =
    '<table>'
    '<tr><th></th><th>2026</th></tr>'
    '<tr><td>1st quarter</td><td>16 February to 27 March</td></tr>'
    '<tr><td>2nd quarter</td><td>7 April to 22 May</td></tr>'
    '<tr><td>3rd quarter</td><td>20 July to 28 August</td></tr>'
    '<tr><td>Vacation</td><td>29 August to 6 September</td></tr>'
    '<tr><td>4th quarter</td><td>7 September to 20 November</td></tr>'
    '</table>';

String _month(int month) {
  const names = {9: 'September', 10: 'October', 11: 'November'};
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final rows = StringBuffer();
  var exam = 0;
  for (
    var day = DateTime.utc(2026, month);
    day.month == month;
    day = day.add(const Duration(days: 1))
  ) {
    final weekend = day.weekday > DateTime.friday;
    final (programme, other) = switch ((month, day.day)) {
      (9, 24) => ('Public holiday', 'Heritage Day'),
      (10, >= 28) when !weekend => ('Consolidation day', ''),
      (11, >= 2 && <= 20) when !weekend => ('Exams day ${++exam}', ''),
      _ => ('', ''),
    };
    rows.write(
      '<tr><td>${day.day}</td><td>${weekdays[day.weekday - 1]}</td>'
      '<td>$programme</td><td>$other</td></tr>',
    );
  }
  return '<table><tr><th>${names[month]} 2026</th><th></th>'
      '<th>Student programme</th><th>Meetings</th></tr>$rows</table>';
}
