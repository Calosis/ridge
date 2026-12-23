import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../art_cache.dart';
import 'date_posters.dart';
import 'outdoor_posters.dart';
import 'poster_scene.dart';
import 'room_posters.dart';

export 'poster_scene.dart' show Poster, PosterKind;

/// One poster at the height it is given, however wide.
class PosterPainter extends CustomPainter {
  const PosterPainter(this.poster, {required this.dark});

  final Poster poster;
  final bool dark;

  /// The words on [poster]: navy on a bright picture, cream on any other.
  static Color ink(Poster poster, {required bool dark}) =>
      !dark && _scene(poster, dark: dark).light
      ? const Color(0xFF10253F)
      : const Color(0xFFFFFAEE);

  /// By their look and width: the same picture serves every day of it.
  static final _cache = <(Object, double), ui.Picture>{};

  static PosterScene _scene(Poster poster, {required bool dark}) =>
      switch (poster.kind) {
        PosterKind.festive => FestivePoster(poster, dark: dark),
        PosterKind.newYear => NewYearPoster(poster, dark: dark),
        PosterKind.holiday => HolidayPoster(poster, dark: dark),
        PosterKind.talk => TalkPoster(poster, dark: dark),
        PosterKind.course => switch (poster.variant) {
          0 => WorkbenchPoster(poster, dark: dark),
          1 => NotebookPoster(poster, dark: dark),
          _ => SeminarPoster(poster, dark: dark),
        },
        PosterKind.test => TestPoster(poster, dark: dark),
        PosterKind.exam => ExamPoster(poster, dark: dark),
        PosterKind.concert => ConcertPoster(poster, dark: dark),
        PosterKind.fair => FairPoster(poster, dark: dark),
        PosterKind.exhibition => ExhibitionPoster(poster, dark: dark),
        PosterKind.sport => SportPoster(poster, dark: dark),
        PosterKind.term => TermPoster(poster, dark: dark),
        PosterKind.closing => ClosingPoster(poster, dark: dark),
        PosterKind.plain =>
          poster.variant == 0
              ? HillsPoster(poster, dark: dark)
              : BayPoster(poster, dark: dark),
      };

  /// The posters on a page, and those of the page before.
  static const _kept = 32;

  /// Painted at the first look and then only moved around.
  ui.Picture _picture(double width) {
    final key = (poster.look(dark: dark), width);
    final picture =
        _cache.remove(key) ??
        recordPicture((canvas) {
          _scene(poster, dark: dark).paint(canvas, width, width * .68);
        });
    _cache[key] = picture;
    if (_cache.length > _kept) _cache.remove(_cache.keys.first)!.dispose();
    return picture;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / posterHeight;
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(scale)
      ..drawPicture(_picture((size.width / scale).roundToDouble() + 1));
  }

  @override
  bool shouldRepaint(PosterPainter old) =>
      old.dark != dark || old.poster != poster;
}
