import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/paper_reader.dart';
import '../../theme/ridge_theme.dart';
import '../campus_landscape.dart';
import '../components/ridge_buttons.dart';
import '../components/ridge_messages.dart';
import 'paper_images.dart';

/// The pages of a [paper] under one another, to scroll and to enlarge with two
/// fingers, two taps or the buttons. They run to the edges of the screen; only
/// the buttons keep clear of the phone's own bars.
class PaperView extends StatefulWidget {
  const PaperView(
    this.paper, {
    super.key,
    required this.title,
    this.whole = false,
    this.onLost,
  });

  final Paper paper;

  /// What a screen reader calls it.
  final String title;

  /// Shows the page at once instead of as wide as the screen. For pictures.
  final bool whole;

  /// When not a single page can be drawn.
  final VoidCallback? onLost;

  @override
  State<PaperView> createState() => _PaperViewState();
}

class _PaperViewState extends State<PaperView>
    with SingleTickerProviderStateMixin {
  static const _margin = 12.0;
  static const _between = 12.0;
  static const _mostZoom = 8.0;

  /// Lines longer than this are hard to read, also on a big tablet.
  static const _widest = 880.0;

  /// What the buttons at the bottom cover.
  static const _controls = 72.0;

  late PaperImages images = PaperImages(widget.paper)..addListener(_drawn);
  var view = TransformationController();
  late final travel = AnimationController(vsync: this);
  VoidCallback? _step;
  Timer? _rest;

  Size room = Size.zero;

  /// What the phone covers at the edges, such as its own bar at the bottom.
  EdgeInsets bars = EdgeInsets.zero;
  Size scene = Size.zero;
  List<Rect> places = const [];
  double density = 1;
  bool measured = false;
  final words = <int, String>{};
  Offset _tapped = Offset.zero;

  double get zoom => view.value.storage[0];
  Offset get shift => Offset(view.value.storage[12], view.value.storage[13]);

  /// What is on screen, on the scene.
  Rect get seen => (-shift / zoom) & (room / zoom);

  @override
  void initState() {
    super.initState();
    view.addListener(_moved);
    _measure();
  }

  @override
  void didUpdateWidget(PaperView old) {
    super.didUpdateWidget(old);
    if (old.paper == widget.paper) return;
    images.dispose();
    images = PaperImages(widget.paper)..addListener(_drawn);
    words.clear();
    room = Size.zero;
    _measure();
  }

  Future<void> _measure() async {
    final paper = widget.paper;
    List<Size> sizes() => [
      for (var i = 0; i < paper.pages; i++) paper.sizeOf(i),
    ];
    final guessed = sizes();
    try {
      await paper.measured;
    } catch (_) {
      return; // The first pages know their size, and say so if they fail.
    }
    if (mounted && paper == widget.paper && !listEquals(guessed, sizes())) {
      setState(() => measured = true);
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    travel.dispose();
    view.dispose();
    images.dispose();
    super.dispose();
  }

  void _drawn() {
    if (images.lost) widget.onLost?.call();
  }

  // Where the pages are

  void _arrange(Size size, double pixels, EdgeInsets bars) {
    if (size == room && pixels == density && bars == this.bars && !measured) {
      return;
    }
    measured = false;

    final at = places.isEmpty ? null : _place();
    final top = seen.top, zoomed = zoom;
    room = size;
    density = pixels;
    this.bars = bars;
    final side = math.max(_margin, math.max(bars.left, bars.right));
    final wide = math.min(size.width - 2 * side, _widest);
    final controls = _controls + bars.bottom;
    final free = Size(wide, size.height - controls - _margin);
    var y = _margin, across = 0.0;
    places = [
      for (var i = 0; i < widget.paper.pages; i++)
        () {
          final page = widget.paper.sizeOf(i);
          var width = free.width;
          if (widget.whole && page.aspectRatio > .4) {
            width = math.min(width, free.height * page.aspectRatio);
          }
          final height = width / page.aspectRatio;
          final place = Rect.fromLTWH(
            (size.width - width) / 2,
            y,
            width,
            height,
          );
          y += height + _between;
          across = math.max(across, width);
          return place;
        }(),
    ];
    final tall = y - _between + controls;
    if (tall < size.height) {
      // One short page stands in the middle of what the buttons leave free.
      final down = (size.height - tall) / 2;
      places = [for (final place in places) place.translate(0, down)];
    }
    scene = Size(size.width, math.max(tall, size.height));

    if (at == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());
      return;
    }
    // The same line stays where it was, whatever the screen looks like now.
    final (page, part) = at;
    final before = view;
    final line = places[page].top + places[page].height * part;
    view = TransformationController(
      _matrix(
        zoomed,
        Offset(shift.dx, top <= 0 ? 0 : _eye * size.height - line * zoomed),
      ),
    )..addListener(_moved);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      before.dispose();
      _look();
    });
  }

  /// The part of the screen where somebody reads, from its top.
  static const _eye = .35;

  /// The page being read, and how far down on it.
  (int, double) _place() {
    final y = seen.top + seen.height * _eye;
    var page = 0;
    while (page < places.length - 1 && places[page + 1].top <= y) {
      page++;
    }
    final place = places[page];
    return (page, ((y - place.top) / place.height).clamp(0, 1).toDouble());
  }

  // Moving

  Matrix4 _matrix(double zoom, Offset shift) {
    final scaled = scene * zoom;
    return Matrix4.identity()
      ..storage[0] = zoom
      ..storage[5] = zoom
      ..storage[10] = zoom
      ..storage[12] = shift.dx.clamp(math.min(0, room.width - scaled.width), 0)
      ..storage[13] = shift.dy.clamp(
        math.min(0, room.height - scaled.height),
        0,
      );
  }

  void _moved() {
    _look(still: false);
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 140), _look);
  }

  void _look({bool still = true}) {
    if (!mounted || places.isEmpty) return;
    final seen = this.seen, now = zoom;
    final view = <PageInView>[];
    for (final (page, place) in places.indexed) {
      if (place.bottom < seen.top) continue;
      if (place.top > seen.bottom) break;
      final scale = place.width / widget.paper.sizeOf(page).width;
      final part = place.intersect(seen).shift(-place.topLeft);
      view.add((
        page: page,
        part: Rect.fromLTRB(
          part.left / scale,
          part.top / scale,
          part.right / scale,
          part.bottom / scale,
        ),
        scale: scale * density,
        now: scale * density * now,
      ));
    }
    images.look(view, still: still);
    if (still && SemanticsBinding.instance.semanticsEnabled) {
      for (final it in view) {
        _read(it.page);
      }
    }
  }

  Future<void> _read(int page) async {
    if (words.containsKey(page)) return;
    words[page] = '';
    final paper = widget.paper;
    String? said;
    try {
      said = await paper.words(page);
    } catch (_) {
      return; // It still shows, and can still be saved.
    }
    if (said == null || !mounted || paper != widget.paper) return;
    final text = said.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isNotEmpty) setState(() => words[page] = text);
  }

  void _go(double to, Offset shift) {
    final end = _matrix(to, shift), start = view.value.clone();
    if (_step case final step?) travel.removeListener(step);
    if (context.reduceMotion) {
      view.value = end;
      return;
    }
    final target = view;
    void step() {
      if (target != view) return;
      final t = RidgeMotion.curve.transform(travel.value);
      view.value = Matrix4.identity()
        ..storage.setAll(0, [
          for (var i = 0; i < 16; i++)
            start.storage[i] + (end.storage[i] - start.storage[i]) * t,
        ]);
    }

    _step = step;
    travel
      ..duration = RidgeMotion.standard
      ..addListener(step)
      ..forward(from: 0);
  }

  /// Enlarges by [factor] around [point] on the screen.
  void _enlarge(double factor, [Offset? point]) {
    final at = point ?? room.center(Offset.zero);
    final to = (zoom * factor).clamp(1.0, _mostZoom);
    _go(to, at - (at - shift) / zoom * to);
  }

  void _turnTo(int page) =>
      _go(zoom, Offset(shift.dx, -(places[page].top - _margin) * zoom));

  void _scrollBy(double part) =>
      _go(zoom, shift - Offset(0, room.height * part));

  @override
  Widget build(BuildContext context) {
    final pages = widget.paper.pages;
    return LayoutBuilder(
      builder: (context, box) {
        _arrange(
          box.biggest,
          MediaQuery.devicePixelRatioOf(context),
          MediaQuery.paddingOf(context),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      _scrollBy(.2),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      _scrollBy(-.2),
                  const SingleActivator(LogicalKeyboardKey.pageDown): () =>
                      _scrollBy(.85),
                  const SingleActivator(LogicalKeyboardKey.pageUp): () =>
                      _scrollBy(-.85),
                },
                child: Focus(
                  autofocus: true,
                  child: GestureDetector(
                    onDoubleTapDown: (tap) => _tapped = tap.localPosition,
                    onDoubleTap: () => zoom > 1.4
                        ? _enlarge(1 / zoom, _tapped)
                        : _enlarge(2.4 / zoom, _tapped),
                    child: InteractiveViewer.builder(
                      transformationController: view,
                      minScale: 1,
                      maxScale: _mostZoom,
                      onInteractionStart: (_) => travel.stop(),
                      builder: (context, _) => SizedBox.fromSize(
                        size: scene,
                        child: Stack(children: _sheets(context)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: RidgeSpace.m,
              right: RidgeSpace.m,
              bottom: RidgeSpace.m + bars.bottom,
              child: Center(
                child: ListenableBuilder(
                  listenable: view,
                  builder: (context, _) => _Controls(
                    page: _place().$1,
                    pages: pages,
                    onPage: _turnTo,
                    onCloser: zoom < _mostZoom * .99
                        ? () => _enlarge(1.7)
                        : null,
                    onFarther: zoom > 1.01 ? () => _enlarge(1 / 1.7) : null,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The pages on screen. The rest of the scene is empty until it is reached.
  List<Widget> _sheets(BuildContext context) {
    final near = seen.inflate(80);
    return [
      for (final (page, place) in places.indexed)
        if (place.overlaps(near))
          Positioned.fromRect(
            key: ValueKey(page),
            rect: place,
            child: _Sheet(
              images: images,
              page: page,
              size: widget.paper.sizeOf(page),
              label: [
                if (widget.paper.pages == 1)
                  widget.title
                else
                  'Page ${page + 1} of ${widget.paper.pages}',
                if (words[page] case final said? when said.isNotEmpty) said,
              ].join('. '),
            ),
          ),
    ];
  }
}

/// Ink on the page itself, which is white by day and by night.
final _mark = RidgeColors.day.ink2;

/// One page. White in both appearances: that is what its colours are made for.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.images,
    required this.page,
    required this.size,
    required this.label,
  });

  final PaperImages images;
  final int page;
  final Size size;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    image: true,
    label: label,
    child: RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: context.rc.shadow,
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ListenableBuilder(
          listenable: images,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) {
              if (images.failed(page)) {
                return const Center(child: _Unread());
              }
              final whole = images.whole(page);
              if (whole == null) {
                return Center(child: RidgeLoader(color: _mark));
              }
              final scale = box.maxWidth / size.width;
              final fine = images.fine(page);
              return Stack(
                fit: StackFit.expand,
                children: [
                  RawImage(
                    image: whole,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.medium,
                  ),
                  if (fine != null)
                    Positioned(
                      left: fine.part.left * scale,
                      top: fine.part.top * scale,
                      width: fine.part.width * scale,
                      height: fine.part.height * scale,
                      child: RawImage(image: fine.image, fit: BoxFit.fill),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Unread extends StatelessWidget {
  const _Unread();

  @override
  Widget build(BuildContext context) => Text(
    'This page didn’t load.',
    textAlign: TextAlign.center,
    style: context.type.meta.copyWith(color: _mark),
  );
}

/// Closer, farther, and from page to page. Everything two fingers do can be
/// done with one here.
class _Controls extends StatelessWidget {
  const _Controls({
    required this.page,
    required this.pages,
    required this.onPage,
    required this.onCloser,
    required this.onFarther,
  });

  final int page;
  final int pages;
  final ValueChanged<int> onPage;
  final VoidCallback? onCloser;
  final VoidCallback? onFarther;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget button(IconData icon, String label, VoidCallback? onTap) =>
        RidgeRoundButton(
          icon: icon,
          label: label,
          background: Colors.transparent,
          onTap: onTap,
        );
    return RidgeToastFloor(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: c.raised,
          shape: const StadiumBorder(),
          shadows: [
            BoxShadow(
              color: c.shadow,
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button(
                PhosphorIconsRegular.magnifyingGlassMinus,
                'Smaller',
                onFarther,
              ),
              button(
                PhosphorIconsRegular.magnifyingGlassPlus,
                'Bigger',
                onCloser,
              ),
              if (pages > 1) ...[
                Container(
                  width: 1,
                  height: 22,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: c.line,
                ),
                button(
                  PhosphorIconsRegular.caretUp,
                  'Previous page',
                  page > 0 ? () => onPage(page - 1) : null,
                ),
                Flexible(
                  child: Semantics(
                    liveRegion: true,
                    label: 'Page ${page + 1} of $pages',
                    child: ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${page + 1} of $pages',
                          style: context.type.label,
                        ),
                      ),
                    ),
                  ),
                ),
                button(
                  PhosphorIconsRegular.caretDown,
                  'Next page',
                  page < pages - 1 ? () => onPage(page + 1) : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
