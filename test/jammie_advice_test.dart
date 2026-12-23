import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/live/live_source.dart';
import 'package:ridge/features/shuttles/jammie_advice.dart';
import 'package:ridge/features/shuttles/next_jammie.dart';

import 'shuttle_departures_test.dart' show fixture;

/// The shape of UCT's page with made-up content.
String page(String items, {String heading = 'Please note:'}) =>
    '''
<html><body>
<nav><ul><li>Shuttle overview</li><li>Parking</li></ul></nav>
<!-- <div><strong>Please note:</strong><ul><li>An old shuttle notice.</li></ul></div> -->
<div class="messages"><p><strong>$heading</strong></p><ul>$items</ul></div>
<h3>Route 1: Sample</h3>
</body></html>''';

JammieAdvice read(String html) => parseJammieAdvice(LiveReply.text(html));

void main() {
  test('reads what the page asks passengers to note, in its own words', () {
    final advice = read(
      page('''
<li>The timetables below remain valid till <strong>1 March 2030</strong>.</li>
<li>Sample Loop<ul>
  <li>Board at the&nbsp;Example Stop after 19:00.</li>
  <li>This is not a scheduled stop.</li>
</ul></li>
<li>Be at shuttle boarding points at least 5–12 minutes before departure time.</li>
'''),
    );
    expect(advice.notes, [
      (
        about: null,
        text: 'The timetables below remain valid till 1 March 2030.',
      ),
      (about: 'Sample Loop', text: 'Board at the Example Stop after 19:00.'),
      (about: 'Sample Loop', text: 'This is not a scheduled stop.'),
      (
        about: null,
        text: 'Be at shuttle boarding points at least 5–12 minutes before departure time.',
      ),
    ]);
    expect(advice.early, const Duration(minutes: 12));
  });

  test('never shows notices the page has commented out', () {
    final advice = read(page('<li>Shuttles run as usual.</li>'));
    expect(advice.notes.single.text, 'Shuttles run as usual.');
  });

  test('reads other ways of saying how early to be there', () {
    Duration? early(String words) =>
        read(page('<li>Shuttle passengers: $words</li>')).early;
    expect(early('arrive 7 minutes before departure'), _minutes(7));
    expect(early('arrive 5 to 15 minutes prior to departure'), _minutes(15));
    expect(early('arrive early'), isNull);
    // A trip length is not advice, and neither is something impossible.
    expect(early('the trip takes 25 minutes'), isNull);
    expect(early('arrive 300 minutes before departure'), isNull);
  });

  test('finds the timetables under the headings that carry their dates', () {
    final sheets = read(
      page(
        '<li>The timetables below remain valid till 10 January 2027.</li><li>Shuttles run as usual.</li>',
      ).replaceFirst('<h3>Route 1: Sample</h3>', '''
<h3>Routes valid from 21 December 2026 to 10 January 2027</h3>
<h4>Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="/media/1">Route map</a> <a href="/media/2">Route timetable</a>
<h4>Routes 13 and 14: Residence loops (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://uct.ac.za/media/3">Weekend timetable</a>
<h4>Route 5: Forest Hill (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://example.com/5">Route timetable</a>
<h4>Route 10: Hiddingh Hall</h4>
<a href="/media/4">Route timetable</a>'''),
    ).sheets;

    expect(sheets.map((sheet) => sheet.title), [
      'Route 1: Claremont',
      'Routes 13 and 14: Residence loops',
    ]);
    expect(sheets.last.numbers, {'13', '14'});
    expect(sheets.first.link.path, '/media/2');
    expect(jammieDateRange(sheets.first.dates), '21 December to 10 January');

    final route = fixture();
    expect(
      jammieSheetFor(sheets, route, DateTime.utc(2026, 12, 22)),
      sheets.first,
    );
    expect(jammieSheetFor(sheets, route, DateTime.utc(2027, 1, 11)), isNull);
  });

  test('finds what the page says about one day', () {
    final notes = read(
      page('''
<li>The timetables below remain valid till 10 January 2027.</li>
<li>No shuttles on 25 December.</li>
<li>Campus is closed from 24 December 2026 to 2 January 2027.</li>
<li>Sample Loop<ul><li>Not on public holidays.</li></ul></li>
<li>All shuttles after 20:00 leave from the example gate.</li>'''),
    ).notes;
    List<String> on(DateTime day, {bool holiday = false}) =>
        jammieNotesOn(notes, day, holiday: holiday);

    const closed = 'Campus is closed from 24 December 2026 to 2 January 2027.';
    expect(on(DateTime.utc(2026, 12, 23)), isEmpty);
    expect(on(DateTime.utc(2026, 12, 24)), [closed]);
    expect(on(DateTime.utc(2026, 12, 25), holiday: true), [
      'No shuttles on 25 December.',
      closed,
      'Sample Loop: Not on public holidays.',
    ]);
    expect(on(DateTime.utc(2027, 1, 10)), isEmpty);
  });

  test('finds the map of all routes, and one for each route', () {
    final maps = read(
      page('<li>Shuttles run as usual.</li>')
          .replaceFirst('<h3>Route 1: Sample</h3>', '''
<p><a href="/about">Route map</a></p>
<h2>Map of all shuttle routes</h2>
<a href="/all.jpg">All route maps</a> <a href="/all.jpg">Route Map</a>
<h2>Routes valid from 21 December 2026 to 10 January 2027</h2>
<h4><a href="/media/2">Route 1: Claremont (21 Dec 2026 – 10 Jan 2027)</a></h4>
<a href="/media/1">Route map</a> <a href="/media/2">Route timetable</a>
<h4>Routes 13 and 14: Residence loops (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="/media/3">Weekend timetable</a> <a href="/media/4">Route map</a>
<h4>Route 5: Forest Hill (21 Dec 2026 – 10 Jan 2027)</h4>
<a href="https://example.com/5">Route map</a>'''),
    ).maps;

    expect(
      [for (final map in maps) (map.title, map.link.path)],
      [
        ('All routes', '/all.jpg'),
        ('Route 1: Claremont', '/media/1'),
        ('Routes 13 and 14: Residence loops', '/media/4'),
      ],
    );
    expect(jammieMapFor(maps, fixture())?.title, 'Route 1: Claremont');
    expect(jammieMapFor(maps.sublist(0, 1), fixture()), isNull);
  });

  test('does not guess when the page has changed', () {
    for (final html in [
      '<html><body><h1>Page not found</h1></body></html>',
      page('<li>Shuttles run as usual.</li>', heading: 'Good to know'),
      page('<li>The pool is closed.</li>'),
      page(''),
    ]) {
      expect(() => read(html), throwsFormatException);
    }
  });
}

Duration _minutes(int count) => Duration(minutes: count);
