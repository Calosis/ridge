import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Why a document does not open.
enum PaperTrouble {
  /// It has a password, and none was given.
  locked,

  /// It has another password.
  wrongPassword,

  /// It has a password, and this phone's reader cannot take one.
  sealed,

  /// It is damaged, or what draws it gave up on it.
  broken,

  /// Nothing on this phone draws documents for an app.
  unsupported,

  /// The reader was stopped, by the phone or because it got stuck.
  gone,
}

class PaperException implements Exception {
  const PaperException(this.trouble);

  final PaperTrouble trouble;

  @override
  String toString() => 'PaperException(${trouble.name})';
}

/// An open document, drawn page by page.
abstract interface class Paper {
  int get pages;

  /// Whether a part can be drawn finer than the whole page.
  bool get drawsParts;

  /// How big a page is, in points. Of a page further on it may be a guess
  /// until [measured].
  ui.Size sizeOf(int page);

  /// Completes when every page has its real size.
  Future<void> get measured;

  /// The page, or only [part] of it, with [scale] pixels to a point.
  Future<ui.Image> draw(int page, {required double scale, ui.Rect? part});

  /// What the page says, for a screen reader. Null where the phone cannot tell.
  Future<String?> words(int page);

  void close();
}

/// Opens PDFs with the phone's own reader, so Ridge carries none itself: it is
/// kept up to date with the phone. On Android it runs in a process that can
/// reach neither the network nor anything of Ridge, because a file can come
/// from anybody (PaperService.kt). An iPhone uses PDFKit.
class PaperReader {
  const PaperReader();

  static const channel = MethodChannel('ridge/paper');

  /// Tests put their own here.
  static PaperReader instance = const PaperReader();

  Future<Paper> open(Uint8List bytes, {String? password}) async {
    final (id, count, sizes) = await _open(bytes, password);
    return _PlatformPaper(bytes, password, id, count, sizes);
  }

  static Future<(int, int, List<ui.Size>)> _open(
    Uint8List bytes,
    String? password,
  ) async {
    final answer = await _call<Map<Object?, Object?>>('open', {
      'bytes': bytes,
      'password': password,
    });
    final id = answer?['id'], count = answer?['count'];
    if (id is! int || count is! int || count < 1) {
      throw const PaperException(PaperTrouble.broken);
    }
    return (id, count, _sizes(answer?['sizes']));
  }

  static List<ui.Size> _sizes(Object? values) => [
    if (values is List)
      for (var i = 0; i + 1 < values.length; i += 2)
        ui.Size(values[i] as double, values[i + 1] as double),
  ];

  static Future<T?> _call<T>(String method, Map<String, Object?> what) async {
    try {
      return await channel.invokeMethod<T>(method, what);
    } on MissingPluginException {
      throw const PaperException(PaperTrouble.unsupported);
    } on PlatformException catch (error) {
      throw PaperException(switch (error.code) {
        'locked' => PaperTrouble.locked,
        'password' => PaperTrouble.wrongPassword,
        'sealed' => PaperTrouble.sealed,
        'gone' => PaperTrouble.gone,
        _ => PaperTrouble.broken,
      });
    }
  }
}

class _PlatformPaper implements Paper {
  _PlatformPaper(
    this._bytes,
    this._password,
    this._id,
    this.pages,
    this._sizes,
  );

  final Uint8List _bytes;
  final String? _password;
  final List<ui.Size> _sizes;
  int _id;
  bool _closed = false;

  /// How often it may be opened again. A file that stops the reader every time
  /// is not worth more.
  int _again = 2;
  Future<void>? _opening;

  @override
  final int pages;

  @override
  bool get drawsParts => true;

  /// A4, for a page that does not say.
  static const _paper = ui.Size(595, 842);

  /// The phone may stop the reader while Ridge is in the background.
  Future<T?> _ask<T>(
    String method, [
    Map<String, Object?> what = const {},
  ]) async {
    final id = _id;
    try {
      return await PaperReader._call<T>(method, {...what, 'id': id});
    } on PaperException catch (error) {
      if (error.trouble != PaperTrouble.gone || _closed) rethrow;
      if (id == _id) {
        await (_opening ??= _reopen().whenComplete(() => _opening = null));
      }
      return PaperReader._call<T>(method, {...what, 'id': _id});
    }
  }

  Future<void> _reopen() async {
    if (_again-- <= 0) throw const PaperException(PaperTrouble.broken);

    final (next, _, _) = await PaperReader._open(_bytes, _password);
    _id = next;
    if (_closed) PaperReader._call<void>('close', {'id': next}).ignore();
  }

  @override
  ui.Size sizeOf(int page) {
    final size = page < _sizes.length ? _sizes[page] : _sizes.lastOrNull;
    return size == null || size.isEmpty ? _paper : size;
  }

  @override
  late final Future<void> measured = _measure();

  Future<void> _measure() async {
    while (!_closed && _sizes.length < pages) {
      final next = PaperReader._sizes(
        await _ask<List<Object?>>('sizes', {'from': _sizes.length}),
      );
      if (next.isEmpty) return;
      _sizes.addAll(next);
    }
  }

  @override
  Future<ui.Image> draw(
    int page, {
    required double scale,
    ui.Rect? part,
  }) async {
    final size = sizeOf(page);
    final area = part ?? ui.Offset.zero & size;
    final width = (area.width * scale).round().clamp(1, 8192);
    final height = (area.height * scale).round().clamp(1, 8192);
    final pixels = await _ask<Uint8List>('draw', {
      'page': page,
      'scale': scale,
      'left': area.left * scale,
      'top': area.top * scale,
      'width': width,
      'height': height,
    });
    if (pixels == null || pixels.length != width * height * 4) {
      throw const PaperException(PaperTrouble.broken);
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return image;
  }

  @override
  Future<String?> words(int page) => _ask<String>('words', {'page': page});

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    PaperReader._call<void>('close', {'id': _id}).ignore();
  }
}

/// A picture as a document of one page, so that both are looked at in the same
/// way.
class PicturePaper implements Paper {
  PicturePaper._(this._image, this._size);

  final ui.Image _image;
  final ui.Size _size;

  /// No side longer than this. A phone cannot show more, and the pixels of a
  /// big photo would fill its memory.
  static const _longest = 4096;

  static Future<Paper> open(Uint8List bytes) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      var size = ui.Size.zero;
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (width, height) {
          size = ui.Size(width.toDouble(), height.toDouble());
          final most = _longest / size.longestSide;
          return most >= 1
              ? const ui.TargetImageSize()
              : ui.TargetImageSize(
                  width: (width * most).ceil(),
                  height: (height * most).ceil(),
                );
        },
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return PicturePaper._(
        image,
        // Turned as the camera was held, which the codec has already done.
        (size.width > size.height) == (image.width > image.height)
            ? size
            : size.flipped,
      );
    } catch (_) {
      throw const PaperException(PaperTrouble.broken);
    }
  }

  @override
  int get pages => 1;

  @override
  bool get drawsParts => false;

  @override
  ui.Size sizeOf(int page) => _size;

  @override
  Future<void> get measured async {}

  @override
  Future<ui.Image> draw(
    int page, {
    required double scale,
    ui.Rect? part,
  }) async => _image.clone();

  @override
  Future<String?> words(int page) async => null;

  @override
  void close() => _image.dispose();
}
