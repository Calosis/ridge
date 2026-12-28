import 'package:flutter/foundation.dart';

import '../campus_info/published_text.dart';
import '../live/live_html.dart';
import '../live/live_source.dart';
import '../practical/guide_article.dart';
import 'start_dates.dart';

/// What UCT's own page about registration says for all faculties.
@immutable
class RegistrationDates {
  const RegistrationDates({
    required this.year,
    this.orientation,
    this.reception,
    this.online,
    this.classes,
  });

  /// The one in its heading: "UCT Registration 2027".
  final int year;

  /// The weeks before lectures, and the days on which new undergraduates are
  /// received.
  final StartSpan? orientation;
  final StartSpan? reception;

  /// When registration is open at all. Each faculty has days of its own.
  final StartSpan? online;

  /// The first day of lectures.
  final StartSpan? classes;
}

/// Throws a [FormatException] when the page does not name its year.
RegistrationDates readRegistrationDates(LiveReply reply) {
  final article = uctPage(reply.html());
  final year = article
      .querySelectorAll('h1, h2, h3')
      .map(plain)
      .where((heading) => heading.toLowerCase().contains('registration'))
      .expand(yearsIn)
      .firstOrNull;
  if (year == null) throw const FormatException('No year of registration');

  /// Each event or activity with the days that are given for it.
  final named = <(String, StartSpan)>[];
  void add(String name, String days) {
    final span = datesIn(days, year: year).firstOrNull;
    // Not a line that was forgotten when the page got its new year.
    if (span != null && span.last.year == year) {
      named.add((name.toLowerCase(), span));
    }
  }

  for (final item in article.querySelectorAll('li')) {
    final lines = textLines(item);
    if (lines.length > 1) add(lines.first, lines.skip(1).join(' '));
  }
  for (final table in article.querySelectorAll('table')) {
    for (final row in tableGrid(table).skip(1)) {
      if (row.length > 1) add(plain(row[0]), plain(row[1]));
    }
  }
  StartSpan? find(String pattern) => named
      .where((entry) => RegExp(pattern).hasMatch(entry.$1))
      .firstOrNull
      ?.$2;
  return RegistrationDates(
    year: year,
    orientation: find('^orientation'),
    reception: find('reception'),
    online: find('^online registration'),
    classes: find('start of (?:classes|lectures)'),
  );
}

/// The programme of orientation for one faculty, mostly a PDF.
@immutable
class OrientationProgramme {
  const OrientationProgramme({
    required this.faculty,
    required this.link,
    required this.year,
  });

  /// "Faculty of Law", as the page has it.
  final String faculty;
  final GuideLink link;

  /// The one in its name. Null when it has none.
  final int? year;

  bool get isPostgraduate => link.label.toLowerCase().contains('postgraduate');

  /// "Orientation Programme 1, 2027": without the faculty, which stands over
  /// it.
  String get name => link.label.replaceFirst(faculty, '').trim();
}

/// Reads the list of orientation programmes, which has a fold per faculty.
///
/// Throws a [FormatException] when it has no faculty at all. One without a
/// programme is normal: they come one by one.
List<OrientationProgramme> readOrientation(LiveReply reply) {
  final article = uctPage(reply.html());
  final found = <OrientationProgramme>[];
  var faculties = 0;
  for (final section in sections(article, reply.address)) {
    if (!section.heading.startsWith('Faculty of')) continue;
    faculties++;
    for (final link in guideLinks([section])) {
      if (!link.label.toLowerCase().contains('programme')) continue;
      found.add(
        OrientationProgramme(
          faculty: section.heading,
          link: link,
          year: yearsIn(link.label).firstOrNull,
        ),
      );
    }
  }
  if (faculties == 0) throw const FormatException('No faculties');
  return found;
}

/// When international students can pre-register, and for which year.
@immutable
class PreRegistration {
  const PreRegistration({required this.article, this.year, this.opens});

  final GuideArticle article;
  final int? year;
  final DateTime? opens;
}

final _opens = RegExp(
  r'pre-registration for the (20\d\d) academic year .*\bopen',
  caseSensitive: false,
);

/// The page stays readable without the sentence about when it opens.
PreRegistration readPreRegistration(LiveReply reply) {
  final article = readGuide(reply);
  for (final sentence in article.sentences) {
    final match = _opens.firstMatch(sentence);
    if (match == null) continue;
    final year = int.parse(match[1]!);
    return PreRegistration(
      article: article,
      year: year,
      opens: datesIn(sentence, year: year).firstOrNull?.first,
    );
  }
  return PreRegistration(article: article);
}

/// What ICTS asks new students to do, one thing after the other.
@immutable
class ItChecklist {
  const ItChecklist({required this.before, required this.onCampus});

  /// "Before you arrive on campus" and "When you get to campus".
  final List<List<LiveSpan>> before;
  final List<List<LiveSpan>> onCampus;

  /// The first link in either whose words match [pattern].
  Uri? link(String pattern) {
    final wanted = RegExp(pattern, caseSensitive: false);
    for (final span in [...before, ...onCampus].expand((item) => item)) {
      if (span.link != null && wanted.hasMatch(span.text)) return span.link;
    }
    return null;
  }
}

/// Reads the checklist: headings, each over a table with a picture and a
/// sentence in every row.
///
/// Throws a [FormatException] without the part for the time before campus.
ItChecklist readItChecklist(LiveReply reply) {
  final article = uctPage(reply.html());
  var before = const <List<LiveSpan>>[], onCampus = const <List<LiveSpan>>[];
  var heading = '';
  for (final element in article.querySelectorAll('h2, h3, h4, h5, h6, table')) {
    if (element.localName != 'table') {
      heading = plain(element).toLowerCase();
      continue;
    }
    final items = [
      for (final row in element.querySelectorAll('tr'))
        if (row.children.lastOrNull case final cell?)
          for (final section in sections(cell, reply.address))
            for (final block in section.blocks.whereType<LiveText>())
              block.spans,
    ];
    if (heading.startsWith('before you arrive')) before = items;
    if (heading.startsWith('when you get to campus')) onCampus = items;
  }
  if (before.isEmpty) throw const FormatException('Nothing before campus');
  return ItChecklist(before: before, onCampus: onCampus);
}
