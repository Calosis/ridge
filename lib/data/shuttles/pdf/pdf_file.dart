import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

/// A file that Ridge does not take times from, and why. The reason is for tests
/// and logs: a student gets the PDF itself instead.
class PdfRefused extends FormatException {
  const PdfRefused(super.message);
}

Never refuse(String reason) => throw PdfRefused(reason);

/// How much work one file may cause. UCT's have 25 objects and 60 kB.
class PdfLimits {
  const PdfLimits({
    this.bytes = 2 * 1000 * 1000,
    this.unpacked = 8 * 1000 * 1000,
    this.objects = 20000,
    this.values = 400000,
    this.depth = 24,
    this.time = const Duration(seconds: 4),
  });

  final int bytes;

  /// Of all streams together, after unpacking.
  final int unpacked;
  final int objects;

  /// Numbers, names, strings and operators read in all.
  final int values;
  final int depth;
  final Duration time;
}

/// What is left of [PdfLimits] while a file is read.
class PdfBudget {
  PdfBudget(this.limits);

  final PdfLimits limits;
  final _clock = Stopwatch()..start();
  int _values = 0, _unpacked = 0;

  void value() {
    if (++_values > limits.values) refuse('more values than a timetable has');
    if (_values & 0x3ff == 0 && _clock.elapsed > limits.time) {
      // plain: only tests and logs see why a PDF was refused
      refuse('took too long');
    }
  }

  void unpacked(int bytes) {
    _unpacked += bytes;
    if (_unpacked > limits.unpacked) refuse('unpacks to too much');
    // plain: only tests and logs see why a PDF was refused
    if (_clock.elapsed > limits.time) refuse('took too long');
  }
}

/// `/Name`.
class PdfName {
  const PdfName(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is PdfName && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => '/$text';
}

/// `12 0 R`.
class PdfRef {
  const PdfRef(this.number);

  final int number;
}

/// `(text)` or `<74657874>`.
class PdfString {
  const PdfString(this.bytes);

  final Uint8List bytes;
}

/// A bare word: an operator of a page, or `obj` and `stream` in the file.
class PdfWord {
  const PdfWord(this.text);

  final String text;
}

typedef PdfDict = Map<String, Object?>;

class PdfStream {
  const PdfStream(this.dict, this.raw);

  final PdfDict dict;
  final Uint8List raw;
}

/// Splits PDF syntax into values. Arrays and dictionaries come whole.
class PdfScanner {
  PdfScanner(this.bytes, this.budget, [this.at = 0]);

  final Uint8List bytes;
  final PdfBudget budget;
  int at;

  /// After the last value.
  static const end = PdfWord('');

  static bool _isSpace(int c) =>
      c == 0x20 || c == 0x0a || c == 0x0d || c == 0x09 || c == 0x0c || c == 0;

  static bool _isMark(int c) => switch (c) {
    0x28 || 0x29 || 0x3c || 0x3e || 0x5b || 0x5d || 0x7b || 0x7d => true,
    0x2f || 0x25 => true,
    _ => false,
  };

  void skipSpace() {
    while (at < bytes.length) {
      final c = bytes[at];
      if (c == 0x25) {
        while (at < bytes.length && bytes[at] != 0x0a && bytes[at] != 0x0d) {
          at++;
        }
      } else if (_isSpace(c)) {
        at++;
      } else {
        return;
      }
    }
  }

  /// The next value, or [end]. With [refs] `12 0 R` is a [PdfRef]; pages have
  /// none.
  Object? next({bool refs = false, int depth = 0}) {
    budget.value();
    if (depth > budget.limits.depth) refuse('nested too deeply');
    skipSpace();
    if (at >= bytes.length) return end;

    final c = bytes[at];
    switch (c) {
      case 0x2f:
        return _name();
      case 0x28:
        return _text();
      case 0x5b:
        at++;
        final items = <Object?>[];
        while (true) {
          final item = next(refs: refs, depth: depth + 1);
          if (item case PdfWord(text: ']')) return items;
          if (item is PdfWord) refuse('damaged list');
          items.add(item);
        }
      case 0x5d:
        at++;
        return const PdfWord(']');
      case 0x3c:
        if (_at(at + 1) != 0x3c) return _hex();
        at += 2;
        final dict = <String, Object?>{};
        while (true) {
          final key = next(refs: refs, depth: depth + 1);
          if (key case PdfWord(text: '>>')) return dict;
          if (key is! PdfName) refuse('damaged dictionary');
          final value = next(refs: refs, depth: depth + 1);
          if (value is PdfWord) refuse('damaged dictionary');
          dict[key.text] = value;
        }
      case 0x3e when _at(at + 1) == 0x3e:
        at += 2;
        return const PdfWord('>>');
      case 0x29 || 0x3e || 0x7b || 0x7d:
        refuse('unexpected ${String.fromCharCode(c)}');
    }

    final from = at;
    while (at < bytes.length && !_isSpace(bytes[at]) && !_isMark(bytes[at])) {
      at++;
    }
    final word = latin1.decode(Uint8List.sublistView(bytes, from, at));
    if (c >= 0x30 && c <= 0x39 || c == 0x2b || c == 0x2d || c == 0x2e) {
      final number = _number.hasMatch(word) ? num.tryParse(word) : null;
      if (number == null || number.abs() > 1e10) refuse('not a number: $word');
      return refs && number is int ? _ref(number) ?? number : number;
    }
    return switch (word) {
      'true' => true,
      'false' => false,
      'null' => null,
      _ => PdfWord(word),
    };
  }

  static final _number = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)$');

  int _at(int index) => index < bytes.length ? bytes[index] : -1;

  PdfRef? _ref(int number) {
    final back = at;
    skipSpace();
    final from = at;
    while (at - from < 6 && _at(at) >= 0x30 && _at(at) <= 0x39) {
      at++;
    }
    if (at > from) {
      skipSpace();
      final after = _at(at + 1);
      if (_at(at) == 0x52 && (after < 0 || _isSpace(after) || _isMark(after))) {
        at++;
        return PdfRef(number);
      }
    }
    at = back;
    return null;
  }

  PdfName _name() {
    final text = StringBuffer();
    at++;
    while (at < bytes.length && !_isSpace(bytes[at]) && !_isMark(bytes[at])) {
      if (bytes[at] == 0x23) {
        final code = _digit(_at(at + 1)) * 16 + _digit(_at(at + 2));
        text.writeCharCode(code);
        at += 3;
      } else {
        text.writeCharCode(bytes[at++]);
      }
    }
    return PdfName('$text');
  }

  static int _digit(int c) => switch (c) {
    >= 0x30 && <= 0x39 => c - 0x30,
    >= 0x41 && <= 0x46 => c - 0x37,
    >= 0x61 && <= 0x66 => c - 0x57,
    _ => refuse('damaged hexadecimal'),
  };

  PdfString _hex() {
    final out = BytesBuilder();
    at++;
    int? high;
    while (true) {
      if (at >= bytes.length) refuse('text without an end');
      final c = bytes[at++];
      if (c == 0x3e) break;
      if (_isSpace(c)) continue;
      if (high == null) {
        high = _digit(c);
      } else {
        out.addByte(high * 16 + _digit(c));
        high = null;
      }
    }
    if (high != null) out.addByte(high * 16);
    return PdfString(out.takeBytes());
  }

  PdfString _text() {
    final out = BytesBuilder();
    var open = 1;
    at++;
    while (true) {
      if (at >= bytes.length) refuse('text without an end');
      var c = bytes[at++];
      if (c == 0x28) open++;
      if (c == 0x29 && --open == 0) return PdfString(out.takeBytes());
      if (c == 0x0d) {
        if (_at(at) == 0x0a) at++;
        c = 0x0a;
      } else if (c == 0x5c) {
        c = _at(at++);
        switch (c) {
          case 0x6e:
            c = 0x0a;
          case 0x72:
            c = 0x0d;
          case 0x74:
            c = 0x09;
          case 0x62:
            c = 0x08;
          case 0x66:
            c = 0x0c;
          case 0x0a:
            continue;
          case 0x0d:
            if (_at(at) == 0x0a) at++;
            continue;
          case >= 0x30 && <= 0x37:
            c -= 0x30;
            for (var i = 0; i < 2 && _at(at) >= 0x30 && _at(at) <= 0x37; i++) {
              c = c * 8 + bytes[at++] - 0x30;
            }
            c &= 0xff;
          case -1:
            refuse('text without an end');
        }
      }
      out.addByte(c);
    }
  }
}

/// Where an object is: at [at] in the file, or as number [at] in the object
/// stream [inside].
typedef _Place = ({int at, int? inside});

/// The objects of a PDF. It reads what a timetable is made of and nothing more,
/// and does not repair anything: a damaged file is refused.
class PdfFile {
  PdfFile(this.bytes, [PdfLimits limits = const PdfLimits()])
    : budget = PdfBudget(limits) {
    if (bytes.length > limits.bytes) refuse('too big');
    if (bytes.length < 32 ||
        latin1.decode(Uint8List.sublistView(bytes, 0, 5)) != '%PDF-') {
      refuse('not a PDF');
    }
    _readPlaces();
    if (trailer.containsKey('Encrypt')) refuse('locked with a password');
  }

  final Uint8List bytes;
  final PdfBudget budget;
  final PdfDict trailer = {};
  final _places = <int, _Place>{};
  final _read = <int, Object?>{};
  final _reading = <int>{};
  final _bundles = <int, ({Uint8List bytes, Map<int, int> starts})>{};

  void _readPlaces() {
    final from = bytes.length > 1100 ? bytes.length - 1100 : 0;
    final tail = latin1.decode(Uint8List.sublistView(bytes, from));
    final said = RegExp(r'startxref\s+(\d{1,9})\s+%%EOF\s*$').firstMatch(tail);
    if (said == null) refuse('no end: damaged or cut off');

    final todo = [int.parse(said[1]!)];
    final done = <int>{};
    while (todo.isNotEmpty) {
      final at = todo.removeLast();
      if (at >= bytes.length || !done.add(at) || done.length > 24) {
        refuse('damaged table of contents');
      }
      final scan = PdfScanner(bytes, budget, at);
      final first = scan.next();
      final PdfDict dict;
      if (first case PdfWord(text: 'xref')) {
        dict = _oldTable(scan);
      } else if (first is int) {
        final stream = _objectAt(at, first);
        if (stream is! PdfStream) refuse('damaged table of contents');
        dict = stream.dict;
        _newTable(stream);
      } else {
        refuse('damaged table of contents');
      }
      for (final MapEntry(:key, :value) in dict.entries) {
        trailer.putIfAbsent(key, () => value);
      }
      // What was found first counts: the newest table, then the objects it
      // keeps for newer readers, then the tables before it.
      if (dict['Prev'] case final int previous) todo.add(previous);
      if (dict['XRefStm'] case final int more) todo.add(more);
    }
  }

  void _place(int number, _Place place) {
    if (_places.length >= budget.limits.objects) refuse('too many objects');
    _places.putIfAbsent(number, () => place);
  }

  PdfDict _oldTable(PdfScanner scan) {
    while (true) {
      final first = scan.next();
      if (first case PdfWord(text: 'trailer')) {
        final dict = scan.next(refs: true);
        return dict is PdfDict ? dict : refuse('damaged table of contents');
      }
      final count = scan.next();
      if (first is! int || count is! int || first < 0 || count < 0) {
        refuse('damaged table of contents');
      }
      for (var i = 0; i < count; i++) {
        final at = scan.next(), _ = scan.next(), kind = scan.next();
        if (at is! int || kind is! PdfWord) refuse('damaged table of contents');
        if (kind.text == 'n') _place(first + i, (at: at, inside: null));
      }
    }
  }

  void _newTable(PdfStream stream) {
    final data = unpack(stream);
    final widths = stream.dict['W'];
    final size = stream.dict['Size'];
    if (widths is! List || widths.length != 3 || size is! int) {
      refuse('damaged table of contents');
    }
    final w = [
      for (final width in widths)
        width is int && width >= 0 && width <= 5
            ? width
            : refuse('damaged table of contents'),
    ];
    final row = w[0] + w[1] + w[2];
    final index = stream.dict['Index'] ?? [0, size];
    if (index is! List || index.length.isOdd || row == 0) {
      refuse('damaged table of contents');
    }
    var at = 0;
    int number(int width, int without) {
      if (width == 0) return without;
      var value = 0;
      for (var i = 0; i < width; i++) {
        value = value << 8 | data[at++];
      }
      return value;
    }

    for (var part = 0; part < index.length; part += 2) {
      final first = index[part], count = index[part + 1];
      if (first is! int ||
          count is! int ||
          count < 0 ||
          at + count * row > data.length) {
        refuse('damaged table of contents');
      }
      for (var i = 0; i < count; i++) {
        final kind = number(w[0], 1), a = number(w[1], 0), b = number(w[2], 0);
        if (kind == 1) _place(first + i, (at: a, inside: null));
        if (kind == 2) _place(first + i, (at: b, inside: a));
      }
    }
  }

  /// [value], or the object it refers to.
  Object? get(Object? value) {
    if (value is! PdfRef) return value;

    final number = value.number;
    if (_read.containsKey(number)) return _read[number];
    final place = _places[number];
    if (place == null) return null;
    if (_reading.length >= budget.limits.depth || !_reading.add(number)) {
      refuse('an object that leads to itself');
    }
    final object = place.inside == null
        ? _objectAt(place.at, number)
        : _inBundle(place.inside!, number);
    if (object is PdfRef) refuse('an object that leads elsewhere');
    _reading.remove(number);
    return _read[number] = object;
  }

  PdfDict? dict(Object? value) => switch (get(value)) {
    final PdfDict dict => dict,
    _ => null,
  };

  List<Object?>? list(Object? value) => switch (get(value)) {
    final List<Object?> list => list,
    _ => null,
  };

  String? name(Object? value) => switch (get(value)) {
    PdfName(:final text) => text,
    _ => null,
  };

  double? number(Object? value) => switch (get(value)) {
    final num number => number.toDouble(),
    _ => null,
  };

  Object? _objectAt(int at, int number) {
    if (at < 0 || at >= bytes.length) refuse('an object outside the file');
    final scan = PdfScanner(bytes, budget, at);
    final said = scan.next(), _ = scan.next(), word = scan.next();
    if (said != number || word is! PdfWord || word.text != 'obj') {
      refuse('an object in the wrong place');
    }
    final object = scan.next(refs: true);
    if (object is PdfWord) refuse('damaged object');
    if (object is! PdfDict) return object;

    final after = scan.next();
    if (after is! PdfWord || after.text != 'stream') return object;
    var from = scan.at;
    if (from < bytes.length && bytes[from] == 0x0d) from++;
    if (from < bytes.length && bytes[from] == 0x0a) from++;
    final length = get(object['Length']);
    if (length is! int || length < 0 || from + length > bytes.length) {
      refuse('a stream that is cut off');
    }
    final close = PdfScanner(bytes, budget, from + length).next();
    if (close is! PdfWord || close.text != 'endstream') {
      refuse('a stream with the wrong length');
    }
    return PdfStream(object, Uint8List.sublistView(bytes, from, from + length));
  }

  Object? _inBundle(int bundle, int number) {
    final (bytes: data, :starts) = _bundles[bundle] ??= _openBundle(bundle);
    final at = starts[number];
    if (at == null) refuse('an object in the wrong place');
    final object = PdfScanner(data, budget, at).next(refs: true);
    return object is PdfWord ? refuse('damaged object') : object;
  }

  ({Uint8List bytes, Map<int, int> starts}) _openBundle(int number) {
    if (_places[number]?.inside != null) refuse('a bundle in a bundle');
    final stream = get(PdfRef(number));
    if (stream is! PdfStream || name(stream.dict['Type']) != 'ObjStm') {
      refuse('damaged bundle');
    }
    final count = get(stream.dict['N']), first = get(stream.dict['First']);
    if (count is! int ||
        first is! int ||
        count < 0 ||
        count > budget.limits.objects) {
      refuse('damaged bundle');
    }
    final data = unpack(stream);
    final scan = PdfScanner(data, budget);
    final starts = <int, int>{};
    for (var i = 0; i < count; i++) {
      final object = scan.next(), offset = scan.next();
      if (object is! int || offset is! int || offset < 0) {
        refuse('damaged bundle');
      }
      starts[object] = first + offset;
    }
    return (bytes: data, starts: starts);
  }

  /// The contents of [stream]. Only the one way of packing that timetables use.
  Uint8List unpack(PdfStream stream) {
    List<Object?> all(Object? value) => switch (get(value)) {
      null => const [],
      final List<Object?> list => list,
      final one => [one],
    };
    final filters = all(stream.dict['Filter'] ?? stream.dict['F']);
    if (filters.isEmpty) {
      budget.unpacked(stream.raw.length);
      return stream.raw;
    }
    if (filters.length > 1 || name(filters.single) != 'FlateDecode') {
      refuse('packed in a way Ridge does not know');
    }
    final how = all(stream.dict['DecodeParms'] ?? stream.dict['DP']);
    final data = _inflate(stream.raw);
    final settings = how.isEmpty ? null : dict(how.single);
    return settings == null ? data : _unfilter(data, settings);
  }

  Uint8List _inflate(Uint8List raw) {
    final out = _Capped(budget);
    try {
      final into = ZLibDecoder().startChunkedConversion(out);
      // In small steps, so that a bomb is stopped after one of them.
      for (var at = 0; at < raw.length; at += 1024) {
        into.addSlice(raw, at, (at + 1024).clamp(0, raw.length), false);
      }
      into.close();
    } on PdfRefused {
      rethrow;
    } catch (_) {
      refuse('damaged stream');
    }
    final data = out.bytes.takeBytes();
    // The decoder takes the beginning of a stream for the whole of it. The sum
    // at the end tells, perhaps with a line break after it.
    var a = 1, b = 0;
    for (final byte in data) {
      a = (a + byte) % 65521;
      b = (b + a) % 65521;
    }
    final sum = [b >> 8, b & 0xff, a >> 8, a & 0xff];
    for (var end = raw.length; end > raw.length - 3 && end >= 6; end--) {
      if ([for (var i = 0; i < 4; i++) raw[end - 4 + i] == sum[i]]
          .every((same) => same)) {
        return data;
      }
    }
    refuse('a stream that is cut off');
  }

  Uint8List _unfilter(Uint8List data, PdfDict settings) {
    int setting(String key, int without) => switch (get(settings[key])) {
      null => without,
      final int value when value > 0 && value <= 4096 => value,
      _ => refuse('packed in a way Ridge does not know'),
    };
    final predictor = setting('Predictor', 1);
    if (predictor == 1) return data;
    if (predictor < 10 || predictor > 15) {
      refuse('packed in a way Ridge does not know');
    }
    final pixel =
        (setting('Colors', 1) * setting('BitsPerComponent', 8) + 7) ~/ 8;
    final row =
        (setting('Colors', 1) *
                setting('BitsPerComponent', 8) *
                setting('Columns', 1) +
            7) ~/
        8;
    if (data.length % (row + 1) != 0) refuse('a stream that is cut off');
    final rows = data.length ~/ (row + 1);
    final out = Uint8List(rows * row);
    for (var y = 0; y < rows; y++) {
      final from = y * (row + 1);
      final to = y * row;
      for (var x = 0; x < row; x++) {
        final left = x < pixel ? 0 : out[to + x - pixel];
        final up = y == 0 ? 0 : out[to + x - row];
        final corner = x < pixel || y == 0 ? 0 : out[to + x - row - pixel];
        out[to + x] =
            data[from + 1 + x] +
            switch (data[from]) {
              0 => 0,
              1 => left,
              2 => up,
              3 => (left + up) ~/ 2,
              4 => _paeth(left, up, corner),
              _ => refuse('damaged stream'),
            };
      }
    }
    return out;
  }

  static int _paeth(int left, int up, int corner) {
    final guess = left + up - corner;
    final a = (guess - left).abs();
    final b = (guess - up).abs();
    final c = (guess - corner).abs();
    return a <= b && a <= c
        ? left
        : b <= c
        ? up
        : corner;
  }

  /// The one page of the file, with what it inherits.
  PdfDict get page {
    final root = dict(trailer['Root']);
    var node = dict(root?['Pages']);
    if (node == null) refuse('no pages');

    // Layers can be switched off, and then a page shows less than it has.
    if (root!.containsKey('OCProperties')) refuse('layers');
    if (dict(root['AcroForm']) != null) refuse('a form');

    final inherited = <String, Object?>{};
    for (var depth = 0; ; depth++) {
      if (depth > budget.limits.depth) refuse('nested too deeply');
      for (final key in const ['Resources', 'MediaBox', 'CropBox', 'Rotate']) {
        if (node!.containsKey(key)) inherited[key] = node[key];
      }
      if (name(node!['Type']) == 'Page') return {...node, ...inherited};
      final kids = list(node['Kids']);
      if (kids == null || kids.isEmpty) refuse('no pages');
      if (kids.length > 1) refuse('more than one page');
      node = dict(kids.single);
      if (node == null) refuse('no pages');
    }
  }
}

class _Capped implements Sink<List<int>> {
  _Capped(this._budget);

  final PdfBudget _budget;
  final bytes = BytesBuilder();

  @override
  void add(List<int> data) {
    _budget.unpacked(data.length);
    bytes.add(data);
  }

  @override
  void close() {}
}
