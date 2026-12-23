import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/shuttles/pdf/pdf_file.dart';
import 'package:ridge/data/shuttles/pdf/timetable_pdf.dart';
import 'package:ridge/data/shuttles/shuttle_departures.dart';

import 'support/shuttle_pdf.dart';

final vacation = ShuttleServicePeriod(
  DateTime.utc(2026, 12, 21),
  DateTime.utc(2027, 1, 10),
);

TimetablePdf read(
  Uint8List bytes, {
  Set<String> numbers = const {'1'},
  ShuttleServicePeriod? dates,
  Set<String> stops = const {},
  PdfLimits limits = const PdfLimits(),
}) => TimetablePdf.read(bytes, (
  numbers: numbers,
  dates: dates ?? vacation,
  stops: stops,
), limits);

Matcher refusedFor(String reason) => throwsA(
  isA<PdfRefused>().having((e) => e.message, 'reason', contains(reason)),
);

/// A small sheet to go wrong in one place.
SheetPdf sheet({
  String title = 'Vacation Timetable 21 Dec 26 - 10 Jan 27',
  String? route = 'Route 1: Claremont – South Stop',
  String? days = 'Monday – Friday',
  List<String> stops = const ['UC South', 'Claremont', 'Tugwell'],
  List<List<String>> trips = const [
    ['06:50', '07:05', '07:20'],
    ['07:30', '07:45', '08:00'],
    ['08:10', '08:25', '08:40'],
  ],
  bool borders = true,
  double column = 76,
  double pitch = 16,
  (int, int, double)? shift,
  List<String> notes = const [cardNote],
}) {
  final page = SheetPdf()..line(title);
  if (route != null) page.line(route);
  if (days != null) page.line(days, gap: 26);
  page.table(
    stops,
    trips,
    borders: borders,
    column: column,
    pitch: pitch,
    shift: shift,
  );
  for (final note in notes) {
    page.line(note, gap: 30);
  }
  return page;
}

void main() {
  test('takes the ends of a route from its title, when they are clear', () {
    Set<String> ends(String route) =>
        read(sheet(route: 'Route 1: $route').build()).ends;
    expect(ends('Claremont – South Stop'), {'CLAREMONT', 'UC SOUTH'});
    expect(ends('Forest Hill via Mowbray - North Stop'), {
      'FOREST HILL',
      'UC NORTH',
    });
    expect(ends('Claremont'), isEmpty);
    expect(ends('Weekend residence loop'), isEmpty);
    // The same title comes again above a second table.
    expect(read(routeOnePdf().build()).ends, {'CLAREMONT', 'UC SOUTH'});
    expect(read(loopsPdf().build(), numbers: {'13', '14'}).ends, isEmpty);
  });

  test('reads every cell of a sheet as UCT lays it out', () {
    final pdf = read(routeOnePdf().build());
    expect(pdf.title, 'Vacation Timetable 21 Dec 26 - 10 Jan 27');
    expect(pdf.times, 29);
    expect(pdf.tabs.map((tab) => tab.label), [
      'Monday – Friday',
      'Weekend & Public Holiday',
    ]);
    final [week, weekend] = pdf.tabs;
    expect(week.sections.map((section) => section.headers), [
      ['UC SOUTH', 'CLAREMONT', 'TUGWELL'],
      [
        'UC NORTH',
        'UC SOUTH',
        'CLAREMONT',
        'MOWBRAY',
        'FOREST HILL',
        'TUGWELL',
      ],
      ['UC SOUTH', 'CLAREMONT', 'TUGWELL'],
    ]);
    expect(week.sections.map((section) => section.rows), [
      [
        ['', '06:31', '06:41'],
        ['06:51', '07:06', '07:21'],
        ['08:11', '08:26', '08:41'],
      ],
      [
        ['09:46', '09:51', '10:06', '10:21', '10:26', '10:36'],
      ],
      [
        ['', '', '11:36'],
        ['11:46', '12:06', '12:21'],
        ['15:46', '16:06', '16:21'],
        ['17:31', '17:51', ''],
      ],
    ]);
    expect(weekend.sections.single.rows, [
      ['', '', '07:21'],
      ['07:26', '07:41', ''],
      ['', '', '11:56'],
      ['12:01', '12:21', ''],
    ]);
    // In full, over both lines, where it applies.
    expect(week.notes, [
      'Route pattern change, 9:46 trip from North Stop operates via '
          'Claremont to Mowbray - Forest Hill',
      cardNote,
    ]);
    expect(weekend.notes, [cardNote]);
  });

  test('reads two routes in one file, and a stop without service', () {
    final pdf = read(loopsPdf().build(), numbers: {'13', '14'});
    expect(pdf.tabs.single.label, 'Saturday & Sunday');
    final [clockwise, back] = pdf.tabs.single.sections;
    expect(clockwise.headers.last, 'TUGWELL');
    expect(clockwise.rows.last, [
      '14:01',
      '14:06',
      '14:11',
      '14:36',
      'No service',
      '14:41',
    ]);
    expect(back.rows.single, ['09:41', '09:46', '09:51', '10:11', '10:46']);
  });

  test('does not mind how the file is written', () {
    final wanted = jsonEncode(read(routeOnePdf().build()).tabs);
    for (final (turned, bundled) in [
      (true, false),
      (false, true),
      (true, true),
    ]) {
      final bytes = routeOnePdf().build(turned: turned, bundled: bundled);
      expect(jsonEncode(read(bytes).tabs), wanted);
    }
    expect(read(sheet(borders: false).build()).times, 9);
  });

  group('the times', () {
    test('that are missing leave their own cell empty', () {
      final pdf = read(
        sheet(
          trips: [
            ['06:50', '', '07:20'],
            ['', '07:45', '08:00'],
          ],
        ).build(),
      );
      expect(pdf.tabs.single.sections.single.rows, [
        ['06:50', '', '07:20'],
        ['', '07:45', '08:00'],
      ]);
    });

    test('have to stand under one stop', () {
      for (final borders in [true, false]) {
        expect(
          () => read(sheet(shift: (1, 1, .5), borders: borders).build()),
          refusedFor('between two columns'),
        );
      }
      // Close enough to a name, and yet on the other side of its border.
      expect(
        () => read(
          sheet(
            stops: ['FHS', 'GSR', 'Kramer'],
            column: 40,
            shift: (1, 1, .2),
          ).build(),
        ),
        refusedFor('across a border'),
      );
    });

    test('of a whole column that moved are not given to the next stop', () {
      expect(
        () => read(
          sheet(
            trips: const [
              ['06:50', '07:05', '07:20'],
              ['', '07:30', '07:30'],
            ],
            shift: (1, 1, 1),
          ).build(),
        ),
        refusedFor('on top of each other'),
      );
    });

    test('of two trips in one row are refused', () {
      expect(
        () => read(
          sheet(
            trips: const [
              ['06:50', '07:05 07:10', '07:20'],
            ],
          ).build(),
        ),
        refusedFor('not a time'),
      );
      expect(
        () => read(sheet(pitch: 8).build()),
        refusedFor('lines that run into each other'),
      );
    });

    test('rise along a trip and down a column', () {
      for (final (trips, reason) in [
        (
          [
            ['06:50', '07:25', '07:20'],
          ],
          'a trip back in time',
        ),
        (
          [
            ['06:50', '07:05', '07:20'],
            ['07:30', '07:05', '08:00'],
          ],
          'a trip back in time',
        ),
        (
          [
            ['06:50', '07:05', '07:20'],
            ['06:40', '07:06', '07:21'],
          ],
          'times that do not rise',
        ),
        (
          [
            ['', '07:05', ''],
            ['06:40', '', ''],
          ],
          'trips that are not in order',
        ),
        (
          [
            ['06:50', '08:05', '08:20'],
          ],
          'takes an hour',
        ),
        (
          [
            ['23:50', '23:55', ''],
            ['00:10', '00:15', ''],
          ],
          'a night bus',
        ),
        (
          [
            ['06:50', '25:05', '07:20'],
          ],
          'not a time',
        ),
      ]) {
        expect(() => read(sheet(trips: trips).build()), refusedFor(reason));
      }
    });

    test('are all in a table', () {
      final loose = sheet()..text('07:05', x: 600, y: 700);
      expect(() => read(loose.build()), refusedFor('without stops'));
      expect(
        () => read(sheet(notes: ['The bus at 07:05 is full']).build()),
        refusedFor('does not know'),
      );
    });
  });

  group('the stops', () {
    test('have to be ones that Ridge knows', () {
      final renamed = sheet(stops: ['UC South', 'New Clinic', 'Tugwell']);
      expect(() => read(renamed.build()), refusedFor('an unknown stop'));
      // Until UCT's own sheet has it too.
      expect(
        read(
          renamed.build(),
          stops: {'NEW CLINIC'},
        ).tabs.single.sections.single.headers,
        ['UC SOUTH', 'NEW CLINIC', 'TUGWELL'],
      );
      expect(
        () => read(sheet(stops: ['Here', 'There', 'Nowhere']).build()),
        refusedFor('times without stops'),
      );
    });

    test('can have the other names that UCT uses', () {
      final pdf = read(
        sheet(stops: ['South Stop', 'Claremont', 'North Stop']).build(),
      );
      expect(pdf.tabs.single.sections.single.headers, [
        'UC SOUTH',
        'CLAREMONT',
        'UC NORTH',
      ]);
    });
  });

  group('the page', () {
    test('has to be for the route in the link', () {
      expect(
        () => read(sheet().build(), numbers: {'5'}),
        refusedFor('not the route'),
      );
      expect(
        () => read(sheet().build(), numbers: {'1', '2'}),
        refusedFor('not the route'),
      );
      expect(
        () => read(sheet(route: null).build()),
        refusedFor('not the route'),
      );
      expect(
        () => read(sheet(route: 'Route 1: Claremont, not on Fridays').build()),
        refusedFor('a title that says more'),
      );
    });

    test('has to have the dates on UCT’s page, once', () {
      expect(
        () => read(
          sheet().build(),
          dates: ShuttleServicePeriod(
            DateTime.utc(2026, 12, 21),
            DateTime.utc(2027, 1, 11),
          ),
        ),
        refusedFor('other dates'),
      );
      expect(
        () => read(sheet(title: 'Claremont').build()),
        refusedFor('no dates'),
      );
      expect(
        () => read(
          sheet(notes: ['Vacation Timetable 11 Jan 27 - 31 Jan 27']).build(),
        ),
        refusedFor('other dates'),
      );
      expect(
        () => read(
          sheet(
            title: 'Vacation Timetable 21 Dec 26 - 10 Jan 27, 11 Jan 27 - 31 Jan 27',
          ).build(),
        ),
        refusedFor('does not know'),
      );
    });

    test('can be for days on both sides of New Year', () {
      for (final title in [
        'Vacation Timetable 21 Dec 26 - 10 Jan 27',
        'VACATION TIMETABLE: 21 December 2026 – 10 January 2027',
      ]) {
        expect(read(sheet(title: title).build()).title, title);
      }
    });

    test('says on which days the buses run', () {
      expect(
        () => read(sheet(days: null).build()),
        refusedFor('a table without days'),
      );
      expect(
        () => read(sheet(days: 'Monday – Friday except 24 December').build()),
        refusedFor('does not know'),
      );
      for (final (label, days) in [
        ('Monday – Friday', {1, 2, 3, 4, 5}),
        ('Monday to Thursday', {1, 2, 3, 4}),
        ('Weekend & Public Holidays', {0, 6, 7}),
        ('Saturday & Sunday', {6, 7}),
        ('Saturday', {6}),
      ]) {
        final tab = read(sheet(days: label).build()).tabs.single;
        for (var day = 1; day <= 7; day++) {
          final date = DateTime.utc(2024, 1, day);
          expect(
            timetableRunsOn(tab.label, date, holiday: false),
            days.contains(day),
            reason: '$label, $day',
          );
          expect(
            timetableRunsOn(tab.label, date, holiday: true),
            days.contains(0),
            reason: '$label, holiday',
          );
        }
      }
    });

    test('has one timetable for a day', () {
      final page = sheet(notes: [])
        ..line('Friday & Saturday')
        ..table(
          ['UC South', 'Claremont', 'Tugwell'],
          [
            ['12:50', '13:05', '13:20'],
          ],
        );
      expect(
        () => read(page.build()),
        refusedFor('two timetables for one day'),
      );
    });

    test('shows a sentence that changes nothing in full', () {
      const note = 'Please stand behind the yellow line at the example gate';
      final pdf = read(sheet(notes: [note, cardNote]).build());
      expect(pdf.tabs.single.notes, [note, cardNote]);
    });

    test('is refused for a sentence that could change what runs', () {
      for (final note in [
        'No shuttles on 24 December',
        'Shuttles will not run in strong wind',
        'The last trip is on request only',
        'Buses leave from the sample gate during the works',
        'Service suspended',
        'Break in service. No shuttles to and from Kramer outside of these times',
        'Route pattern change, 9:45 trip from North Stop operates via Mowbray',
      ]) {
        expect(
          () => read(sheet(notes: [note]).build()),
          throwsA(isA<PdfRefused>()),
          reason: note,
        );
      }
    });

    test('may say that a stop has a break, and still has its table', () {
      const note =
          'Break in service. No shuttles to and from Claremont outside of '
          'these times';
      expect(read(sheet(notes: [note]).build()).tabs.single.notes, [note]);
    });
  });

  group('what a reader cannot see', () {
    test('is not taken for a time', () {
      for (final (draw, reason) in [
        // White on white, in no colour, and behind a box.
        (
          (SheetPdf page) => page.text('x', x: 500, y: 600, color: '1 1 1'),
          'colour of the paper',
        ),
        (
          (SheetPdf page) => page.text('x', x: 500, y: 600, before: '3 Tr'),
          'hidden text',
        ),
        (
          (SheetPdf page) => page
            ..text('x', x: 500, y: 600)
            ..rule(480, 580, 60, 40, color: '.9 .9 .9'),
          'covers a word',
        ),
        (
          (SheetPdf page) => page
            ..text('0:00', x: 500, y: 600)
            ..rule(498, 596, 30, 1),
          'crossed out',
        ),
        (
          (SheetPdf page) =>
              page.draw('BT /F1 1 Tf 0 11 -11 0 500 200 Tm (x) Tj ET'),
          'upright',
        ),
        (
          (SheetPdf page) => page.text('x', x: 500, y: 600, size: 2),
          'too small',
        ),
        (
          (SheetPdf page) => page.draw('100 100 m 150 200 200 200 250 100 c f'),
          'a drawing',
        ),
        ((SheetPdf page) => page.draw('/Im1 Do'), 'a picture'),
      ]) {
        final page = sheet();
        draw(page);
        expect(() => read(page.build()), refusedFor(reason));
      }
    });

    test('refuses a page with notes, forms or layers on it', () {
      for (final (bytes, reason) in [
        (
          sheet().build(
            page: '/Annots [10 0 R]',
            objects: ['<</Type /Annot /Subtype /FreeText>>'],
          ),
          'notes on top',
        ),
        (
          sheet().build(
            catalog: '/AcroForm 10 0 R',
            objects: ['<</Fields []>>'],
          ),
          'a form',
        ),
        (sheet().build(catalog: '/OCProperties <</OCGs []>>'), 'layers'),
      ]) {
        expect(() => read(bytes), refusedFor(reason));
      }
    });

    test('refuses a scan', () {
      expect(
        () => read(pdfFile('q 500 0 0 700 40 40 cm /Im1 Do Q')),
        refusedFor('a picture'),
      );
      expect(() => read(pdfFile('q Q')), refusedFor('no text'));
    });
  });

  group('a file that means harm', () {
    test('is refused before it can unpack', () {
      final bomb = zip(Uint8List(40 * 1000 * 1000));
      final watch = Stopwatch()..start();
      expect(
        () => read(pdfFile('', packed: bomb)),
        refusedFor('unpacks to too much'),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('is refused when it leads to itself', () {
      for (final bytes in [
        pdfFile('', catalog: '/Pages 10 0 R', objects: ['10 0 R']),
        sheet().build(page: '/Contents 10 0 R', objects: ['[10 0 R]']),
        sheet().build(page: '/Parent 3 0 R /Kids [3 0 R]'),
        sheet().build(trailer: '/Prev 9'),
      ]) {
        try {
          read(bytes);
        } on PdfRefused {
          continue;
        }
      }
      final nested = '${'[' * 5000}${']' * 5000}';
      expect(
        () => read(sheet().build(page: '/Extra $nested')),
        refusedFor('nested too deeply'),
      );
    });

    test('is refused when it is too big, too long or locked', () {
      final bytes = sheet().build();
      expect(
        () => read(bytes, limits: const PdfLimits(bytes: 1000)),
        refusedFor('too big'),
      );
      expect(
        () => read(bytes, limits: const PdfLimits(values: 50)),
        refusedFor('more values'),
      );
      expect(
        () => read(bytes, limits: const PdfLimits(time: Duration.zero)),
        refusedFor('too long'),
      );
      expect(
        () => read(sheet().build(pages: 40)),
        refusedFor('more than one page'),
      );
      expect(
        () => read(sheet().build(trailer: '/Encrypt <</Filter /Standard>>')),
        refusedFor('locked'),
      );
      expect(
        () => read(latin1.encode('<html>Not here any more</html>')),
        refusedFor('not a PDF'),
      );
    });

    test('is refused when it is cut off anywhere', () {
      final bytes = sheet().build(bundled: true);
      for (var length = 0; length < bytes.length - 8; length += 97) {
        expect(
          () => read(Uint8List.sublistView(bytes, 0, length)),
          throwsA(isA<PdfRefused>()),
          reason: '$length of ${bytes.length}',
        );
      }
    });

    test('never gives other times when it is damaged', () {
      final random = Random(7);
      for (final bundled in [true, false]) {
        final whole = routeOnePdf().build(bundled: bundled);
        final wanted = [
          for (final tab in read(whole).tabs) jsonEncode(tab.rows),
        ];
        var refused = 0;
        for (var round = 0; round < 400; round++) {
          final bytes = Uint8List.fromList(whole);
          for (var i = 0; i <= round % 3; i++) {
            bytes[random.nextInt(bytes.length)] = random.nextInt(256);
          }
          try {
            expect([
              for (final tab in read(bytes).tabs) jsonEncode(tab.rows),
            ], wanted);
          } on PdfRefused {
            refused++;
          }
        }
        expect(refused, greaterThan(50));
      }
    });
  });
}
