import 'package:html/dom.dart';

/// Reads dates, times and tables the way UCT's pages print them.
///
/// Days and times are campus values: UTC dates that carry South African
/// wall-clock fields, as everywhere in Ridge.

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// 1 to 12 for "January", "Jan" or "jan.", otherwise null.
int? monthNumber(String word) {
  final letters = word.toLowerCase().replaceAll('.', '');
  if (letters.length < 3) return null;

  final index = _months.indexWhere(
    (month) => month.toLowerCase().startsWith(letters),
  );
  return index < 0 ? null : index + 1;
}

const _weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// 1 (Monday) to 7 for "Tue", "Tues" or "Tuesday", otherwise null.
int? weekdayNumber(String word) {
  final letters = word.trim().toLowerCase();
  if (letters.length < 3) return null;

  final index = _weekdays.indexOf(letters.substring(0, 3));
  return index < 0 ? null : index + 1;
}

/// A campus date, or null when there is no such day.
DateTime? dayOf(int year, int month, int day) {
  final date = DateTime.utc(year, month, day);
  return date.month == month && date.day == day ? date : null;
}

/// One line of text: no-break spaces and line breaks become plain spaces.
String oneLine(String text) =>
    text.replaceAll(RegExp(r'[\s\u00a0\u200b]+'), ' ').trim();

final _date = RegExp(r'(\d{1,2}) ([A-Za-z]{3,9})\.? (\d{4})');

/// The first date with a year in [text], such as "5 January 2027".
DateTime? dateIn(String text) {
  for (final match in _date.allMatches(oneLine(text))) {
    final month = monthNumber(match[2]!);
    if (month == null) continue;
    final date = dayOf(int.parse(match[3]!), month, int.parse(match[1]!));
    if (date != null) return date;
  }
  return null;
}

final _range = RegExp(
  r'^(\d{1,2})(?: ([A-Za-z]{3,9}))?(?: (\d{4}))? ?(?:to|-|–|—) ?'
  r'(\d{1,2}) ([A-Za-z]{3,9})(?: (\d{4}))?$',
);

/// "21 to 29 August 2027" or "8 February to 19 March", where [year] is the one
/// printed elsewhere. Null when it is anything else, or runs backwards.
({DateTime first, DateTime last})? dateRange(String text, {int? year}) {
  final match = _range.firstMatch(oneLine(text));
  if (match == null) return null;

  final lastMonth = monthNumber(match[5]!);
  final firstMonth = match[2] == null ? lastMonth : monthNumber(match[2]!);
  final lastYear = int.tryParse(match[6] ?? '') ?? year;
  final firstYear = int.tryParse(match[3] ?? '') ?? lastYear;
  if (lastMonth == null || firstMonth == null || lastYear == null) return null;

  final first = dayOf(firstYear!, firstMonth, int.parse(match[1]!));
  final last = dayOf(lastYear, lastMonth, int.parse(match[4]!));
  if (first == null || last == null || last.isBefore(first)) return null;
  return (first: first, last: last);
}

final _clock = RegExp(r'^(\d{1,2})(?:[:h.](\d{2}))? ?(am|pm)?$');

/// Minutes after midnight for "8:30am", "5pm", "08h30" or "17:00".
int? clockMinutes(String text) {
  final match = _clock.firstMatch(oneLine(text).toLowerCase());
  if (match == null || (match[2] == null && match[3] == null)) return null;

  var hour = int.parse(match[1]!);
  final minute = int.parse(match[2] ?? '0');
  if (match[3] != null) {
    if (hour < 1 || hour > 12) return null;
    hour = hour % 12 + (match[3] == 'pm' ? 12 : 0);
  }
  if (hour > 24 || minute > 59 || (hour == 24 && minute > 0)) return null;
  return hour * 60 + minute;
}

/// From one time to another, in minutes after midnight of the day it starts.
/// `to` is more than 1440 when it runs past midnight.
typedef HourSpan = ({int from, int to});

/// Null when either time is unreadable. A span that seems to end before it
/// starts runs into the next day.
HourSpan? hourSpan(String from, String to) {
  final start = clockMinutes(from), end = clockMinutes(to);
  if (start == null || end == null) return null;
  return (from: start, to: end <= start ? end + 1440 : end);
}

/// The lines of a cell or block: each paragraph and line break starts a new
/// one. Comments, where old pages keep outdated dates, are not text.
List<String> textLines(Element element) {
  final lines = <String>[];
  final line = StringBuffer();
  void end() {
    final text = oneLine(line.toString());
    if (text.isNotEmpty) lines.add(text);
    line.clear();
  }

  void visit(Node node) {
    if (node is Text) {
      line.write(node.data);
    } else if (node is Element) {
      final block = _blocks.contains(node.localName);
      if (block) end();
      node.nodes.forEach(visit);
      if (block) end();
    }
  }

  element.nodes.forEach(visit);
  end();
  return lines;
}

const _blocks = {
  'p', 'br', 'div', 'li', 'ul', 'ol', 'tr', 'table', 'h1', 'h2', //
  'h3', 'h4', 'h5', 'h6', 'blockquote', 'section', 'article',
};

/// [table] as rows of cells in their printed columns. A cell that spans rows
/// or columns is found in each of them.
List<List<Element>> tableGrid(Element table) {
  final open = <int, ({Element cell, int left})>{};
  final grid = <List<Element>>[];
  for (final row in table.querySelectorAll('tr')) {
    if (_ownerTable(row) != table) continue;

    final line = <Element>[];
    void fill() {
      for (var held = open[line.length]; held != null;) {
        final column = line.length;
        line.add(held.cell);
        if (held.left > 1) {
          open[column] = (cell: held.cell, left: held.left - 1);
        } else {
          open.remove(column);
        }
        held = open[line.length];
      }
    }

    for (final cell in row.children) {
      if (cell.localName != 'td' && cell.localName != 'th') continue;
      fill();
      final down = _span(cell, 'rowspan');
      for (var across = _span(cell, 'colspan'); across > 0; across--) {
        if (down > 1) open[line.length] = (cell: cell, left: down - 1);
        line.add(cell);
      }
    }
    fill();
    grid.add(line);
  }
  return grid;
}

int _span(Element cell, String name) =>
    (int.tryParse(cell.attributes[name] ?? '') ?? 1).clamp(1, 60);

Element? _ownerTable(Element row) {
  var parent = row.parent;
  while (parent != null && parent.localName != 'table') {
    parent = parent.parent;
  }
  return parent;
}
