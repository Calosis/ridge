import 'package:flutter/foundation.dart';

import '../live/live.dart';

/// An office: how to reach it, when, and where it is.
@immutable
class GuideContact {
  const GuideContact({
    this.name = '',
    this.phones = const [],
    this.emails = const [],
    this.hours = const [],
    this.place = const [],
  });

  /// Empty when the page does not name it.
  final String name;
  final List<GuidePhone> phones;
  final List<GuideEmail> emails;

  /// As the page writes them, a line each.
  final List<String> hours;
  final List<String> place;
}

@immutable
class GuidePhone {
  const GuidePhone(this.label, this.link);

  /// As it is dialled in South Africa: "021 650 3312/3".
  final String label;

  /// Dials the first of several numbers.
  final Uri link;
}

@immutable
class GuideEmail {
  const GuideEmail(this.address, {this.label = ''});

  final String address;

  /// Who or what it is for, when the page says so.
  final String label;

  Uri get link => Uri(scheme: 'mailto', path: address);
}

/// "+27 (0)21 650 3312/3" and "021 650 5227/4720": a number, and the endings
/// of others in the same office.
final _number = RegExp(
  r'(?:\+27\s*(?:\(0\))?\s*|\b0)(\d{2})[\s-]*(\d{3})[\s-]*(\d{4})((?:/\d{1,4})*)(?!\d)',
);

/// Not "username@wf.uct.ac.za", which shows how to write a login.
final _mail = RegExp(r'\b(?!username@)[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b');

GuidePhone _phone(Match match) => GuidePhone(
  '0${match[1]} ${match[2]} ${match[3]}${match[4]}',
  Uri(scheme: 'tel', path: '+27${match[1]}${match[2]}${match[3]}'),
);

/// Turns phone numbers and e-mail addresses in running text into links.
List<LiveSpan> withContactLinks(List<LiveSpan> spans) => [
  for (final span in spans)
    if (span.link == null) ..._linked(span) else span,
];

Iterable<LiveSpan> _linked(LiveSpan span) sync* {
  final text = span.text;
  final found = [
    for (final match in _number.allMatches(text)) (match, _phone(match).link),
    for (final match in _mail.allMatches(text))
      (match, Uri(scheme: 'mailto', path: match[0])),
  ]..sort((a, b) => a.$1.start.compareTo(b.$1.start));
  var at = 0;
  for (final (match, link) in found) {
    if (match.start < at ||
        _faxBefore.hasMatch(text.substring(0, match.start))) {
      continue;
    }
    if (match.start > at) {
      yield LiveSpan(text.substring(at, match.start), strong: span.strong);
    }
    yield LiveSpan(match[0]!, link: link, strong: span.strong);
    at = match.end;
  }
  if (at < text.length) {
    yield LiveSpan(text.substring(at), strong: span.strong);
  }
}

/// What the lines after a label are about.
enum _Topic { any, hours, place, post }

final _labels = <RegExp, _Topic>{
  RegExp(
    r'^(contact( us| details)?|location & contact details|enquiries|'
    r'tel(ephone)?|e-?mail( us)?|phone)$',
  ): _Topic.any,
  RegExp(r'^((open|opening|office) (hours|times)|hours|open)$'): _Topic.hours,
  RegExp(r'^(find us|location|(physical )?address)$'): _Topic.place,
  RegExp(r'^postal address$'): _Topic.post,
};

_Topic? _label(String text) {
  final label = text.toLowerCase().replaceFirst(RegExp(r'\s*:$'), '').trim();
  return _labels.entries
      .where((entry) => entry.key.hasMatch(label))
      .firstOrNull
      ?.value;
}

/// "08:30", "15h30" and "8.30 a.m.", but not "Room 4.18".
final _hours = RegExp(
  r'\b\d{1,2}\s*[:h]\s*\d{2}\b|\b\d{1,2}(\.\d{2})?\s*[ap]\.?m\b|'
  r'^(open|hours)\s*:',
  caseSensitive: false,
);
final _place = RegExp(
  r'\b(room|level|floor|building|campus|road|avenue|street|plaza)\b',
  caseSensitive: false,
);
final _office = RegExp(
  r'\b(office|services?|centre|desk|unit)$',
  caseSensitive: false,
);
final _fax = RegExp(r'^fax\b', caseSensitive: false);
final _faxBefore = RegExp(r'\bfax\s*:?\s*$', caseSensitive: false);

class _Draft {
  _Draft(this.name);

  String name;
  final phones = <GuidePhone>[];
  final emails = <GuideEmail>[];
  final hours = <String>[];
  final place = <String>[];
}

/// The offices in [sections], in the order of the page. Only those a student
/// can phone or write to, or walk to within stated hours.
List<GuideContact> guideContacts(List<LiveSection> sections) {
  final reader = _ContactReader();
  for (final section in sections) {
    reader.heading(section.heading);
    section.blocks.forEach(reader.block);
  }
  return [
    for (final office in reader.offices)
      if (office.phones.isNotEmpty ||
          office.emails.isNotEmpty ||
          (office.hours.isNotEmpty && office.place.isNotEmpty))
        GuideContact(
          name: office.name,
          phones: office.phones,
          emails: office.emails,
          hours: office.hours,
          place: office.place,
        ),
  ];
}

class _ContactReader {
  final offices = <_Draft>[];
  _Draft? _current;

  /// Set by the heading, and by a label for the rest of its paragraph.
  var _section = _Topic.any;
  var _topic = _Topic.any;

  _Draft get _here => _current ?? _start('');

  _Draft _start(String name) {
    final office = _Draft(name);
    offices.add(office);
    return _current = office;
  }

  void heading(String heading) {
    if (heading.isEmpty) return;
    final label = _label(heading);
    _section = label ?? _Topic.any;
    if (label == null) {
      // A question is about the office, not its name.
      _start(heading.endsWith('?') ? '' : heading);
    } else if (label == _Topic.any) {
      // "Find us" goes on about the same office, "Contact us" does not.
      _current = null;
    }
  }

  void block(LiveBlock block) {
    switch (block) {
      // A warning mentions offices, it does not list them.
      case LiveText(notice: true):
        break;
      case LiveText(:final spans):
        _topic = _section;
        _linesOf(spans).forEach(_line);
      case LiveList(:final items):
        for (final item in items) {
          _topic = _section;
          _linesOf(item.spans).forEach(_line);
          if (item.nested case final nested?) this.block(nested);
        }
      case LiveTable():
        break;
    }
  }

  void _line(List<LiveSpan> spans) {
    final text = tidy(spans.map((span) => span.text).join());
    // In brackets: which square of a printed map it is on.
    if (text.isEmpty || text.startsWith('(') || _fax.hasMatch(text)) return;
    if (_label(text) case final label?) {
      _topic = label;
      return;
    }

    // A name in bold starts the next office, also on the line of its number.
    final name = tidy(
      spans
          .takeWhile((span) => span.strong && span.link == null)
          .map((span) => span.text)
          .join(),
    ).replaceFirst(RegExp(r'\s*:$'), '');
    if (name.length > 2 && _label(name) == null && !_hours.hasMatch(name)) {
      _topic = _section;
      if (_current case final office? when office.name.isEmpty) {
        // Its address was printed above the name.
        office.name = name;
      } else {
        _start(name);
      }
      if (name.length >= text.length - 1) return;
    }
    if (_topic == _Topic.post) return;

    if (_reach(spans, text)) return;
    if (_topic == _Topic.hours ||
        _topic != _Topic.place && _hours.hasMatch(text)) {
      _here.hours.add(text);
    } else if (_topic == _Topic.place || _place.hasMatch(text)) {
      final office = _here;
      if (office.name.isEmpty &&
          office.place.isEmpty &&
          _office.hasMatch(text)) {
        office.name = text;
      } else {
        office.place.add(text);
      }
    }
  }

  /// Takes the numbers and addresses on a line. False when there are none.
  bool _reach(List<LiveSpan> spans, String text) {
    final phones = _number.allMatches(text).map(_phone).toList();
    final mails = [
      for (final span in withContactLinks(spans))
        if (span.link case final link? when link.scheme == 'mailto')
          (address: link.path, label: tidy(span.text)),
    ];
    if (phones.isEmpty && mails.isEmpty) return false;

    final office = _here;
    office.phones.addAll(phones);
    for (final (:address, :label) in mails) {
      if (office.emails.any((mail) => mail.address == address)) continue;
      final says = _mail.hasMatch(label) || _label(label) != null ? '' : label;
      if (office.name.isEmpty && _office.hasMatch(says)) {
        office.name = says;
        office.emails.add(GuideEmail(address));
      } else {
        office.emails.add(GuideEmail(address, label: says));
      }
    }
    return true;
  }
}

/// [spans] cut at line breaks.
Iterable<List<LiveSpan>> _linesOf(List<LiveSpan> spans) sync* {
  var line = <LiveSpan>[];
  for (final span in spans) {
    for (final (index, part) in span.text.split('\n').indexed) {
      if (index > 0) {
        yield line;
        line = [];
      }
      if (part.trim().isNotEmpty) {
        line.add(LiveSpan(part, link: span.link, strong: span.strong));
      }
    }
  }
  yield line;
}
