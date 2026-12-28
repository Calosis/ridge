import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' show Element;

import '../campus_info/published_text.dart';
import '../live/live_html.dart';
import '../live/live_source.dart';
import '../practical/guide_article.dart' show GuideLink, sentencesOf;
import 'start_dates.dart';

/// Whom a row or a paragraph of a registration page is about.
enum RegistrationPart { firstYears, returning, postgraduates }

/// One row of a faculty's table: who registers when, how and where. All of it
/// in UCT's words.
@immutable
class RegistrationRow {
  const RegistrationRow({
    required this.parts,
    required this.who,
    required this.dates,
    required this.printed,
    this.how = '',
    this.where = '',
    this.time = '',
    this.note = '',
    this.more = const [],
  });

  final Set<RegistrationPart> parts;

  /// "All new BSc students". One line for each programme that is named.
  final List<String> who;

  /// Those that could be read. Without a year they are of the year in which
  /// the page was read, see [StartSpan.sure].
  final List<StartSpan> dates;

  /// The cell with the dates, as it stands there.
  final String printed;

  /// The same for a page about [year]: "18 January (SEAT), 27 January
  /// (PeopleSoft)". EBE puts what a day is for on a line under it.
  String printedIn(int year) => printed
      .replaceAll(RegExp('\\s+$year\\b'), '')
      .replaceAllMapped(
        RegExp(r',\s*([A-Z]{2,5})(?=,|$)'),
        (short) => ' (${short[1] == 'PS' ? 'PeopleSoft' : short[1]})',
      );

  final String how;
  final String where;
  final String time;
  final String note;

  /// Other columns, each with its heading.
  final List<({String label, String text})> more;

  /// Whether this is about orientation, which has a step of its own.
  bool get isOrientation =>
      how.toLowerCase() == 'orientation' ||
      RegExp(
        r'^(?:postgraduate )?orientation\b',
        caseSensitive: false,
      ).hasMatch(who.join(' '));

  /// Whether one registers on these days. Commerce also lists the week for
  /// changing courses and the day on which all of it ends.
  bool get isRegistering =>
      !isOrientation &&
      !RegExp(
        r'\bchange of curriculum\b|\bregistration ends\b|\boverflow\b',
        caseSensitive: false,
      ).hasMatch(who.join(' '));

  /// Whether a day is printed that can't be one of the year it is for.
  bool get isUnclear => printed.isNotEmpty && dates.isEmpty;

  RegistrationRow _with(List<String> others) => RegistrationRow(
    parts: parts,
    who: [
      ...who,
      for (final other in others)
        if (!who.contains(other)) other,
    ],
    dates: dates,
    printed: printed,
    how: how,
    where: where,
    time: time,
    note: note,
    more: more,
  );

  RegistrationRow _without(Set<String> sentences) => sentences.isEmpty
      ? this
      : RegistrationRow(
          parts: parts,
          who: who,
          dates: dates,
          printed: printed,
          how: how,
          where: where,
          time: time,
          note: [
            for (final sentence in sentencesOf(note))
              if (!sentences.contains(sentence)) sentence,
          ].join(' '),
          more: more,
        );

  /// Whether [other] says the same about somebody else.
  bool _isLike(RegistrationRow other) =>
      printed == other.printed &&
      how == other.how &&
      where == other.where &&
      time == other.time &&
      note == other.note &&
      setEquals(parts, other.parts) &&
      listEquals(more, other.more);
}

/// A sentence that a student has to know, such as the last day to register.
@immutable
class RegistrationRule {
  const RegistrationRule(this.text, this.parts, {this.by});

  final String text;
  final Set<RegistrationPart> parts;

  /// The day it names as the last one.
  final DateTime? by;
}

/// When and how one faculty registers its students.
@immutable
class RegistrationPage {
  const RegistrationPage({
    required this.rows,
    this.rules = const [],
    this.guides = const [],
    this.orientation = const [],
    this.opens = false,
  });

  final List<RegistrationRow> rows;

  /// Rows about orientation, for one part of the students.
  final List<RegistrationRow> orientation;

  /// Whether a single day is the one from which on they can register: "Students
  /// must log in from the dates noted above".
  final bool opens;
  final List<RegistrationRule> rules;

  /// Step-by-step guides, mostly as PDFs. Their name often has a year.
  final List<({GuideLink link, Set<RegistrationPart> parts})> guides;

  /// What [part] has to know about [year]. Rows of another year are left out,
  /// and so is a rule that names another one.
  RegistrationPage forPart(RegistrationPart part, int year) {
    final rows = <RegistrationRow>[], orientation = <RegistrationRow>[];
    for (final row in this.rows) {
      if (!row.parts.contains(part)) continue;
      final own = row.dates.where((span) => span.last.year == year);
      if (row.dates.isNotEmpty && own.isEmpty) continue;
      if (row.isOrientation) {
        if (own.any((span) => span.sure)) orientation.add(row);
        continue;
      }
      final same = rows.indexWhere(row._isLike);
      same < 0 ? rows.add(row) : rows[same] = rows[same]._with(row.who);
    }
    final dated = rows.any((row) => row.dates.any((span) => span.sure));
    final said = <String>{};
    return RegistrationPage(
      // Without one date that is surely of this year, all of it may be old.
      rows: dated ? rows : const [],
      rules: [
        for (final rule in rules)
          if (rule.parts.contains(part) &&
              (rule.by == null || rule.by!.year == year) &&
              (dated || rule.by != null) &&
              !yearsIn(rule.text).any((other) => other < year) &&
              // The same sentence stands in row after row.
              said.add(rule.text))
            rule,
      ],
      guides: [
        for (final guide in guides)
          if (guide.parts.contains(part)) guide,
      ],
      orientation: orientation,
      opens: opens,
    );
  }

  /// From the first to the last day on which anybody of [rows] registers. Null
  /// when no row gives a day that is surely right.
  StartSpan? get span => allOf([
    for (final row in rows)
      if (row.isRegistering)
        for (final day in row.dates)
          if (day.sure) day,
  ]);

  /// Whether the day depends on who somebody is.
  bool get depends =>
      {
        for (final row in rows)
          if (row.dates.isNotEmpty && row.isRegistering) row.printed,
      }.length >
      1;

  /// The last day to register, if the page names one.
  DateTime? get deadline =>
      rules.map((rule) => rule.by).nonNulls.firstOrNull ??
      rows
          .where((row) => _ends.hasMatch(row.who.join(' ')))
          .firstOrNull
          ?.dates
          .lastOrNull
          ?.last;

  static final _ends = RegExp(r'^registration ends$', caseSensitive: false);
}

const _undergraduates = {
  RegistrationPart.firstYears,
  RegistrationPart.returning,
};

/// For whom a guide is, if its name says so. Commerce has all of them in one
/// list.
Set<RegistrationPart>? _readers(String guide) {
  bool says(String words) =>
      RegExp('\\b(?:$words)\\b', caseSensitive: false).hasMatch(guide);
  if (says('gsb|postgraduates?')) return const {RegistrationPart.postgraduates};
  if (says('(?:1st|first)[- ]years?')) {
    return const {RegistrationPart.firstYears};
  }
  return says('undergraduates?') ? _undergraduates : null;
}

final _new = RegExp(r'\b(?:first[- ]years?|new)\b', caseSensitive: false);
final _back = RegExp(
  r'\b(?:return\w*|(?:second|third|fourth)[- ]years?)\b',
  caseSensitive: false,
);
final _deadline = RegExp(
  r'\bmust\b.*\b(?:registered|registration)\b.*\bby\b|'
  r'\bdeadline of\b',
  caseSensitive: false,
);
final _late = RegExp(
  r'\blate registration\b|\bregister late\b',
  caseSensitive: false,
);
final _guide = RegExp(
  r'registration steps|programme enrolment|shopping cart|choose your degree',
  caseSensitive: false,
);

/// Reads the registration page of a faculty. The faculties lay theirs out in
/// different ways: tables under "Undergraduate" and "First-year students", or
/// one table with a column for the cohort. The columns are known by their
/// headings.
///
/// Throws a [FormatException] without a table that has dates.
RegistrationPage readRegistration(LiveReply reply) {
  final article = uctPage(reply.html());
  final rows = <RegistrationRow>[];
  final rules = <RegistrationRule>[];
  final guides = <({GuideLink link, Set<RegistrationPart> parts})>[];

  // Before a heading says otherwise a page is about undergraduates.
  var level = _undergraduates;
  var part = _undergraduates;
  for (final element in article.querySelectorAll('h2, h3, h4, p, li, table')) {
    if (element.localName != 'table' && _within(element, 'table')) continue;
    final text = plain(element);
    switch (element.localName) {
      case 'h2' || 'h3' || 'h4':
        final heading = text.toLowerCase();
        if (heading.contains('postgraduate')) {
          level = part = const {RegistrationPart.postgraduates};
        } else if (heading.contains('undergraduate')) {
          level = part = _undergraduates;
        } else if (_named(heading) case final named?
            when level == _undergraduates) {
          part = named;
        } else if (element.localName != 'h4') {
          // "Points to note" is for everybody again, "Notes" for those above.
          part = level;
        }
      case 'table':
        for (final row in _table(element, part, level, reply.checkedAt)) {
          // A last day that stands among the notes of a row is one as well.
          final found = _rules(row.note, row.parts, level, reply.checkedAt);
          rules.addAll(found);
          rows.add(row._without({for (final rule in found) rule.text}));
        }
      default:
        // An item is read once, not again as the paragraph in it.
        if (element.localName == 'p' && _within(element, 'li')) continue;
        rules.addAll(_rules(text, part, level, reply.checkedAt));
        for (final link in element.querySelectorAll('a[href]')) {
          final address = safeLink(link.attributes['href'], reply.address);
          final name = plain(link);
          if (address == null || !_guide.hasMatch(name)) continue;
          if (guides.any((guide) => guide.link.address == address)) continue;
          guides.add((
            link: GuideLink(name, address),
            parts: _readers(name) ?? part,
          ));
        }
    }
  }
  if (!rows.any((row) => row.dates.isNotEmpty)) {
    throw const FormatException('No table with dates');
  }
  return RegistrationPage(
    rows: rows,
    rules: rules,
    guides: guides,
    opens: RegExp(
      r'must log ?in(?:to)?\b.* from the dates? noted above',
      caseSensitive: false,
    ).hasMatch(plain(article)),
  );
}

bool _within(Element element, String name) {
  for (var up = element.parent; up != null; up = up.parent) {
    if (up.localName == name) return true;
  }
  return false;
}

Set<RegistrationPart>? _named(String text) =>
    switch ((_new.hasMatch(text), _back.hasMatch(text))) {
      (true, false) => const {RegistrationPart.firstYears},
      (false, true) => const {RegistrationPart.returning},
      (true, true) => _undergraduates,
      _ => null,
    };

/// The year that a date without one belongs to: registration is in January and
/// February.
int _coming(DateTime at) => at.month > 6 ? at.year + 1 : at.year;

enum _Column { who, how, note, where, time, date }

_Column? _column(String heading) {
  final text = heading.toLowerCase();
  // "Date Cohort/Programme code" is about the cohort, and "Type of
  // registration & venue" about the type.
  return text.contains(RegExp('cohort|programme code'))
      ? _Column.who
      : text.contains(RegExp(r'\b(?:type|mode)\b'))
      ? _Column.how
      : text.contains(RegExp('important|information|notes'))
      ? _Column.note
      : text.contains('venue')
      ? _Column.where
      : text.contains(RegExp(r'\btimes?\b'))
      ? _Column.time
      : text.contains('programme')
      ? _Column.how
      : text.contains('date')
      ? _Column.date
      : null;
}

Iterable<RegistrationRow> _table(
  Element table,
  Set<RegistrationPart> part,
  Set<RegistrationPart> level,
  DateTime at,
) sync* {
  final grid = tableGrid(table);
  if (grid.length < 2) return;
  final headings = [for (final cell in grid.first) plain(cell)];
  final columns = [for (final heading in headings) _column(heading)];
  if (!columns.contains(_Column.date)) return;

  for (final row in grid.skip(1)) {
    final who = <String>[];
    final dates = <StartSpan>[];
    final said = <_Column, String>{};
    final more = <({String label, String text})>[];
    final seen = <Element>{};
    for (final (index, cell) in row.indexed) {
      // A cell that spans columns is in each of them.
      if (index >= columns.length || !seen.add(cell)) continue;
      final lines = textLines(cell);
      if (lines.isEmpty) continue;

      final column = columns[index];
      final text = lines.join(column == _Column.note ? ' ' : ', ');
      if (column == _Column.who) {
        who.addAll(_joined(lines));
      } else if (column == _Column.date) {
        said[_Column.date] = text;
        for (final line in lines) {
          dates.addAll(datesIn(line, year: _coming(at)));
        }
      } else if (column == null || said.containsKey(column)) {
        if (said[column] != text) {
          more.add((label: headings[index], text: text));
        }
      } else {
        said[column] = text;
      }
    }
    if (who.isEmpty && dates.isEmpty) continue;

    final printed = said[_Column.date] ?? '';
    // A whole sentence in the place of a date says more than the date.
    final sentence = printed.length > 70;
    yield RegistrationRow(
      parts: level.length == 1
          ? level
          // "All returning students" also stands in the table of first-years.
          : _named(who.join(' ')) ?? part,
      who: who,
      dates: dates,
      printed: sentence ? '' : printed,
      how: said[_Column.how] ?? '',
      where: said[_Column.where] ?? '',
      time: said[_Column.time] ?? '',
      note: [if (sentence) printed, ?said[_Column.note]].join(' '),
      more: more,
    );
  }
}

/// "HCert (ACET) &" goes on in the next line.
List<String> _joined(List<String> lines) {
  final joined = <String>[];
  for (final line in lines) {
    if (joined.isNotEmpty && RegExp(r'(?:&|\band)$').hasMatch(joined.last)) {
      joined.last += ' $line';
    } else {
      joined.add(line);
    }
  }
  return joined;
}

List<RegistrationRule> _rules(
  String text,
  Set<RegistrationPart> part,
  Set<RegistrationPart> level,
  DateTime at,
) {
  final rules = <RegistrationRule>[];
  for (final sentence in sentencesOf(text)) {
    final deadline = _deadline.hasMatch(sentence);
    if (!deadline && !_late.hasMatch(sentence)) continue;
    // "By 12:00 on 8 February" is about handing in a thesis.
    if (sentence.toLowerCase().contains('dissertation')) continue;

    final by = deadline
        ? datesIn(
            sentence,
            year: _coming(at),
          ).where((day) => day.sure).lastOrNull
        : null;
    if (deadline && by == null && !_late.hasMatch(sentence)) continue;
    rules.add(
      RegistrationRule(
        sentence,
        // It may stand among the notes for returning students only.
        sentence.startsWith('All students') ? level : part,
        by: by?.last,
      ),
    );
  }
  return rules;
}
