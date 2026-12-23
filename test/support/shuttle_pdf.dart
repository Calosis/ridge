import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';

/// Draws timetables that look like the PDFs on UCT's page, with made-up times.
///
/// It is not a PDF library: it writes what those files use, and lets a test add
/// what they do not.
class SheetPdf {
  SheetPdf({this.width = 860, this.height = 842});

  final double width, height;
  final _page = StringBuffer();
  double _y = 60;

  static const _left = 50.0;
  static const _size = 11.0;

  /// How wide letters and spaces are, in parts of the letter size.
  static const _letter = .5, _space = .23;

  double get y => _y;

  /// One line of text. [x] is its left edge, or its middle when [centred].
  void text(
    String text, {
    double x = _left,
    double? y,
    double size = _size,
    bool centred = false,
    String color = '0 0 0',
    String before = '',
  }) {
    final spaces = ' '.allMatches(text).length;
    final wide = ((text.length - spaces) * _letter + spaces * _space) * size;
    final left = centred ? x - wide / 2 : x;
    final string = [
      for (final code in _winAnsi(text))
        code < 0x20 || code > 0x7e || '()\\'.codeUnits.contains(code)
            ? '\\${code.toRadixString(8).padLeft(3, '0')}'
            : String.fromCharCode(code),
    ].join();
    _page.writeln(
      'q $color rg BT $before /F1 1 Tf $size 0 0 $size $left '
      '${height - (y ?? _y)} Tm ($string) Tj ET Q',
    );
  }

  static List<int> _winAnsi(String text) => [
    for (final code in text.runes)
      switch (code) {
        0x2013 => 0x96,
        0x2019 => 0x92,
        _ => code,
      },
  ];

  /// A line on its own.
  void line(String text, {String color = '0 0 0', double gap = 24}) {
    this.text(text, color: color);
    _y += gap;
  }

  /// Sentences in one box, over several lines.
  void box(List<String> lines) {
    for (final line in lines) {
      text(line);
      _y += 15;
    }
    _y += 12;
  }

  /// Black, and as thin as a border, unless told otherwise.
  void rule(
    double x,
    double y,
    double wide,
    double high, {
    String color = '0 0 0',
  }) => _page.writeln('$color rg $x ${height - y - high} $wide $high re f');

  void draw(String operators) => _page.writeln(operators);

  /// A table: the stops, then the trips with an empty string where nothing is
  /// printed. [shift] moves one time sideways.
  void table(
    List<String> stops,
    List<List<String>> trips, {
    bool borders = true,
    double column = 76,
    double pitch = 16,
    (int, int, double)? shift,
  }) {
    final top = _y - 13;
    void row(List<String> cells, [int? number]) {
      for (final (index, cell) in cells.indexed) {
        if (cell.isEmpty) continue;
        final moved = shift != null && shift.$1 == number && shift.$2 == index
            ? shift.$3 * column
            : 0;
        text(cell, x: _left + column * (index + .5) + moved, centred: true);
      }
      _y += pitch;
    }

    row(stops);
    for (final (index, trip) in trips.indexed) {
      row(trip, index);
    }
    if (borders) {
      for (var i = 0; i <= stops.length; i++) {
        rule(_left + column * i, top, 1, _y - 10 - top);
      }
      rule(_left, top, column * stops.length, 1);
    }
    _y += 20;
  }

  /// [turned] stores the page on its side, as some of UCT's are.
  Uint8List build({
    bool turned = false,
    bool bundled = false,
    String page = '',
    String catalog = '',
    String trailer = '',
    String resources = '',
    List<String> objects = const [],
    int pages = 1,
  }) => pdfFile(
    '${turned ? '0 1 -1 0 $height 0 cm\n' : ''}$_page',
    page:
        '/MediaBox [0 0 ${turned ? '$height $width' : '$width $height'}] '
        '${turned ? '/Rotate 90 ' : ''}$page',
    catalog: catalog,
    trailer: trailer,
    resources: resources,
    objects: objects,
    pages: pages,
    bundled: bundled,
  );
}

/// A PDF with one page that shows [content]. [objects] get the numbers from 10.
Uint8List pdfFile(
  String content, {
  String page = '/MediaBox [0 0 595 842]',
  String catalog = '',
  String trailer = '',
  String resources = '',
  List<String> objects = const [],
  int pages = 1,
  bool bundled = false,
  List<int>? packed,
}) {
  final file = BytesBuilder();
  void write(String text) => file.add(latin1.encode(text));
  final places = <int, int>{};
  void stream(int number, String dict, List<int> bytes) {
    places[number] = file.length;
    write('$number 0 obj\n<<$dict /Length ${bytes.length}>>\nstream\n');
    file.add(bytes);
    write('\nendstream\nendobj\n');
  }

  final bodies = {
    1: '<</Type /Catalog /Pages 2 0 R $catalog>>',
    2: '<</Type /Pages /Count $pages /Kids [${'3 0 R ' * pages}]>>',
    3:
        '<</Type /Page /Parent 2 0 R /Contents 4 0 R /Resources '
        '<</Font <</F1 5 0 R>> $resources>> $page>>',
    5:
        '<</Type /Font /Subtype /TrueType /BaseFont /Sample '
        '/Encoding /WinAnsiEncoding /FirstChar 32 /LastChar 255 '
        '/Widths [230 ${'500 ' * 223}]>>',
    for (final (index, object) in objects.indexed) 10 + index: object,
  };
  write('%PDF-1.6\n');
  stream(4, '/Filter /FlateDecode', packed ?? zip(latin1.encode(content)));

  if (!bundled) {
    for (final MapEntry(key: number, value: body) in bodies.entries) {
      places[number] = file.length;
      write('$number 0 obj\n$body\nendobj\n');
    }
    final start = file.length;
    write('xref\n0 1\n0000000000 65535 f \n');
    for (final MapEntry(key: number, value: at) in places.entries) {
      write('$number 1\n${'$at'.padLeft(10, '0')} 00000 n \n');
    }
    write('trailer\n<</Size 100 /Root 1 0 R $trailer>>\n');
    write('startxref\n$start\n%%EOF\n');
    return file.takeBytes();
  }

  // The way newer programs write it, UCT's too: the objects packed together,
  // and the table of contents as a stream.
  final numbers = StringBuffer(), all = StringBuffer();
  for (final MapEntry(key: number, value: body) in bodies.entries) {
    numbers.write('$number ${all.length} ');
    all.write('$body ');
  }
  stream(
    6,
    '/Type /ObjStm /N ${bodies.length} /First ${numbers.length} '
    '/Filter /FlateDecode',
    zip(latin1.encode('$numbers$all')),
  );
  final start = file.length;
  places[7] = start;
  final inside = bodies.keys.toList();
  final rows = BytesBuilder();
  for (var number = 0; number < 10 + objects.length; number++) {
    final (kind, where, index) = inside.contains(number)
        ? (2, 6, inside.indexOf(number))
        : places.containsKey(number)
        ? (1, places[number]!, 0)
        : (0, 0, 0);
    rows.add([kind, where >> 16 & 255, where >> 8 & 255, where & 255, index]);
  }
  stream(
    7,
    '/Type /XRef /Size ${10 + objects.length} /W [1 3 1] /Root 1 0 R '
    '/Filter /FlateDecode $trailer',
    zip(rows.takeBytes()),
  );
  write('startxref\n$start\n%%EOF\n');
  return file.takeBytes();
}

List<int> zip(List<int> bytes) => ZLibEncoder().convert(bytes);

const green = '0 .69 .31', red = '1 0 0';

/// Route 1 as UCT lays it out: tables on weekdays with a change of pattern
/// between them, and one for weekends and public holidays.
SheetPdf routeOnePdf({
  String title = 'Vacation Timetable 21 Dec 26 - 10 Jan 27',
  String route = 'Route 1: Claremont – South Stop',
}) => SheetPdf()
  ..line(title)
  ..line(route, color: green)
  ..line('Monday – Friday', gap: 26)
  ..table(
    ['UC South', 'Claremont', 'Tugwell'],
    [
      ['', '06:31', '06:41'],
      ['06:51', '07:06', '07:21'],
      ['08:11', '08:26', '08:41'],
    ],
  )
  ..box([
    'Route pattern change, 9:46 trip from North Stop operates via',
    'Claremont to Mowbray - Forest Hill',
  ])
  ..line('Claremont  - Forest Hill via Mowbray', color: green, gap: 28)
  ..table(
    ['UC North', 'UC South', 'Claremont', 'Mowbray', 'Forest Hill', 'Tugwell'],
    [
      ['09:46', '09:51', '10:06', '10:21', '10:26', '10:36'],
    ],
  )
  ..line('Route 1: Claremont – South Stop', color: green, gap: 28)
  ..table(
    ['UC South', 'Claremont', 'Tugwell'],
    [
      ['', '', '11:36'],
      ['11:46', '12:06', '12:21'],
      ['15:46', '16:06', '16:21'],
      ['17:31', '17:51', ''],
    ],
  )
  ..line('Weekend & Public Holiday', gap: 20)
  ..table(
    ['UC North', 'Claremont', 'Tugwell'],
    [
      ['', '', '07:21'],
      ['07:26', '07:41', ''],
      ['', '', '11:56'],
      ['12:01', '12:21', ''],
    ],
  )
  ..line(cardNote, color: red);

/// Route 11: weekdays only, and nothing about public holidays.
SheetPdf routeElevenPdf() => SheetPdf()
  ..line('Vacation Timetable 21 Dec 26 - 10 Jan 27')
  ..line('Route 11: Obz Square via FHS - North Stop', color: green)
  ..line('Monday – Friday', gap: 26)
  ..table(
    ['UC North', 'Tugwell', 'Obz Square', 'FHS'],
    [
      ['', '', '06:31', '06:36'],
      ['06:51', '07:01', '07:06', '07:11'],
      ['11:01', '11:16', '11:21', '11:26'],
      ['16:46', '17:01', '17:06', '17:11'],
    ],
  )
  ..line(cardNote, color: red);

/// Routes 13 and 14 in one file, on weekends.
SheetPdf loopsPdf() => SheetPdf()
  ..line('Vacation Timetable 21 Dec 26 - 10 Jan 27')
  ..line('Route 13: Weekend residence loop', color: green)
  ..text('Clockwise', x: 220)
  ..line('Saturday & Sunday')
  ..table(
    ['UC North', 'Kramer', 'Tugwell', 'GSR', 'Claremont', 'Tugwell'],
    [
      ['08:01', '08:06', '08:11', '08:46', '09:01', '09:16'],
      ['14:01', '14:06', '14:11', '14:36', 'No service', '14:41'],
    ],
  )
  ..line('Route 14: Weekend residence loop', color: green)
  ..text('Anti-clockwise', x: 220)
  ..line('Saturday & Sunday')
  ..table(
    ['UC North', 'Kramer', 'Tugwell', 'Claremont', 'FHS'],
    [
      ['09:41', '09:46', '09:51', '10:11', '10:46'],
    ],
  )
  ..line(cardNote, color: red);

const cardNote =
    'NB: No access without UCT student & staff card or vistors pass';
