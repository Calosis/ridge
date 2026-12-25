import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/campus/building_source.dart';
import 'package:ridge/data/live/live.dart';

import 'support/live_sources.dart';

String uct(String body) =>
    '<article class="node node--view-mode-full"><div class="node__content">'
    '$body</div></article>';

String buildings(
  int count, {
  String head =
      '<th><strong>Building/department</strong></th>'
      '<th>Campus/map</th><th>Map co-ordinates</th>',
}) {
  final rows = [
    for (var i = 0; i < count; i++)
      '<tr><td>Office $i (Example&nbsp;Building)</td><td>North Campus</td>'
          '<td><a href="/map.jpg">C$i</a></td></tr>',
  ];
  return uct(
    '<p>This list goes with the maps.</p>'
    '<table><thead><tr>$head</tr></thead><tbody>${rows.join()}</tbody></table>',
  );
}

/// Dates as in the law, for a year far away.
String holidays({
  String year = '2040',
  String extra = '',
  String fixed =
      '<p>1 January: New Year’s Day</p><p>21 March: Human Rights Day</p>'
      '<p>30 March: Good Friday <a href="#*">*</a><br><br>2 April: Family Day'
      '<br><br>27 April: Freedom Day<br><br>1 May: Workers\' Day<br><br>'
      '16 June: Youth Day<br><br>9 August: National Women’s Day</p>'
      '<p>24 September: Heritage Day</p><p>16 December: Day of Reconciliation'
      '<br><br>25 December: Christmas Day<br><br>26 December: Day of Goodwill</p>',
}) =>
    '<h1>Public holidays</h1><div class="field field--name-body">'
    '<h6><a href="#$year">$year</a></h6>'
    '<h2><a id="$year"></a><strong>$year</strong></h2>$fixed$extra'
    '<p>* The date varies each year.</p>'
    '<h2>21 March [Human Rights Day]</h2><p>21 March: a story</p></div>';

void main() {
  group('buildings', () {
    test('are read by the names of the columns', () {
      final found = parseBuildings(LiveReply.text(buildings(30)));
      expect(found, hasLength(30));
      expect(found.first.name, 'Office 0 (Example Building)');
      expect(found.first.campus, 'North Campus');
      expect(found.first.grid, 'C0');
      // What a student saved keeps working: this id is what is stored.
      expect(
        found.first.id,
        'building:Office 0 (Example Building):North Campus',
      );
    });

    test('are refused when the page is something else', () {
      for (final page in [
        buildings(3),
        buildings(30, head: '<th>Name</th><th>Phone</th><th>Email</th>'),
        uct('<p>We are moving to a new website</p>'),
        '',
      ]) {
        expect(
          () => parseBuildings(LiveReply.text(page)),
          throwsFormatException,
        );
      }
    });

    test('do not halve from one week to the next', () {
      final before = parseBuildings(LiveReply.text(buildings(60)));
      final fewer = parseBuildings(LiveReply.text(buildings(25)));
      expect(
        () => buildingDirectory.accept(fewer, before),
        throwsFormatException,
      );
      expect(buildingDirectory.accept(before, fewer), before);
      expect(buildingDirectory.accept(fewer, null), fewer);
    });
  });

  group('public holidays', () {
    test('are read per year, with the one-off ones', () {
      final found = parsePublicHolidays(
        LiveReply.text(
          holidays(extra: '<p>14 November: Public holiday, elections **</p>'),
        ),
      );
      // Thirteen on the page, and the Mondays after two that are Sundays.
      expect(found.names, hasLength(15));
      expect(found[DateTime(2040, 1, 2)], 'New Year’s Day observed');
      expect(found[DateTime(2040, 12, 17)], 'Day of Reconciliation observed');
      expect(found[DateTime(2040, 3, 30, 14)], 'Good Friday');
      expect(found[DateTime(2040, 4, 2)], 'Family Day');
      expect(found[DateTime(2040, 11, 14)], 'Public holiday, elections');
      expect(found[DateTime(2040, 11, 15)], isNull);
    });

    test('are refused when a year is incomplete or the page has changed', () {
      for (final page in [
        holidays(fixed: '<p>1 January: New Year’s Day</p>'),
        holidays(year: 'This year'),
        holidays(year: '20400'),
        '<p>Page not found</p>',
        '',
      ]) {
        expect(
          () => parsePublicHolidays(LiveReply.text(page)),
          throwsFormatException,
        );
      }
    });
  });

  test('every official page is a clean https address, listed once', () {
    final seen = <String>{};
    for (final page in OfficialPage.values) {
      expect(page.uri.scheme, 'https', reason: page.name);
      expect(page.uri.host, isNotEmpty, reason: page.name);
      expect(page.uri.userInfo, isEmpty, reason: page.name);
      expect(page.publisher.trim(), isNotEmpty, reason: page.name);
      final key = '${page.uri.host.replaceFirst('www.', '')}${page.uri.path}';
      expect(seen.add(key), isTrue, reason: '${page.name} is there twice');
    }
  });

  test('every source is checked, under an id of its own', () {
    final ids = [for (final source in allLiveSources) source.id];
    expect(ids.toSet(), hasLength(ids.length));
    for (final source in allLiveSources) {
      expect(source.uri.scheme, 'https', reason: source.id);
      expect(source.allows(source.uri.host), isTrue, reason: source.id);
      expect(source.allows('example.com'), isFalse, reason: source.id);
    }

    final declared = <String>{};
    final listed = StringBuffer(
      File('test/support/live_sources.dart').readAsStringSync(),
    );
    for (final file in _dartFiles()) {
      final code = file
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      declared.addAll(
        RegExp(r'const (\w+) = LiveSource\b')
            .allMatches(code)
            .map((m) => m[1]!),
      );
      for (final list in RegExp(
        r'<LiveSource<Object>>\[(.*?)\];',
        dotAll: true,
      ).allMatches(code)) {
        listed.write(list[1]);
      }
    }
    expect(declared, isNotEmpty);
    for (final name in declared) {
      expect(
        RegExp('\\b$name\\b').hasMatch('$listed'),
        isTrue,
        reason: '$name is in no list that the live check goes over',
      );
    }
  });

  /// Where a session, a redirect rule or a service address needs the host
  /// itself. Those are not links, and nothing may load them from elsewhere.
  const notLinks = {
    'uct.ombiel.co.uk',
    'amathuba.uct.ac.za',
    'examtimetable.uct.ac.za',
    'uct.primo.exlibrisgroup.com',
    'outlook.office.com',
    'uct.ac.za.libcal.com',
    'tile.openstreetmap.org',
    'www.openstreetmap.org',
    'photon.komoot.io',
    'graph.microsoft.com',
    // Named where its forecast is shown, as its terms ask.
    'open-meteo.com',
    'github.com',
    // Where Ridge reads which map to use.
    'raw.githubusercontent.com',
  };

  test('links to official pages come from the registry', () {
    final typed = <String>[];
    for (final file in _dartFiles()) {
      if (file.path.endsWith('live/official_pages.dart') ||
          // The address that a test page has unless it names another.
          file.path.endsWith('live/live_source.dart') ||
          // What a relative link in UCT's own text is relative to.
          file.path.endsWith('components/ridge_reading.dart')) {
        continue;
      }
      for (final (index, line) in file.readAsLinesSync().indexed) {
        if (line.trimLeft().startsWith('//')) continue;
        for (final link in RegExp(
          r"""['"]https?://([\w.-]+)""",
        ).allMatches(line)) {
          if (!notLinks.contains(link[1])) {
            typed.add('${file.path}:${index + 1}  ${line.trim()}');
          }
        }
      }
    }
    expect(
      typed,
      isEmpty,
      reason: '\n${typed.join('\n')}\nAdd them to OfficialPage.',
    );
  });
}

Iterable<File> _dartFiles() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
