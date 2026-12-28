import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;

import '../campus_info/published_text.dart';
import '../freshness.dart';
import '../live/live.dart';
import 'exam_rules.dart';

/// What UCT says about when its exam timetables come out: the notice on its
/// exam site, and the weeks its exam policy manual names. Neither page knows
/// who is asking.

/// The kinds of exam season. Everybody who takes exams writes in the first two.
enum ExamCycle {
  midYear,
  yearEnd,

  /// Supplementary and deferred exams, for those who were granted one. UCT has
  /// moved these about: 2027 has a week in January, June and November.
  supplementary,
}

/// Which version of the timetable is out, in UCT's words.
enum ExamStage {
  /// Dates can still change. UCT asks students not to book travel yet.
  provisional,

  /// "Final" is UCT's own word for it.
  finalVersion,

  /// Published, without UCT saying which of the two it is.
  published,
}

/// The first page of UCT's exam site. The notice is empty for part of the year,
/// and that is an answer as well.
@immutable
class ExamNotice {
  const ExamNotice({
    this.cycle,
    this.year,
    this.first,
    this.last,
    this.stage,
    this.finalOn,
    this.quote = '',
  });

  /// What the notice is about. Null when the page does not make that certain,
  /// and then nothing else is taken from it but the [quote].
  final ExamCycle? cycle;
  final int? year;

  /// The exam period, when the notice names it.
  final DateTime? first;
  final DateTime? last;

  final ExamStage? stage;

  /// The day the notice names for the final timetable.
  final DateTime? finalOn;

  /// UCT's sentence about the timetable, to show when Ridge cannot tell for
  /// certain what it means. Otherwise empty.
  final String quote;
}

const examNoticeSource = LiveSource<ExamNotice>(
  id: 'exams.notice',
  page: OfficialPage.examSite,
  parse: parseExamNotice,
  freshFor: Duration(hours: 3),
  // It says what is out and names days ahead.
  goodFor: GoodFor.days,
);

/// Unpacked the manual is 4.7 MB, of which Ridge keeps a few pages: the weeks in
/// which timetables come out, and the rules for the day of an exam.
const examManualSource = LiveSource<ExamManual>(
  id: 'exams.manual',
  page: OfficialPage.examPolicy,
  keepOnly: keepExamManual,
  parse: parseExamManual,
  maxBytes: 8000000,
  timeout: Duration(seconds: 45),
  freshFor: Duration(days: 28),
  // It has stayed the same for years at a time. An estimate says "usually"
  // however old it is.
  goodFor: Duration(days: 180),
);

/// For the check that goes over every source Ridge reads.
const examSources = <LiveSource<Object>>[examNoticeSource, examManualSource];

const _month =
    '(January|February|March|April|May|June|July|August|September|October'
    '|November|December)';
const _day = r'(\d{1,2})(?:st|nd|rd|th)?(?: of)?';
const _isOut = r'(?:is now|has now been|has been|is) (?:now )?';
const _published = '(?:published|available|released)';

/// "published by 25 April 2024", "available from 25 September 2025", "has been
/// released on 30 April 2026".
final _finalOn = RegExp(
  'final timetable (?:will be|has been|is|to be) $_published '
  '(?:by|from|on) (?:the )?(?:[a-z]+day,? )?$_day $_month (20\\d\\d)',
  caseSensitive: false,
);

final _finalOut = RegExp(
  'final timetable\\b(?: for [^.]{1,80}?)? $_isOut$_published'
  '|published the final timetable',
  caseSensitive: false,
);

final _provisionalOut = RegExp(
  'provisional timetable\\b(?: for [^.]{1,80}?)? $_isOut$_published',
  caseSensitive: false,
);

final _someOut = RegExp(
  '^the timetable $_isOut$_published',
  caseSensitive: false,
);

/// What makes a sentence one about later.
final _notYet = RegExp(
  r'\b(?:will|until|once|when|after|before|if|not)\b',
  caseSensitive: false,
);

/// "from 11 to 15 January 2027", "28 May - 15 June 2026", "23 May 2024 -
/// 12 June 2024".
final _period = RegExp(
  '$_day(?: $_month)?(?: 20\\d\\d)? ?(?:to|-|–|—) ?$_day $_month 20\\d\\d',
  caseSensitive: false,
);

/// Reads the notice of UCT's exam site.
///
/// Throws a [FormatException] when this is not that page.
ExamNotice parseExamNotice(LiveReply reply) {
  // The whole page is one form, which `LiveReply.html` takes out.
  final page = html_parser.parse(reply.text);
  final choice = page
      .querySelectorAll('select')
      .where((element) => element.id.endsWith('ddlAcadPeriod'))
      .firstOrNull;
  if (choice == null) {
    throw const FormatException('Not the first page of UCT’s exam site');
  }
  final notices = [
    for (final element in page.querySelectorAll('span'))
      if (RegExp(r'lblNotice\d$').hasMatch(element.id))
        if (tidy(element.text) case final text when text.isNotEmpty) text,
  ];
  final sentences = [
    for (final notice in notices)
      ...notice.split(RegExp(r'(?<=[.!?])\s+(?=[A-Z])')),
  ];
  final quote =
      sentences
          .where((line) => line.toLowerCase().contains('timetable'))
          .firstOrNull ??
      '';
  final doubt = ExamNotice(quote: quote);

  final about = examCycleOf(
    choice
        .querySelectorAll('option')
        .where((option) => option.attributes.containsKey('selected'))
        .firstOrNull
        ?.text,
  );
  final text = notices.join(' ');
  final named = _cyclesNamed(text);
  // A notice can be left over from the exams before.
  if (about == null || named.isNotEmpty && !named.contains(about.cycle)) {
    return doubt;
  }

  final (:cycle, :year) = about;
  final period = sentences
      .where((line) => RegExp('scheduled|planned').hasMatch(line))
      .map((line) => _period.firstMatch(line)?[0])
      .nonNulls
      .map((range) => dateRange(range.replaceAll(_ordinal, '')))
      .nonNulls
      .where((range) => _belongs(range.first, cycle, year))
      .firstOrNull;

  DateTime? finalOn;
  if (_finalOn.firstMatch(text) case final match?) {
    finalOn = dayOf(
      int.parse(match[3]!),
      monthNumber(match[2]!)!,
      int.parse(match[1]!),
    );
    final starts = period?.first ?? _begun(cycle, year);
    // The day of an exam, or a slip, is no day for a timetable.
    if (finalOn == null ||
        !finalOn.isBefore(starts) ||
        starts.difference(finalOn).inDays > 120) {
      return doubt;
    }
  }

  ExamStage? stage;
  for (final line in sentences) {
    bool says(RegExp words) {
      final match = words.firstMatch(line);
      return match != null &&
          !_notYet.hasMatch(line.substring(0, match.start)) &&
          // With a day behind it, the day decides: see [finalOn].
          !RegExp(r'^ (?:by|from|on)\b').hasMatch(line.substring(match.end));
    }

    // "Final provisional timetable" was UCT's name for a third version.
    if (says(_provisionalOut)) {
      stage ??= ExamStage.provisional;
    } else if (says(_finalOut)) {
      stage = ExamStage.finalVersion;
    } else if (says(_someOut)) {
      stage ??= ExamStage.published;
    }
  }

  return ExamNotice(
    cycle: cycle,
    year: year,
    first: period?.first,
    last: period?.last,
    stage: stage,
    finalOn: finalOn,
    quote: stage == null && finalOn == null ? quote : '',
  );
}

final _ordinal = RegExp(
  r'(?<=\d)(?:st|nd|rd|th)\b| of\b',
  caseSensitive: false,
);

/// "2027 Supplementary and Deferred exams", as the site names its choices.
({ExamCycle cycle, int year})? examCycleOf(String? choice) {
  final words = tidy(choice ?? '').toLowerCase();
  final year = int.tryParse(RegExp(r'^20\d\d').firstMatch(words)?[0] ?? '');
  final cycle = words.contains('special')
      ? null
      : words.contains('supp')
      ? ExamCycle.supplementary
      : words.contains('mid-year')
      ? ExamCycle.midYear
      : words.contains('year-end')
      ? ExamCycle.yearEnd
      : null;
  return year == null || cycle == null ? null : (cycle: cycle, year: year);
}

Set<ExamCycle> _cyclesNamed(String text) {
  bool says(String words) =>
      RegExp('\\b$words\\b', caseSensitive: false).hasMatch(text);
  return {
    if (says('mid-year')) ExamCycle.midYear,
    if (says('year-end')) ExamCycle.yearEnd,
    // Not "deferred": any notice may say who can apply for that.
    if (says('supplementary')) ExamCycle.supplementary,
  };
}

/// Whether exams of [cycle] could begin on [day], to check a page against.
/// Nothing here is ever shown.
bool _belongs(DateTime day, ExamCycle cycle, int year) =>
    day.year == year &&
    switch (cycle) {
      ExamCycle.midYear => day.month == 5 || day.month == 6,
      ExamCycle.yearEnd => day.month >= 10,
      ExamCycle.supplementary => true,
    };

/// A day by which exams of [cycle] have begun, when the notice names none.
DateTime _begun(ExamCycle cycle, int year) => switch (cycle) {
  ExamCycle.midYear => DateTime.utc(year, 6, 15),
  ExamCycle.yearEnd => DateTime.utc(year, 11, 20),
  ExamCycle.supplementary => DateTime.utc(year, 12, 31),
};

/// "3rd week in September".
@immutable
class MonthWeek {
  const MonthWeek(this.month, this.week);

  final int month;

  /// 1 to 4, or 5 for the last one of the month.
  final int week;

  DateTime firstIn(int year) => week == 5
      ? DateTime.utc(year, month + 1, 0).subtract(const Duration(days: 6))
      : DateTime.utc(year, month, week * 7 - 6);

  DateTime lastIn(int year) => firstIn(year).add(const Duration(days: 6));

  @override
  bool operator ==(Object other) =>
      other is MonthWeek && other.month == month && other.week == week;

  @override
  int get hashCode => Object.hash(month, week);

  @override
  String toString() => 'week $week of month $month';
}

/// The weeks in which UCT means to publish its timetables, by its exam policy
/// manual. The manual names none for supplementary and deferred exams.
@immutable
class ExamWeeks {
  const ExamWeeks({required this.finals, this.provisional = const {}});

  final Map<ExamCycle, MonthWeek> finals;

  /// The first provisional timetable.
  final Map<ExamCycle, MonthWeek> provisional;
}

/// What Ridge takes from UCT's exam policy manual. One of them can be missing.
@immutable
class ExamManual {
  const ExamManual({this.weeks, this.rules});

  final ExamWeeks? weeks;
  final ExamRules? rules;
}

bool _isKept(String title) {
  final words = title.toLowerCase();
  return words.contains(_weeksTitle) ||
      words.contains('identification at examinations') ||
      words.contains('electronic devices: use') ||
      words.contains('formula sheets and other') ||
      // There are others for online exams, which have rules of their own.
      words.contains('instructions to principal invigilators') &&
          !words.contains('online');
}

const _weeksTitle = 'by which timetable';

/// The sections of the manual that Ridge reads, as lines of text. The title of
/// each stands behind a "# ".
///
/// Throws a [FormatException] when it has none of them.
Uint8List keepExamManual(Uint8List page) {
  final source = decodeText(page);
  final headings = RegExp('<h([1-6])[ >]').allMatches(source).toList();
  final lines = <String>[];
  for (final (i, heading) in headings.indexed) {
    final end = source.indexOf('</h${heading[1]}>', heading.start);
    if (end < 0) break;
    final title = _wordText(source.substring(heading.start, end));
    if (!_isKept(title)) continue;

    final next = headings
        .skip(i + 1)
        .where((other) => other[1]!.compareTo(heading[1]!) <= 0)
        .firstOrNull;
    final section = source.substring(end, next?.start ?? source.length);
    lines
      ..add('# $title')
      ..addAll(
        [for (final part in section.split('</p>')) _wordText(part)]
            .where((line) => line.isNotEmpty),
      );
  }
  if (lines.isEmpty) {
    throw const FormatException('Not the exam policy manual');
  }
  return utf8.encode(lines.join('\n'));
}

/// Text of a page that Word wrote, which keeps its index entries in comments.
String _wordText(String markup) => tidy(
  html_parser
          .parseFragment(
            markup.replaceAll(RegExp('<!--.*?-->', dotAll: true), ''),
          )
          .text ??
      '',
);

final _week = RegExp(
  '(1st|2nd|3rd|4th|first|second|third|fourth|last) week (?:in|of) $_month '
  '(.*timetable)',
  caseSensitive: false,
);

/// Reads what [keepExamManual] kept.
///
/// Throws a [FormatException] when Ridge understands nothing of it.
ExamManual parseExamManual(LiveReply reply) {
  final weeks = <String>[], rules = <String>[];
  var section = rules;
  for (final line in const LineSplitter().convert(reply.text)) {
    if (line.startsWith('# ')) {
      section = line.toLowerCase().contains(_weeksTitle) ? weeks : rules;
    } else {
      section.add(line);
    }
  }
  final manual = ExamManual(
    weeks: _readWeeks(weeks),
    rules: switch (readExamRules(rules)) {
      final read when !read.isEmpty => read,
      _ => null,
    },
  );
  if (manual.weeks == null && manual.rules == null) {
    throw const FormatException('Nothing Ridge knows in the exam manual');
  }
  return manual;
}

/// Null when they do not name a week for both semesters.
ExamWeeks? _readWeeks(List<String> lines) {
  final finals = <ExamCycle, MonthWeek>{};
  final provisional = <ExamCycle, MonthWeek>{};
  ExamCycle? cycle;
  for (final line in lines) {
    final words = line.toLowerCase();
    if (_week.firstMatch(line) case final match?) {
      if (cycle == null) continue;
      final week = MonthWeek(monthNumber(match[2]!)!, switch (match[1]!
          .toLowerCase()) {
        '1st' || 'first' => 1,
        '2nd' || 'second' => 2,
        '3rd' || 'third' => 3,
        '4th' || 'fourth' => 4,
        _ => 5,
      });
      final version = match[3]!.toLowerCase();
      if (version.contains('provisional')) {
        provisional.putIfAbsent(cycle, () => week);
      } else if (version.contains('final')) {
        finals[cycle] = week;
      }
    } else if (words.endsWith('examinations')) {
      cycle = words.startsWith('june')
          ? ExamCycle.midYear
          : words.startsWith('october') || words.startsWith('november')
          ? ExamCycle.yearEnd
          : null;
    }
  }
  if (!finals.containsKey(ExamCycle.midYear) ||
      !finals.containsKey(ExamCycle.yearEnd)) {
    return null;
  }
  return ExamWeeks(finals: finals, provisional: provisional);
}
