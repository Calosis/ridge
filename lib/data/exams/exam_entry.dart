import 'package:flutter/foundation.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../campus_info/published_text.dart' show oneLine;

/// What UCT asks a student to declare before it shows their exams, in its own
/// words: "I have read and understand the rules in the Exams policy manual".
///
/// Only the student can say that. Ridge asks once, and repeats the answer for
/// as long as UCT's words stay the same.
@immutable
class ExamAgreement {
  const ExamAgreement(this.sentence, {this.rules});

  final String sentence;

  /// The document it speaks of, when the sentence links to it.
  final Uri? rules;
}

/// UCT's page in front of the list: the student's number, one box to tick and a
/// button to go on.
@immutable
class ExamEntry {
  const ExamEntry._({
    required this.agreement,
    required this.action,
    required this._fields,
    required this._box,
    required this._go,
    required this._ticksFirst,
    required this.isTicked,
  });

  final ExamAgreement agreement;

  /// Where the form is sent.
  final Uri action;
  final Map<String, String> _fields;
  final MapEntry<String, String> _box;
  final MapEntry<String, String> _go;

  /// The button only works after UCT has been told about the tick.
  final bool _ticksFirst;

  /// The box came back ticked, so UCT has heard the answer.
  final bool isTicked;

  /// The form with the box ticked. Send it only for a student who agreed to
  /// [agreement].
  Map<String, String> get agreed => {
    ..._fields,
    _box.key: _box.value,
    if (_ticksFirst) '__EVENTTARGET': _box.key else _go.key: _go.value,
  };

  /// Null when [source] is any other page. [address] is where it came from.
  ///
  /// It has to be exactly one form with one box and one way on. Whatever looks
  /// different is a page that nobody at Ridge has seen, and not to be answered.
  static ExamEntry? read(String source, Uri address) {
    final page = html.parse(source);
    final boxes = page.querySelectorAll('input[type=checkbox]');
    final box = boxes.length == 1 ? boxes.single : null;
    final boxName = box?.attributes['name'] ?? '';
    final form = _parentForm(box);
    if (box == null || boxName.isEmpty || form == null) return null;
    if (form.querySelector('input[type=password]') != null) return null;
    if ((form.attributes['method'] ?? '').toLowerCase() != 'post') return null;

    final words = _wordsOf(box, page);
    if (words == null) return null;

    final ways = [
      for (final control in form.querySelectorAll('input, button, a'))
        if (_wayOn(control) case final way?) (control: control, field: way),
    ];
    if (ways.length != 1) return null;

    return ExamEntry._(
      agreement: ExamAgreement(
        oneLine(words.text),
        rules: switch (words.querySelector('a[href]')?.attributes['href']) {
          final href? => _link(address, href),
          _ => null,
        },
      ),
      action: address.resolve(form.attributes['action'] ?? ''),
      fields: _fieldsOf(form),
      box: MapEntry(boxName, box.attributes['value'] ?? 'on'),
      go: ways.single.field,
      ticksFirst:
          ways.single.control.attributes.containsKey('disabled') &&
          !box.attributes.containsKey('checked') &&
          (box.attributes['onclick'] ?? '').contains('__doPostBack'),
      isTicked: box.attributes.containsKey('checked'),
    );
  }

  static Element? _parentForm(Element? element) {
    var parent = element?.parent;
    while (parent != null && parent.localName != 'form') {
      parent = parent.parent;
    }
    return parent;
  }

  /// The label of the box, or else the text that stands around it.
  static Element? _wordsOf(Element box, Document page) {
    bool speaks(Element? element) => (element?.text ?? '').trim().length >= 10;

    final id = box.id;
    for (final label in page.querySelectorAll('label')) {
      if (label.contains(box) ||
          id.isNotEmpty && label.attributes['for'] == id) {
        if (speaks(label)) return label;
      }
    }
    var around = box.parent;
    while (around != null && around.localName != 'form') {
      if (speaks(around)) {
        // More than the sentence, so nobody can say what is being declared.
        return around.querySelector('input:not([type=checkbox]), select') ==
                null
            ? around
            : null;
      }
      around = around.parent;
    }
    return null;
  }

  /// What pressing [control] sends, when it is the way on.
  static MapEntry<String, String>? _wayOn(Element control) {
    final type = control.attributes['type']?.toLowerCase();
    final label = switch (control.localName) {
      'input' when type == 'submit' || type == 'button' =>
        control.attributes['value'] ?? '',
      'button' || 'a' => control.text,
      _ => '',
    };
    if (oneLine(label).toLowerCase() != 'continue') return null;

    final script =
        '${control.attributes['href'] ?? ''} '
        '${control.attributes['onclick'] ?? ''}';
    if (RegExp(r"__doPostBack\('([^']+)'").firstMatch(script)?[1]
        case final target?) {
      return MapEntry('__EVENTTARGET', target);
    }
    final name = control.attributes['name'] ?? '';
    return control.localName == 'a' || name.isEmpty
        ? null
        : MapEntry(name, control.attributes['value'] ?? '');
  }

  /// What a browser would send, except for the box and the buttons.
  static Map<String, String> _fieldsOf(Element form) {
    final fields = <String, String>{};
    for (final field in form.querySelectorAll('input, select, textarea')) {
      final name = field.attributes['name'] ?? '';
      if (name.isEmpty || field.attributes.containsKey('disabled')) continue;

      switch (field.localName) {
        case 'select':
          final options = field.querySelectorAll('option');
          final chosen =
              options
                  .where((option) => option.attributes.containsKey('selected'))
                  .firstOrNull ??
              options.firstOrNull;
          if (chosen == null) continue;
          fields[name] = chosen.attributes['value'] ?? chosen.text;
        case 'textarea':
          fields[name] = field.text;
        default:
          final type = field.attributes['type']?.toLowerCase() ?? 'text';
          final sent = switch (type) {
            'submit' ||
            'button' ||
            'image' ||
            'reset' ||
            'file' ||
            'checkbox' => false,
            'radio' => field.attributes.containsKey('checked'),
            _ => true,
          };
          if (sent) fields[name] = field.attributes['value'] ?? '';
      }
    }
    return fields;
  }

  static Uri? _link(Uri page, String href) {
    try {
      final link = page.resolve(href);
      return link.scheme == 'https' ? link : null;
    } on FormatException {
      return null;
    }
  }
}
