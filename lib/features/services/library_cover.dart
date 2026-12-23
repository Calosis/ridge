import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/library/library_client.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'library_details.dart';

/// The jacket of a catalogue record: the published cover when there is one, and
/// otherwise a small typographic one whose shape says what kind of thing it is.
class LibraryCover extends StatelessWidget {
  const LibraryCover(this.record, {super.key, this.width = 58});

  final LibraryRecord record;
  final double width;

  static const _papers = {
    'article',
    'newspaper_article',
    'magazinearticle',
    'review',
    'conference_proceeding',
    'text_resource',
    'reference_entry',
    'book_chapter',
    'report',
  };

  @override
  Widget build(BuildContext context) {
    final size = Size(width, width * 1.42);
    final paint = context.rc.paint(RidgeColors.hueFor(record.id));
    final face = _papers.contains(record.type.toLowerCase())
        ? _Offprint(record: record, paint: paint, width: width)
        : _Cloth(record: record, paint: paint, width: width);
    return ExcludeSemantics(
      child: SizedBox.fromSize(
        size: size,
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.tag)),
          child: record.cover.isEmpty
              ? face
              : _Jacket(url: record.cover, width: width, child: face),
        ),
      ),
    );
  }
}

String _initial(LibraryRecord record) {
  final title = record.mainTitle.replaceFirst(
    RegExp(r'^(the|an?)\s+', caseSensitive: false),
    '',
  );
  final letter = RegExp(r'[\p{L}\p{N}]', unicode: true).firstMatch(title);
  return letter?[0]?.toUpperCase() ?? '';
}

/// A cloth binding: books, journals, theses and recordings.
class _Cloth extends StatelessWidget {
  const _Cloth({
    required this.record,
    required this.paint,
    required this.width,
  });

  final LibraryRecord record;
  final RidgePaint paint;
  final double width;

  /// Titles shrink until their longest word fits on the cover.
  double get _titleSize {
    final longest = record.mainTitle
        .split(RegExp(r'\s+'))
        .fold(1, (most, word) => math.max(most, word.length));
    return math.min(width * .125, width * .72 / (longest * .56));
  }

  @override
  Widget build(BuildContext context) {
    final large = width >= 84;
    final type = record.type.toLowerCase();
    final played = type == 'video' || type == 'audio';
    return CustomPaint(
      painter: RidgeCutPaper(paint.solid, RidgeCover.cropFor(record.id)),
      foregroundPainter: _Spine(ruled: type == 'journal'),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          width * .17,
          width * (type == 'journal' ? .2 : .11),
          width * .08,
          width * .1,
        ),
        child: MediaQuery.withNoTextScaling(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (large)
                Expanded(
                  child: Text(
                    record.mainTitle,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: RidgeType.figure(
                      _titleSize,
                      color: paint.onSolid,
                    ).copyWith(height: 1.18),
                  ),
                )
              else ...[
                Text(
                  _initial(record),
                  style: RidgeType.figure(width * .44, color: paint.onSolid),
                ),
                const Spacer(),
              ],
              if (played)
                Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: Icon(
                    type == 'video'
                        ? PhosphorIconsFill.playCircle
                        : PhosphorIconsFill.headphones,
                    size: width * .28,
                    color: paint.onSolid,
                  ),
                )
              else if (large && record.author.isNotEmpty)
                Text(
                  record.author.split(RegExp('[,;]')).first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.micro.copyWith(color: paint.onSolid),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Spine extends CustomPainter {
  const _Spine({required this.ruled});

  /// Two rules across the top, like a journal's masthead.
  final bool ruled;

  @override
  void paint(Canvas canvas, Size size) {
    final groove = size.width * .075;
    canvas
      ..drawRect(
        Rect.fromLTWH(0, 0, groove, size.height),
        Paint()..color = Colors.black.withValues(alpha: .14),
      )
      ..drawRect(
        Rect.fromLTWH(groove, 0, 1, size.height),
        Paint()..color = Colors.white.withValues(alpha: .2),
      );
    if (!ruled) return;
    final rule = Paint()..color = Colors.white.withValues(alpha: .7);
    final left = size.width * .17, right = size.width * .9;
    canvas
      ..drawRect(
        Rect.fromLTRB(left, size.width * .1, right, size.width * .13),
        rule,
      )
      ..drawRect(
        Rect.fromLTRB(left, size.width * .155, right, size.width * .165),
        rule,
      );
  }

  @override
  bool shouldRepaint(covariant _Spine old) => old.ruled != ruled;
}

/// A few printed pages: articles, chapters and reports.
class _Offprint extends StatelessWidget {
  const _Offprint({
    required this.record,
    required this.paint,
    required this.width,
  });

  final LibraryRecord record;
  final RidgePaint paint;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Page(
      paper: paint.wash,
      ink: paint.tone,
      fold: context.rc.canvas,
      dark: context.isNight,
    ),
    child: Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(width * .13, width * .12, 0, 0),
        child: Text(
          _initial(record),
          textScaler: TextScaler.noScaling,
          style: RidgeType.figure(width * .4, color: paint.tone),
        ),
      ),
    ),
  );
}

class _Page extends CustomPainter {
  const _Page({
    required this.paper,
    required this.ink,
    required this.fold,
    required this.dark,
  });

  final Color paper;
  final Color ink;
  final Color fold;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, corner = w * .24;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = paper)
      ..drawPath(
        Path()
          ..moveTo(w - corner, 0)
          ..lineTo(w, 0)
          ..lineTo(w, corner)
          ..close(),
        Paint()..color = fold,
      )
      ..drawPath(
        Path()
          ..moveTo(w - corner, 0)
          ..lineTo(w - corner, corner)
          ..lineTo(w, corner)
          ..close(),
        Paint()..color = ink.withValues(alpha: dark ? .5 : .34),
      );
    final line = Paint()
      ..color = ink.withValues(alpha: .34)
      ..strokeWidth = w * .028
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 7; i++) {
      final y = h * .47 + i * w * .105;
      if (y > h - w * .1) break;
      canvas.drawLine(
        Offset(w * .14, y),
        Offset(i == 3 || i == 6 ? w * .58 : w * .86, y),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Page old) =>
      old.paper != paper || old.ink != ink || old.fold != fold;
}

/// Lays the published cover over [child] once it has arrived. Suppliers answer
/// with a single transparent pixel when they have none, so size is checked.
class _Jacket extends StatefulWidget {
  const _Jacket({required this.url, required this.width, required this.child});

  final String url;
  final double width;
  final Widget child;

  @override
  State<_Jacket> createState() => _JacketState();
}

class _JacketState extends State<_Jacket> {
  ImageProvider? image;
  ImageStream? stream;
  bool usable = false;
  late final listener = ImageStreamListener((info, _) {
    final real = info.image.width >= 20 && info.image.height >= 20;
    info.dispose();
    if (mounted && real != usable) setState(() => usable = real);
  }, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    resolve();
  }

  @override
  void didUpdateWidget(covariant _Jacket old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      image = null;
      usable = false;
      resolve();
    }
  }

  void resolve() {
    if (image != null) return;
    image = ResizeImage(
      NetworkImage(widget.url),
      width: (widget.width * MediaQuery.devicePixelRatioOf(context)).round(),
    );
    stream?.removeListener(listener);
    stream = image!.resolve(createLocalImageConfiguration(context))
      ..addListener(listener);
  }

  @override
  void dispose() {
    stream?.removeListener(listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (usable)
        TweenAnimationBuilder<double>(
          tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
          duration: RidgeMotion.standard,
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: Image(
            image: image!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
    ],
  );
}
