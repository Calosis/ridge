import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../core/paper_reader.dart';

/// A page on screen: [part] of it in points, and how many pixels a point gets,
/// both when the page is as big as at first and [now].
typedef PageInView = ({int page, ui.Rect part, double scale, double now});

/// The pictures of the pages someone is looking at, drawn one after another:
/// what is on screen first, then the same finer when it is enlarged, then the
/// pages next to it. The others are let go.
class PaperImages extends ChangeNotifier {
  PaperImages(this.paper);

  final Paper paper;

  final _whole = <int, _Drawn>{};
  final _fine = <int, _Drawn>{};
  final _failed = <(int, bool)>{};
  List<PageInView> _view = const [];
  bool _still = true;
  bool _busy = false;
  bool _disposed = false;

  /// Beyond this a picture only costs memory.
  static const _mostPixels = 10e6;

  /// How many pages on either side are kept.
  static const _near = 2;

  ui.Image? whole(int page) => _whole[page]?.image;

  /// A part of the page in more detail, and where on the page it belongs.
  ({ui.Rect part, ui.Image image})? fine(int page) => switch (_fine[page]) {
    final drawn? => (part: drawn.part, image: drawn.image),
    null => null,
  };

  bool failed(int page) =>
      _whole[page] == null && _failed.contains((page, false));

  /// Nothing of this document can be drawn.
  bool get lost => _whole.isEmpty && _failed.isNotEmpty;

  /// Call it whenever something else is on screen. While it moves, [still] is
  /// false and nothing is drawn finer.
  void look(List<PageInView> view, {required bool still}) {
    if (_disposed || view.isEmpty) return;
    _view = view;
    _still = still;
    final first = view.first.page, last = view.last.page;
    _drop(_whole, (page) => page < first - _near || page > last + _near);
    _drop(_fine, (page) => !view.any((it) => it.page == page && _enlarged(it)));
    unawaited(_work());
  }

  static bool _enlarged(PageInView it) => it.now > it.scale * 1.12;

  void _drop(Map<int, _Drawn> drawn, bool Function(int page) which) {
    for (final page in drawn.keys.where(which).toList()) {
      _release(drawn.remove(page)!);
    }
  }

  /// After the frame that no longer shows it.
  void _release(_Drawn drawn) => SchedulerBinding.instance.addPostFrameCallback(
    (_) => drawn.image.dispose(),
  );

  Future<void> _work() async {
    if (_busy) return;
    _busy = true;
    try {
      for (var job = _next(); job != null && !_disposed; job = _next()) {
        final (:page, :part, :scale, :fine) = job;
        try {
          final image = await paper.draw(
            page,
            scale: scale,
            part: fine ? part : null,
          );
          if (_disposed) return image.dispose();

          final drawn = fine ? _fine : _whole;
          final before = drawn[page];
          drawn[page] = _Drawn(image, part, scale);
          if (before != null) _release(before);
        } catch (_) {
          if (_disposed) return;
          _failed.add((page, fine));
        }
        notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  ({int page, ui.Rect part, double scale, bool fine})? _next() {
    for (final it in _view) {
      if (_wholeOf(it.page, it.scale) case final job?) return job;
    }
    if (!_still) return null;

    if (paper.drawsParts) {
      for (final it in _view) {
        if (!_enlarged(it) || it.part.isEmpty) continue;
        if (_failed.contains((it.page, true))) continue;
        final has = _fine[it.page];
        if (has != null &&
            (has.scale / it.now - 1).abs() < .04 &&
            _covers(has.part, it.part)) {
          continue;
        }
        return (
          page: it.page,
          part: it.part,
          scale: _within(it.now, it.part.size),
          fine: true,
        );
      }
    }
    final beside = _view.last;
    for (final page in [beside.page + 1, _view.first.page - 1]) {
      if (page < 0 || page >= paper.pages) continue;
      if (_wholeOf(page, beside.scale) case final job?) return job;
    }
    return null;
  }

  ({int page, ui.Rect part, double scale, bool fine})? _wholeOf(
    int page,
    double wanted,
  ) {
    if (_failed.contains((page, false))) return null;
    final size = paper.sizeOf(page);
    final scale = _within(wanted, size);
    final has = _whole[page];
    // A picture is what it is. A page is drawn again when it got bigger, such
    // as on a phone that was turned.
    if (has != null && (!paper.drawsParts || has.scale > scale * .9)) {
      return null;
    }
    return (page: page, part: ui.Offset.zero & size, scale: scale, fine: false);
  }

  static double _within(double scale, ui.Size size) => math.min(
    scale,
    math.sqrt(_mostPixels / math.max(1, size.width * size.height)),
  );

  static bool _covers(ui.Rect outer, ui.Rect inner) {
    const slack = .5;
    return outer.left <= inner.left + slack &&
        outer.top <= inner.top + slack &&
        outer.right >= inner.right - slack &&
        outer.bottom >= inner.bottom - slack;
  }

  @override
  void dispose() {
    _disposed = true;
    _drop(_whole, (_) => true);
    _drop(_fine, (_) => true);
    super.dispose();
  }
}

class _Drawn {
  const _Drawn(this.image, this.part, this.scale);

  final ui.Image image;
  final ui.Rect part;
  final double scale;
}
