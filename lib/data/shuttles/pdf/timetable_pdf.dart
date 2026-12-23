import 'dart:typed_data';

import '../shuttle_departures.dart';
import '../shuttle_stops.dart';
import '../shuttle_timetable.dart';
import 'pdf_file.dart';
import 'pdf_page.dart';

/// What UCT's page says about a PDF before anyone has opened it.
typedef TimetablePdfClaim = ({
  Set<String> numbers,
  ShuttleServicePeriod dates,

  /// Stops in the timetables Ridge already has, as [shuttleStopId] values.
  Set<String> stops,
});

/// The times in a PDF, as the tables that UCT's sheets have too.
class TimetablePdf {
  const TimetablePdf({
    required this.title,
    required this.ends,
    required this.tabs,
    required this.times,
  });

  /// As printed, with the dates.
  final String title;

  /// See [ShuttleRoute.ends].
  final Set<String> ends;

  /// One for each kind of day, labelled as printed.
  final List<Timetable> tabs;

  /// How many times there are in all tables.
  final int times;

  /// Reads the timetable in [bytes], or throws a [PdfRefused].
  ///
  /// It is all or nothing. A student who waits for a bus that Ridge put in the
  /// wrong column is worse off than one who has to open the PDF, so every word
  /// on the page has to be one that this understands:
  ///
  /// * each time stands under exactly one stop, and between its borders;
  /// * times rise along each trip and down each column;
  /// * every column is a stop that Ridge knows;
  /// * the route and the dates are the ones on UCT's page, [claim];
  /// * the days are printed above each table, and no day has two timetables;
  /// * a sentence that could change what runs is one whose meaning is known.
  static TimetablePdf read(
    Uint8List bytes,
    TimetablePdfClaim claim, [
    PdfLimits limits = const PdfLimits(),
  ]) => _Sheet(PdfPage.read(bytes, limits), claim).read();
}

typedef _Piece = ({
  String text,
  double left,
  double right,
  double y,
  double size,
  PdfColor color,
});

extension on _Piece {
  double get middle => (left + right) / 2;
}

/// A weekday from 1 to 7, or [_holiday].
typedef _Days = Set<int>;
const _holiday = 0;

class _Table {
  _Table(this.days, this.heads, this.stops);

  final _Days days;
  final List<_Piece> heads;
  final List<String> stops;
  final rows = <List<String>>[];
}

/// A sentence that a student gets to read in full.
class _Note {
  _Note(this.text, this.days);

  final String text;

  /// The timetable it stands in. Null when it is about all of them.
  final _Days? days;
}

class _Sheet {
  _Sheet(this.page, this.claim);

  final PdfPage page;
  final TimetablePdfClaim claim;

  final labels = <(_Days, String)>[];

  /// Tables and notes from top to bottom.
  final parts = <Object>[];
  final numbers = <String>{};

  /// What each title of a route has as its ends.
  final ends = <Set<String>>[];
  final promised = <void Function()>[];
  String? title;
  _Days? days;
  _Table? table;
  int cells = 0, quoted = 0;

  Iterable<_Table> get tables => parts.whereType<_Table>();

  TimetablePdf read() {
    final lines = _lines();
    var words = <_Piece>[];
    void finish() {
      _words(words);
      words = [];
    }

    for (final line in lines) {
      if (line.any((piece) => isDeparture(piece.text))) {
        finish();
        _row(line);
      } else if (line.length > 1 &&
          line.any((piece) => _stop(piece.text) != null)) {
        finish();
        _heads(line);
      } else {
        table = null;
        words.addAll(line);
      }
    }
    finish();

    for (final check in promised) {
      check();
    }
    if (title == null) refuse('no dates');
    if (numbers.length != claim.numbers.length) {
      refuse('not the route on UCT’s page');
    }
    if (tables.isEmpty) refuse('no table');
    if (tables.any((table) => table.rows.isEmpty)) refuse('an empty table');

    // Counted again in the bare text, without any idea of tables.
    final printed = lines
        .map((line) => _anyTime.allMatches(line.map((p) => p.text).join(' | ')))
        .fold(0, (sum, found) => sum + found.length);
    if (printed != cells + quoted) refuse('a time that is in no table');
    return TimetablePdf(
      title: title!,
      ends:
          ends.isNotEmpty &&
              ends.every(
                (own) =>
                    own.length == ends.first.length &&
                    own.containsAll(ends.first),
              )
          ? ends.first
          : const {},
      tabs: _tabs(),
      times: cells,
    );
  }

  // From characters to words

  /// The words on each line, from top to bottom and from left to right. A gap
  /// or a border ends a piece.
  List<List<_Piece>> _lines() {
    final letters = page.glyphs.where((glyph) => !glyph.isSpace).toList()
      ..sort((a, b) => a.y.compareTo(b.y));
    final lines = <List<PdfGlyph>>[];
    for (final letter in letters) {
      final last = lines.lastOrNull;
      if (last == null || letter.y - last.first.y > .25 * letter.size) {
        if (last != null &&
            letter.y - last.last.y <
                .95 *
                    (letter.size < last.last.size
                        ? letter.size
                        : last.last.size)) {
          // Such as a time between two rows, that belongs to both or neither.
          refuse('lines that run into each other');
        }
        lines.add([letter]);
      } else {
        last.add(letter);
      }
    }
    return [for (final line in lines) _pieces(line)];
  }

  List<_Piece> _pieces(List<PdfGlyph> line) {
    line.sort((a, b) => a.left.compareTo(b.left));
    final pieces = <_Piece>[];
    var text = StringBuffer();
    var first = line.first, last = line.first;
    void end() => pieces.add((
      text: '$text',
      left: first.left,
      right: last.right,
      y: first.y,
      size: first.size,
      color: first.color,
    ));

    for (final letter in line) {
      if (!identical(letter, line.first)) {
        final gap = letter.left - last.right;
        if (gap < -.35 * letter.size) refuse('words on top of each other');
        if (gap > .8 * letter.size ||
            _borders(letter.y - .3 * letter.size)
                .any((x) => x > last.middle && x < letter.middle)) {
          end();
          text = StringBuffer();
          first = letter;
        } else if (gap > .12 * letter.size) {
          text.write(' ');
        }
      }
      text.write(letter.text);
      last = letter;
    }
    end();
    return pieces;
  }

  /// Where vertical borders cross the height [y], from left to right.
  List<double> _borders(double y) {
    final found = [
      for (final line in page.uprights)
        if (line.top <= y && line.bottom >= y) (line.left + line.right) / 2,
    ]..sort();
    return [
      for (final (index, x) in found.indexed)
        if (index == 0 || x - found[index - 1] > 3) x,
    ];
  }

  // Tables

  String? _stop(String text) => shuttleStopNamed(text, claim.stops);

  void _heads(List<_Piece> line) {
    final days = this.days;
    if (days == null) refuse('a table without days');
    parts.add(
      table = _Table(days, line, [
        for (final piece in line)
          _stop(piece.text) ?? refuse('an unknown stop: ${piece.text}'),
      ]),
    );
  }

  static final _none = RegExp(r'^(no service|[-–—]+)$', caseSensitive: false);

  void _row(List<_Piece> line) {
    final table = this.table;
    if (table == null) refuse('times without stops above them');

    final row = List.filled(table.heads.length, '');
    var previous = -1;
    for (final piece in line) {
      final column = _column(piece, table.heads);
      if (column <= previous) refuse('two times for one stop');
      previous = column;
      if (_none.hasMatch(piece.text)) {
        row[column] = piece.text;
        continue;
      }
      if (!isDeparture(piece.text)) refuse('not a time: ${piece.text}');
      row[column] = piece.text.padLeft(5, '0');
      cells++;
    }

    int? before;
    for (final time in row.where(isDeparture)) {
      final minute = _minute(time);
      if (minute < 5 * 60) {
        refuse('a night bus, and the page does not say of which night');
      }
      if (before != null && minute <= before) refuse('a trip back in time');
      if (before != null && minute - before > 60) {
        refuse('a stop that takes an hour to reach');
      }
      before = minute;
    }
    for (final (column, time) in row.indexed) {
      if (!isDeparture(time)) continue;
      final above = table.rows.reversed
          .map((row) => row[column])
          .where(isDeparture)
          .firstOrNull;
      if (above != null && _minute(time) <= _minute(above)) {
        refuse('times that do not rise');
      }
    }
    if (table.rows.lastOrNull case final above?
        when _minute(row.firstWhere(isDeparture)) <=
            _minute(above.firstWhere(isDeparture))) {
      refuse('trips that are not in order');
    }
    table.rows.add(row);
  }

  static int _minute(String time) {
    final parts = time.split(':').map(int.parse).toList();
    return parts[0] * 60 + parts[1];
  }

  /// The stop that [cell] stands under. Its middle has to be close to the
  /// middle of one name and far from all others, and where the table has
  /// borders, both have to stand between the same two.
  int _column(_Piece cell, List<_Piece> heads) {
    var column = 0;
    var near = double.infinity, next = double.infinity;
    for (final (index, head) in heads.indexed) {
      final away = (head.middle - cell.middle).abs();
      if (away < near) {
        next = near;
        near = away;
        column = index;
      } else if (away < next) {
        next = away;
      }
    }
    if (near > .3 * next) refuse('between two columns: ${cell.text}');

    final borders = _borders(cell.y - .3 * cell.size);
    if (borders.isEmpty) return column;
    int slot(_Piece piece) => borders.where((x) => x < piece.middle).length;
    for (final (index, head) in heads.indexed) {
      if (slot(head) != slot(heads.first) + index) {
        refuse('borders that do not fit the stops');
      }
    }
    if (slot(heads.first) == 0 || slot(heads.last) == borders.length) {
      refuse('borders that do not fit the stops');
    }
    if (slot(cell) != slot(heads[column])) {
      refuse('under one stop and in the box of another: ${cell.text}');
    }
    if (cell.left < borders[slot(cell) - 1] - 1 ||
        cell.right > borders[slot(cell)] + 1) {
      refuse('across a border: ${cell.text}');
    }
    return column;
  }

  // Everything around the tables

  static final _anyTime = RegExp(r'\d{1,2}:\d{2}');

  /// [pieces] stand between two tables. Titles and days are lines of their own;
  /// what is left over are sentences, which run over several.
  void _words(List<_Piece> pieces) {
    final rest = <_Piece>[];
    void sentence() {
      if (rest.isEmpty) return;
      final text = rest.map((piece) => piece.text).join(' ');
      if (text.length > 500) refuse('more text than a timetable has');
      _sentence(text);
      rest.clear();
    }

    for (final piece in pieces) {
      final last = rest.lastOrNull;
      if (last != null &&
          (last.color != piece.color ||
              (last.size - piece.size).abs() > .5 ||
              piece.y - last.y > 1.6 * piece.size ||
              piece.y == last.y)) {
        sentence();
      }
      // The second line of a sentence can look like a title.
      if (rest.isNotEmpty || !_title(piece.text)) rest.add(piece);
    }
    sentence();
  }

  bool _title(String text) {
    if (text.length > 200) return false;
    if (_dates(text) case final dates?) {
      if (dates != claim.dates) refuse('other dates than UCT’s page: $text');
      title ??= text;
      return true;
    }
    if (_dayLabel(text) case final said?) {
      days = said;
      for (final (other, _) in labels) {
        if (!_same(other, said) && other.any(said.contains)) {
          refuse('two timetables for one day: $text');
        }
      }
      if (!labels.any((label) => _same(label.$1, said))) {
        labels.add((said, _label(text)));
      }
      return true;
    }
    if (_route.firstMatch(text) case final match?) {
      final said = {
        for (final number in RegExp(r'\d+[A-Z]?').allMatches(match[1]!))
          number[0]!,
      };
      if (!claim.numbers.containsAll(said)) {
        refuse('not the route on UCT’s page: $text');
      }
      final rest = match[2]!.replaceAll(_residence, '').split(_between);
      if (rest.any((part) => _stop(part) == null && _risky.hasMatch(part))) {
        refuse('a title that says more: $text');
      }
      numbers.addAll(said);
      ends.add(shuttleEnds(match[2]!, claim.stops));
      return true;
    }
    return _way.hasMatch(text) ||
        // Such as "Claremont - Forest Hill via Mowbray".
        text.split(_between).every((name) => _stop(name) != null);
  }

  static final _route = RegExp(
    r'^Routes? (\d+[A-Z]?(?:(?:, ?| ?/ ?| ?& ?| and )\d+[A-Z]?)*) ?: ?(\D+)$',
  );
  static final _residence = RegExp(
    r'\bweekend residence loops?\b',
    caseSensitive: false,
  );
  static final _way = RegExp(
    r'^(?:(?:anti|counter)[- ]?clockwise|clockwise|half loop|full loop|'
    r'outbound|inbound|outward|return|route pattern change)$',
    caseSensitive: false,
  );
  static final _between = RegExp(
    r'\s*[-–—/&,]\s*|\s+(?:via|to|and)\s+',
    caseSensitive: false,
  );

  static final _timetable = RegExp(
    r'^(?:(?:uct|shuttles?|jammie|vacation|holiday|exam|term|core|'
    r'consolidated|new|updated|revised)\s+)*(?:timetables?|schedule)'
    r'(?:\s+(?:valid|effective))?(?:\s+(?:from|for))?\s*[:,(–-]?\s*'
    r'(\d[\w\s,–—-]*)\)?$',
    caseSensitive: false,
  );
  static final _dateWord = RegExp(
    r'^(?:jan|feb|mar|apr|may|june?|july?|aug|sep|oct|nov|dec|january|'
    r'february|march|april|august|sept|september|october|november|december|'
    r'to|till|until|st|nd|rd|th)$',
    caseSensitive: false,
  );

  /// The dates in the title of a timetable. Null when [text] is no such title.
  static ShuttleServicePeriod? _dates(String text) {
    final range = _timetable.firstMatch(text)?[1];
    if (range == null) return null;
    final known = RegExp('[A-Za-z]+')
        .allMatches(range)
        .every((word) => _dateWord.hasMatch(word[0]!));
    // Two of them would be two timetables on one page.
    if (!known || RegExp(r'\d+').allMatches(range).length > 4) return null;
    return ShuttleServicePeriod.parse(range);
  }

  static const _week = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  static const _weekday =
      '(mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:rs(?:day)?)?|'
      'fri(?:day)?|sat(?:urday)?|sun(?:day)?)s?';
  static final _span = RegExp('^$_weekday ?- ?$_weekday\$');
  static final _oneDay = RegExp('^$_weekday\$');

  static String _label(String text) =>
      text.replaceAll(RegExp(r'\s+to\s+', caseSensitive: false), ' – ');

  /// "Monday – Friday", "Weekend & Public Holidays". Null when [text] says
  /// anything else, or more.
  static _Days? _dayLabel(String text) {
    final days = <int>{};
    final parts = _label(text)
        .toLowerCase()
        .replaceAll(RegExp('[–—]'), '-')
        .replaceFirst(RegExp(r'\s*(?:timetable|service|times)?\s*:?$'), '')
        .split(RegExp(r'\s*[&,+]\s*|\s+and\s+'));
    int day(String name) => _week.indexOf(name.substring(0, 3)) + 1;
    for (final part in parts) {
      if (_span.firstMatch(part) case final match?) {
        final first = day(match[1]!), last = day(match[2]!);
        for (var one = first; ; one = one % 7 + 1) {
          days.add(one);
          if (one == last) break;
        }
      } else if (_oneDay.firstMatch(part) case final match?) {
        days.add(day(match[1]!));
      } else if (RegExp(r'^weekdays?$').hasMatch(part)) {
        days.addAll([1, 2, 3, 4, 5]);
      } else if (RegExp(r'^weekends?$').hasMatch(part)) {
        days.addAll([6, 7]);
      } else if (RegExp(r'^(?:public )?holidays?$').hasMatch(part)) {
        days.add(_holiday);
      } else {
        return null;
      }
    }
    return days;
  }

  static bool _same(_Days a, _Days b) =>
      a.length == b.length && a.containsAll(b);

  // Sentences

  /// Phone numbers, mail and web addresses change no bus.
  static final _contact = RegExp(
    r'\+?\d[\d ()-]{7,}\d|\S+@\S+|(?:https?://|www\.)\S+',
  );

  /// Words of a sentence that may be about which buses run, and when.
  static final _risky = RegExp(
    r"\d|\b(?:mon|tues|wednes|thurs|fri|satur|sun)days?\b|\bweek|\bholiday|"
    r'\b(?:jan|febr)uary|\bmarch|\bapril|\bmay\b|\bjun|\bjul|\baugust|'
    r'\w+ember\b|\boctober|\btoday|\btomorrow|\bdaily|\bnight|\bevening|'
    r'\bmorning|\bafternoon|\bno\b|\bnot\b|\bnone\b|n[’\x27]t\b|\bcancel|'
    r'\bsuspend|\bexcept|\bexclud|\bonly\b|\buntil\b|\btill\b|\bfrom\b|'
    r'\bunless\b|\binstead\b|\breplac|\bchang|\bdelay|\bdivert|\bclos|\bend|'
    r'\bstart|\bbegin|\bfirst\b|\blast\b|\bbefore\b|\bafter\b|\bduring\b|'
    r'\bbetween\b|\bwill\b|\bmust\b|\bbreak\b|\brequest|\bvia\b|\bdepart|'
    r'\boperat|\brun|\bstops?\b|\btemporar|\bearl|\blate',
    caseSensitive: false,
  );

  static final _cards = RegExp(
    r'^(?:NB:? ?)?No access without [a-z &/]*\bcards?\b[a-z &/]*\.?$',
    caseSensitive: false,
  );
  static final _traffic = RegExp(
    r'^Shuttles may not (?:operate|run|be) on time during peak periods'
    r'[a-z ,]*\btraffic\b[a-z ,]*\.?$',
    caseSensitive: false,
  );
  static final _break = RegExp(
    r'^Break in service\. No shuttles to and from ([a-z ]+?) outside of these '
    r'times\.?$',
    caseSensitive: false,
  );
  static final _pattern = RegExp(
    r'^Route pattern change,? ((?:\d{1,2}:\d{2}(?:, | and | & )?)+) trips? '
    r'from ([a-z ]+?) operates? via ([a-z –-]+?)\.?$',
    caseSensitive: false,
  );

  /// Every sentence goes on to the student, in full. Those that could change
  /// which buses run have to be ones that the tables already follow, because a
  /// tile or a widget has no room to explain.
  void _sentence(String text) {
    if (_cards.hasMatch(text) || _traffic.hasMatch(text)) {
      parts.add(_Note(text, null));
      return;
    }
    if (_break.firstMatch(text) case final match?) {
      final stop = _stop(match[1]!), days = this.days;
      promised.add(() {
        if (stop == null ||
            days == null ||
            !tables.any((t) => t.days == days && t.stops.contains(stop))) {
          refuse('a break at an unknown stop: $text');
        }
      });
      parts.add(_Note(text, days));
      return;
    }
    if (_pattern.firstMatch(text) case final match?) {
      final times = [
        for (final time in _anyTime.allMatches(match[1]!))
          time[0]!.padLeft(5, '0'),
      ];
      final from = _stop(match[2]!), days = this.days;
      final via = match[3]!.split(_between).map(_stop).toList();
      quoted += times.length;
      promised.add(() {
        // The table under it has to show just that.
        final follows = tables.any(
          (table) =>
              table.days == days &&
              table.stops.first == from &&
              via.every(table.stops.contains) &&
              times.every((time) => table.rows.any((r) => r.first == time)),
        );
        if (!follows) refuse('a change that is in no table: $text');
      });
      parts.add(_Note(text, days));
      return;
    }
    if (_risky.hasMatch(text.replaceAll(_contact, ''))) {
      refuse('a sentence Ridge does not know: $text');
    }
    parts.add(_Note(text, null));
  }

  // The result

  List<Timetable> _tabs() {
    final tabs = <Timetable>[];
    for (final (index, (days, label)) in labels.indexed) {
      final mine = tables.where((table) => _same(table.days, days)).toList();
      if (mine.isEmpty) refuse('days without a table: $label');
      final tab = Timetable(
        label: label,
        gid: 'pdf-$index',
        rows: [
          for (final part in parts)
            if (part is _Table) ...[
              if (_same(part.days, days)) ...[part.stops, ...part.rows],
            ] else if (part is _Note)
              if (part.days == null || _same(part.days!, days)) [part.text],
        ],
      );
      // Everything after this goes by what Timetable makes of the rows, and by
      // the label for the days.
      if (tab.sections.length != mine.length ||
          mine.indexed.any(
            (entry) =>
                '${tab.sections[entry.$1].headers}' != '${entry.$2.stops}' ||
                '${tab.sections[entry.$1].rows}' != '${entry.$2.rows}',
          )) {
        refuse('a table that reads differently');
      }
      for (var day = 1; day <= 7; day++) {
        // fact: any week will do that begins on the first of a month
        final date = DateTime.utc(2024, 1, day);
        if (timetableRunsOn(label, date, holiday: false) !=
                days.contains(day) ||
            timetableRunsOn(label, date, holiday: true) !=
                days.contains(_holiday)) {
          refuse('days that read differently: $label');
        }
      }
      tabs.add(tab);
    }
    return tabs;
  }
}
