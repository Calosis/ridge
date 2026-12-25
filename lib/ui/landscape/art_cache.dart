import 'dart:ui' as ui;

/// Pictures that are painted once and then only moved around.
abstract class LandscapeArt {
  Iterable<ui.Picture> get pictures;
}

/// Keeps the last few drawings. Every tab shows the same hour and weather, so
/// they share one set, and the painters look it up again on each paint.
class ArtCache<K, A extends LandscapeArt> {
  ArtCache(this.paint, {this.size = 4});

  final A Function(K key) paint;
  final int size;
  final _recent = <K, A>{};

  A operator [](K key) {
    final art = _recent.remove(key) ?? paint(key);
    _recent[key] = art;
    if (_recent.length > size) {
      for (final picture in _recent.remove(_recent.keys.first)!.pictures) {
        picture.dispose();
      }
    }
    return art;
  }
}

/// Single pictures. Each is recorded when it is first looked at, and from then
/// on only moved around.
class PictureCache<K> {
  PictureCache(this.size);

  final int size;
  final _recent = <K, ui.Picture>{};

  ui.Picture of(K key, void Function(ui.Canvas canvas) paint) {
    final picture = _recent.remove(key) ?? recordPicture(paint);
    _recent[key] = picture;
    if (_recent.length > size) _recent.remove(_recent.keys.first)!.dispose();
    return picture;
  }
}

ui.Picture recordPicture(void Function(ui.Canvas canvas) paint) {
  final recorder = ui.PictureRecorder();
  paint(ui.Canvas(recorder));
  return recorder.endRecording();
}
