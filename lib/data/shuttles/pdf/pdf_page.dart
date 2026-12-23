import 'dart:math' as math;
import 'dart:typed_data';

import 'pdf_file.dart';

/// One character where it stands on the page as a student sees it: x to the
/// right and y down, both in points from the top left corner. [y] is the line
/// it stands on.
class PdfGlyph {
  const PdfGlyph({
    required this.text,
    required this.left,
    required this.right,
    required this.y,
    required this.size,
    required this.color,
  });

  final String text;
  final double left;
  final double right;
  final double y;
  final double size;

  /// Red, green and blue from 0 to 1.
  final PdfColor color;

  double get middle => (left + right) / 2;

  bool get isSpace => text.trim().isEmpty;
}

typedef PdfColor = (double, double, double);

typedef PdfBox = ({double left, double top, double right, double bottom});

/// The text and the lines of a page that shows nothing else.
///
/// Whatever a student would see differently than Ridge reads it, such as
/// hidden, covered or crossed out text, and whatever Ridge cannot read, such as
/// a picture, is a reason to refuse the page.
class PdfPage {
  const PdfPage({
    required this.width,
    required this.height,
    required this.glyphs,
    required this.uprights,
  });

  final double width;
  final double height;
  final List<PdfGlyph> glyphs;

  /// Vertical lines, also those drawn as thin boxes.
  final List<PdfBox> uprights;

  static PdfPage read(
    Uint8List bytes, [
    PdfLimits limits = const PdfLimits(),
  ]) => _Reader(PdfFile(bytes, limits)).read();
}

/// `[a b c d e f]` as PDF has it.
class _Matrix {
  const _Matrix(this.a, this.b, this.c, this.d, this.e, this.f);

  static const same = _Matrix(1, 0, 0, 1, 0, 0);

  final double a, b, c, d, e, f;

  /// This one first, then [next].
  _Matrix then(_Matrix next) => _Matrix(
    a * next.a + b * next.c,
    a * next.b + b * next.d,
    c * next.a + d * next.c,
    c * next.b + d * next.d,
    e * next.a + f * next.c + next.e,
    e * next.b + f * next.d + next.f,
  );

  (double, double) at(double x, double y) =>
      (a * x + c * y + e, b * x + d * y + f);
}

class _State {
  _Matrix place = _Matrix.same;
  PdfColor fill = _black, stroke = _black;

  /// Whether [fill] is a colour, and not a pattern.
  bool plain = true;
  double line = 1;
  PdfBox? clip;
  bool oddClip = false;
  _Font? font;
  double size = 0, chars = 0, words = 0, across = 1, leading = 0, rise = 0;
  int mode = 0;

  static const _black = (0.0, 0.0, 0.0);

  _State copy() => _State()
    ..place = place
    ..fill = fill
    ..stroke = stroke
    ..plain = plain
    ..line = line
    ..clip = clip
    ..oddClip = oddClip
    ..font = font
    ..size = size
    ..chars = chars
    ..words = words
    ..across = across
    ..leading = leading
    ..rise = rise
    ..mode = mode;
}

/// A painted area, and how many characters were there before it.
typedef _Area = ({PdfBox box, PdfColor? color, int after});

class _Reader {
  _Reader(this.file);

  final PdfFile file;
  final glyphs = <PdfGlyph>[];
  final uprights = <PdfBox>[];
  final levels = <PdfBox>[];
  final areas = <_Area>[];
  final fonts = <String, _Font>{};
  late final PdfDict resources;
  late final double width, height;

  var state = _State();
  final saved = <_State>[];

  /// The corners of each piece of the path, and whether all its sides are
  /// straight.
  var path = <List<(double, double)>>[];
  bool curved = false, clipping = false;
  _Matrix? line, text;

  /// A border is this thin, in points.
  static const _thin = 3.0;

  /// UCT's timetables have up to 600 characters.
  static const _most = 12000;

  PdfPage read() {
    final page = file.page;
    resources = file.dict(page['Resources']) ?? const {};
    if (file.list(page['Annots'])?.isNotEmpty ?? false) {
      refuse('notes on top of the page');
    }
    state.place = _paper(page);

    final scan = PdfScanner(_contents(page), file.budget);
    final values = <Object?>[];
    while (true) {
      final value = scan.next();
      if (identical(value, PdfScanner.end)) break;
      if (value is PdfWord) {
        _do(value.text, values);
        values.clear();
      } else {
        values.add(value);
        if (values.length > 64) refuse('damaged page');
      }
    }
    if (saved.isNotEmpty || text != null || values.isNotEmpty) {
      refuse('a page that is cut off');
    }
    if (glyphs.every((glyph) => glyph.isSpace)) refuse('no text');
    _look();
    return PdfPage(
      width: width,
      height: height,
      glyphs: glyphs,
      uprights: uprights,
    );
  }

  /// From the page's own space to what a student sees: turned as the file says,
  /// from the top left corner.
  _Matrix _paper(PdfDict page) {
    final box = file.list(page['CropBox'] ?? page['MediaBox']);
    final corners = [for (final value in box ?? const []) file.number(value)];
    if (corners.length != 4 || corners.contains(null)) refuse('no paper size');
    final unit = page.containsKey('UserUnit') ? file.get(page['UserUnit']) : 1;
    if (unit != 1) refuse('an unusual scale');
    final left = math.min(corners[0]!, corners[2]!);
    final right = math.max(corners[0]!, corners[2]!);
    final bottom = math.min(corners[1]!, corners[3]!);
    final top = math.max(corners[1]!, corners[3]!);
    if (right - left < 100 || top - bottom < 100 || right - left > 6000) {
      refuse('no paper size');
    }
    final turn = file.get(page['Rotate']) ?? 0;
    if (turn is! int || turn % 90 != 0) refuse('no paper size');
    final sideways = turn % 180 != 0;
    width = sideways ? top - bottom : right - left;
    height = sideways ? right - left : top - bottom;
    return switch (turn % 360) {
      0 => _Matrix(1, 0, 0, -1, -left, top),
      90 => _Matrix(0, 1, 1, 0, -bottom, -left),
      180 => _Matrix(-1, 0, 0, 1, right, -bottom),
      _ => _Matrix(0, -1, -1, 0, top, right),
    };
  }

  Uint8List _contents(PdfDict page) {
    final said = file.get(page['Contents']);
    final out = BytesBuilder();
    for (final part in said is List<Object?> ? said : [said]) {
      final stream = file.get(part);
      if (stream is! PdfStream) refuse('an empty page');
      out
        ..add(file.unpack(stream))
        ..addByte(0x0a);
    }
    return out.takeBytes();
  }

  void _do(String operator, List<Object?> values) {
    double number(int index) => switch (values.elementAtOrNull(index)) {
      final num value => value.toDouble(),
      _ => refuse('damaged page: $operator'),
    };
    _Matrix matrix() => _Matrix(
      number(0),
      number(1),
      number(2),
      number(3),
      number(4),
      number(5),
    );
    (double, double) point(int index) =>
        state.place.at(number(index), number(index + 1));

    switch (operator) {
      case 'q':
        if (saved.length > 64) refuse('nested too deeply');
        saved.add(state.copy());
      case 'Q':
        if (saved.isEmpty) refuse('damaged page');
        state = saved.removeLast();
      case 'cm':
        state.place = matrix().then(state.place);
      case 'w':
        state.line = number(0);
      case 'J' || 'j' || 'M' || 'd' || 'ri' || 'i':
        break;
      case 'gs':
        _settings(values);

      // Paths.
      case 'm':
        path.add([point(0)]);
      case 'l':
        _path.add(point(0));
      case 'c':
        _curve(point(4));
      case 'v' || 'y':
        _curve(point(2));
      case 'h':
        break;
      case 're':
        final x = number(0), y = number(1), w = number(2), h = number(3);
        path.add([
          for (final (x, y) in [(x, y), (x + w, y), (x + w, y + h), (x, y + h)])
            state.place.at(x, y),
        ]);
      case 'W' || 'W*':
        clipping = true;
      case 'n':
        _done();
      case 'f' || 'F' || 'f*':
        _fill();
        _done();
      case 'S' || 's':
        _stroke(closed: operator == 's');
        _done();
      case 'B' || 'B*' || 'b' || 'b*':
        _fill();
        _stroke(closed: operator.startsWith('b'));
        _done();

      // Colours.
      case 'g' || 'rg' || 'k' || 'sc' || 'scn':
        final color = _color(values);
        state
          ..plain = color != null
          ..fill = color ?? state.fill;
      case 'G' || 'RG' || 'K' || 'SC' || 'SCN':
        state.stroke = _color(values) ?? state.stroke;
      case 'cs':
        state
          ..plain = true
          ..fill = _State._black;
      case 'CS':
        state.stroke = _State._black;

      // Text.
      case 'BT':
        if (text != null) refuse('damaged page');
        text = line = _Matrix.same;
      case 'ET':
        text = line = null;
      case 'Tc':
        state.chars = number(0);
      case 'Tw':
        state.words = number(0);
      case 'Tz':
        state.across = number(0) / 100;
      case 'TL':
        state.leading = number(0);
      case 'Ts':
        state.rise = number(0);
      case 'Tr':
        state.mode = number(0).toInt();
      case 'Tf':
        state
          ..font = _font(values.firstOrNull)
          ..size = number(1);
      case 'Td':
        _move(number(0), number(1));
      case 'TD':
        state.leading = -number(1);
        _move(number(0), number(1));
      case 'Tm':
        if (line == null) refuse('damaged page');
        text = line = matrix();
      case 'T*':
        _move(0, -state.leading);
      case 'Tj':
        _show(values);
      case "'":
        _move(0, -state.leading);
        _show(values);
      case '"':
        state
          ..words = number(0)
          ..chars = number(1);
        _move(0, -state.leading);
        _show(values.sublist(2));
      case 'TJ':
        _show(switch (values.firstOrNull) {
          final List<Object?> parts => parts,
          _ => refuse('damaged page'),
        });

      // Names for parts of the page, for readers that speak. Layers that can
      // be hidden begin the same way.
      case 'BDC':
        if (values.firstOrNull == const PdfName('OC')) refuse('layers');
      case 'BMC' || 'EMC' || 'MP' || 'DP' || 'BX' || 'EX':
        break;
      case 'Do' || 'BI' || 'sh':
        refuse('a picture');
      default:
        refuse('damaged page: $operator');
    }
  }

  List<(double, double)> get _path =>
      path.isEmpty ? refuse('damaged page') : path.last;

  void _curve((double, double) to) {
    curved = true;
    _path.add(to);
  }

  /// Nothing may be see-through: then text can be there and not be seen.
  void _settings(List<Object?> values) {
    final name = values.firstOrNull;
    final all = file.dict(resources['ExtGState']);
    final set = name is PdfName ? file.dict(all?[name.text]) : null;
    if (set == null) refuse('damaged page: gs');
    for (final key in const ['ca', 'CA']) {
      if (set.containsKey(key) && file.number(set[key]) != 1) {
        refuse('see-through parts');
      }
    }
    final mask = file.get(set['SMask']), blend = file.get(set['BM']);
    if (mask != null && mask != const PdfName('None') ||
        blend != null &&
            blend != const PdfName('Normal') &&
            blend != const PdfName('Compatible')) {
      refuse('see-through parts');
    }
    if (set.containsKey('Font')) refuse('damaged page: gs');
  }

  static PdfColor? _color(List<Object?> values) {
    final parts = values.whereType<num>().map((v) => v.toDouble()).toList();
    if (parts.length != values.length) return null;
    return switch (parts) {
      [final gray] => (gray, gray, gray),
      [final red, final green, final blue] => (red, green, blue),
      [final c, final m, final y, final k] => (
        (1 - c) * (1 - k),
        (1 - m) * (1 - k),
        (1 - y) * (1 - k),
      ),
      _ => null,
    };
  }

  static PdfBox _around(List<(double, double)> points) {
    var (left, top) = points.first;
    var (right, bottom) = points.first;
    for (final (x, y) in points) {
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
    }
    return (left: left, top: top, right: right, bottom: bottom);
  }

  /// Whether every side runs along the paper, as those of a box do.
  bool _straight(List<(double, double)> points) {
    if (curved) return false;
    for (var i = 1; i < points.length; i++) {
      final (x, y) = points[i - 1];
      final (toX, toY) = points[i];
      if ((x - toX).abs() > .05 && (y - toY).abs() > .05) return false;
    }
    return true;
  }

  void _fill() {
    for (final part in path) {
      final box = _around(part);
      if (!_straight(part)) refuse('a drawing');
      _box(box, state.plain ? state.fill : null);
    }
  }

  void _box(PdfBox box, PdfColor? color) {
    final wide = box.right - box.left, high = box.bottom - box.top;
    if (areas.length + uprights.length + levels.length > 20000) {
      refuse('a drawing');
    }
    if (color == (1.0, 1.0, 1.0) && (wide <= _thin || high <= _thin)) {
      // A white line is no border, but it can hide something.
      areas.add((box: box, color: color, after: glyphs.length));
    } else if (wide <= _thin && high <= _thin) {
      // The corner of a border, or a dot: neither a line nor a word.
    } else if (wide <= _thin) {
      uprights.add(box);
    } else if (high <= _thin) {
      levels.add(box);
    } else {
      areas.add((box: box, color: color, after: glyphs.length));
    }
  }

  void _stroke({required bool closed}) {
    final m = state.place;
    final thick = state.line * math.sqrt((m.a * m.d - m.b * m.c).abs()) / 2;
    if (thick > _thin / 2) refuse('a drawing');
    for (final part in path) {
      if (!_straight(part)) refuse('a drawing');
      for (var i = 1; i < part.length + 1; i++) {
        if (i == part.length && !closed && part.length != 4) break;
        final box = _around([part[i - 1], part[i % part.length]]);
        _box((
          left: box.left - thick,
          top: box.top - thick,
          right: box.right + thick,
          bottom: box.bottom + thick,
        ), state.stroke);
      }
    }
  }

  void _done() {
    if (clipping && path.isNotEmpty) {
      final box = _around(path.first), clip = state.clip;
      state
        ..oddClip = state.oddClip || path.length > 1 || !_straight(path.first)
        ..clip = clip == null
            ? box
            : (
                left: math.max(clip.left, box.left),
                top: math.max(clip.top, box.top),
                right: math.min(clip.right, box.right),
                bottom: math.min(clip.bottom, box.bottom),
              );
    }
    path = [];
    curved = clipping = false;
  }

  void _move(double x, double y) {
    final from = line;
    if (from == null) refuse('damaged page');
    text = line = _Matrix(1, 0, 0, 1, x, y).then(from);
  }

  _Font _font(Object? name) {
    if (name is! PdfName) refuse('damaged page: Tf');
    return fonts[name.text] ??= _Font.read(
      file,
      file.dict(file.dict(resources['Font'])?[name.text]) ??
          refuse('a letter type that is missing'),
    );
  }

  void _show(List<Object?> parts) {
    final font = state.font;
    if (text == null || font == null) refuse('damaged page');
    // Filled, or filled with an outline as for bold letters.
    if (state.mode != 0 && state.mode != 2) refuse('hidden text');
    for (final part in parts) {
      switch (part) {
        case final num gap:
          _advance(-gap / 1000 * state.size * state.across);
        case PdfString(:final bytes):
          for (final (:code, :text, :wide) in font.letters(bytes)) {
            _put(
              text,
              wide,
              (wide * state.size +
                      state.chars +
                      (code == 0x20 && !font.double ? state.words : 0)) *
                  state.across,
            );
          }
        default:
          refuse('damaged page');
      }
    }
  }

  void _advance(double by) => text = _Matrix(1, 0, 0, 1, by, 0).then(text!);

  void _put(String character, double wide, double advance) {
    file.budget.value();
    if (glyphs.length >= _most) refuse('more text than a timetable has');
    final all = _Matrix(
      state.size * state.across,
      0,
      0,
      state.size,
      0,
      state.rise,
    ).then(text!).then(state.place);
    final size = -all.d;
    if (all.b.abs() > .01 * all.a.abs() ||
        all.c.abs() > .3 * all.d.abs() ||
        all.a <= 0 ||
        size <= 0) {
      refuse('text that does not stand upright');
    }
    final (left, y) = all.at(0, 0);
    final (right, _) = all.at(wide, 0);
    _advance(advance);
    if (character.trim().isNotEmpty) {
      final middle = (left + right) / 2, clip = state.clip;
      if (state.oddClip ||
          middle < 0 ||
          middle > width ||
          y < 0 ||
          y > height ||
          clip != null &&
              (middle < clip.left ||
                  middle > clip.right ||
                  y < clip.top - .1 * size ||
                  y - .5 * size > clip.bottom)) {
        refuse('text outside the part that shows');
      }
      if (size < 4) refuse('text too small to read');
      if (!state.plain) refuse('text in a pattern');
    }
    glyphs.add(
      PdfGlyph(
        text: character,
        left: left,
        right: right,
        y: y,
        size: size,
        color: state.fill,
      ),
    );
  }

  /// What a student would not see, or see crossed out, is not a time.
  void _look() {
    if (glyphs.length * (areas.length + levels.length + uprights.length) >
        20 * 1000 * 1000) {
      refuse('a drawing');
    }
    for (final (index, glyph) in glyphs.indexed) {
      if (glyph.isSpace) continue;

      final x = glyph.middle, y = glyph.y - .3 * glyph.size;
      PdfColor? behind = (1, 1, 1);
      for (final (:box, :color, :after) in areas) {
        if (x < box.left || x > box.right || y < box.top || y > box.bottom) {
          continue;
        }
        if (after > index) refuse('something covers a word');
        behind = color;
      }
      if (behind == null) refuse('text on a pattern');
      final (r, g, b) = glyph.color;
      if ([
        r - behind.$1,
        g - behind.$2,
        b - behind.$3,
      ].every((apart) => apart.abs() < .25)) {
        refuse('text in the colour of the paper');
      }
      for (final line in levels) {
        if (x >= line.left &&
            x <= line.right &&
            line.top > glyph.y - .62 * glyph.size &&
            line.bottom < glyph.y - .04 * glyph.size) {
          refuse('a word that is crossed out');
        }
      }
    }
  }
}

typedef _Letter = ({int code, String text, double wide});

/// Which characters the codes of a font stand for, and how wide they are.
class _Font {
  _Font._(this.double, this._texts, this._widths, this._usual);

  /// Two bytes for each character.
  final bool double;
  final Map<int, String> _texts;
  final Map<int, num> _widths;

  /// For codes without a width of their own. Null when there is none.
  final num? _usual;

  static _Font read(PdfFile file, PdfDict font) {
    final said = switch (file.get(font['ToUnicode'])) {
      final PdfStream stream => _map(file, stream),
      _ => null,
    };
    return switch (file.name(font['Subtype'])) {
      'TrueType' || 'Type1' => _simple(file, font, said),
      'Type0' => _composite(file, font, said),
      _ => refuse('an unusual letter type'),
    };
  }

  static _Font _simple(PdfFile file, PdfDict font, Map<int, String>? said) {
    final encoding = file.get(font['Encoding']);
    final about = file.dict(font['FontDescriptor']);
    final flags = file.get(about?['Flags']);
    final plain =
        encoding == const PdfName('WinAnsiEncoding') &&
        !(flags is int && flags & 4 != 0);
    if (!plain && said == null) refuse('letters without a meaning');

    final texts = {
      if (plain)
        for (var code = 32; code < 256; code++) code: _windows(code),
      ...?said,
    };
    if (plain && said != null) {
      for (final MapEntry(:key, :value) in said.entries) {
        if (key > 32 && key < 127 && value.trim() != String.fromCharCode(key)) {
          refuse('letters with two meanings');
        }
      }
    }
    final first = file.get(font['FirstChar']);
    final widths = file.list(font['Widths']);
    if (first is! int || widths == null || widths.length > 256) {
      refuse('letters without a width');
    }
    return _Font._(false, texts, {
      for (final (index, wide) in widths.indexed)
        first + index: file.number(wide) ?? refuse('letters without a width'),
    }, file.number(about?['MissingWidth']));
  }

  static _Font _composite(PdfFile file, PdfDict font, Map<int, String>? said) {
    if (file.name(font['Encoding']) != 'Identity-H' || said == null) {
      refuse('letters without a meaning');
    }
    final under = file.dict(file.list(font['DescendantFonts'])?.firstOrNull);
    if (under == null) refuse('an unusual letter type');
    final widths = <int, num>{};
    final list = file.list(under['W']) ?? const [];
    for (var i = 0; i < list.length;) {
      final first = file.get(list[i++]);
      final next = i < list.length ? file.get(list[i++]) : null;
      if (first is! int) refuse('letters without a width');
      if (next is List<Object?>) {
        for (final (index, wide) in next.indexed) {
          widths[first + index] =
              file.number(wide) ?? refuse('letters without a width');
        }
      } else if (next is int && next >= first && next < 0x10000) {
        final wide = i < list.length ? file.number(list[i++]) : null;
        if (wide == null) refuse('letters without a width');
        for (var code = first; code <= next; code++) {
          file.budget.value();
          widths[code] = wide;
        }
      } else {
        refuse('letters without a width');
      }
    }
    return _Font._(true, said, widths, file.number(under['DW']) ?? 1000);
  }

  Iterable<_Letter> letters(Uint8List bytes) sync* {
    if (double && bytes.length.isOdd) refuse('damaged text');
    for (var at = 0; at < bytes.length; at += double ? 2 : 1) {
      final code = double ? bytes[at] << 8 | bytes[at + 1] : bytes[at];
      final text = _texts[code], wide = _widths[code] ?? _usual;
      if (text == null || text.isEmpty) refuse('letters without a meaning');
      if (wide == null || wide < 0 || wide == 0 && text.trim().isNotEmpty) {
        refuse('letters without a width');
      }
      yield (code: code, text: text, wide: wide / 1000);
    }
  }

  /// A ToUnicode table.
  static Map<int, String> _map(PdfFile file, PdfStream stream) {
    final scan = PdfScanner(file.unpack(stream), file.budget);
    final texts = <int, String>{};
    int code(Object? value) {
      if (value is! PdfString || value.bytes.length > 4) {
        refuse('letters without a meaning');
      }
      return value.bytes.fold(0, (sum, byte) => sum << 8 | byte);
    }

    String words(Object? value, [int later = 0]) {
      if (value is! PdfString || value.bytes.length.isOdd) {
        refuse('letters without a meaning');
      }
      final units = [
        for (var i = 0; i < value.bytes.length; i += 2)
          value.bytes[i] << 8 | value.bytes[i + 1],
      ];
      if (units.isEmpty) return '';
      units.last += later;
      return String.fromCharCodes(units);
    }

    while (true) {
      final value = scan.next();
      if (identical(value, PdfScanner.end)) return texts;
      if (value is! PdfWord) continue;
      if (value.text == 'beginbfchar') {
        while (true) {
          final from = scan.next();
          if (from is PdfWord) break;
          texts[code(from)] = words(scan.next());
        }
      } else if (value.text == 'beginbfrange') {
        while (true) {
          final first = scan.next();
          if (first is PdfWord) break;
          final from = code(first), to = code(scan.next()), into = scan.next();
          if (to < from || to - from > 0xffff) {
            refuse('letters without a meaning');
          }
          for (var i = 0; i <= to - from; i++) {
            file.budget.value();
            if (into is List<Object?>) {
              if (i < into.length) texts[from + i] = words(into[i]);
            } else {
              texts[from + i] = words(into, i);
            }
          }
        }
      }
    }
  }

  static String _windows(int code) => switch (code) {
    0xa0 => ' ',
    0xad => '-',
    >= 0x80 && < 0xa0 => _special[code - 0x80],
    _ => String.fromCharCode(code),
  };

  static const _special = '€•‚ƒ„…†‡ˆ‰Š‹Œ•Ž••‘’“”•–—˜™š›œ•žŸ';
}
