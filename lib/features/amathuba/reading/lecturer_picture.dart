import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_files.dart';
import '../../../data/amathuba/course_address.dart';
import '../../../data/documents/ridge_document.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import '../amathuba_sign_in.dart';
import '../learning_content.dart';
import 'open_course_file.dart';

/// A picture as the text names it, before anybody asked for it.
class PictureInText {
  PictureInText.of(dom.Element element)
    : source = element.attributes['src']?.trim() ?? '',
      name = _name(element.attributes['alt'] ?? element.attributes['title']),
      width = _pixels(element.attributes['width']),
      height = _pixels(element.attributes['height']),
      link = _link(element),
      inline = _hasWordsBeside(element);

  final String source;

  /// What the lecturer called it. Null when that is only the name of a file.
  final String? name;

  /// How large it was on the lecturer's page.
  final double? width, height;

  /// Where a tap leads, when the picture is a link to something else.
  final String? link;

  /// It stands in a line of words, such as a formula.
  final bool inline;

  /// It only pushed something else around.
  bool get empty => source.isEmpty || (width ?? 9) <= 2 || (height ?? 9) <= 2;

  /// What it is called once it is saved.
  String fileName(String type) {
    final uri = source.startsWith('data:') ? null : Uri.tryParse(source);
    final last = uri?.pathSegments.lastOrNull ?? '';
    if (_pictureName.hasMatch(last)) return last;
    final kind = type.split('/').last.replaceFirst('jpeg', 'jpg');
    final words = name?.replaceAll(RegExp(r'[^\w\s-]', unicode: true), '');
    return '${words == null || words.trim().isEmpty ? 'Picture' : words.trim()}.$kind';
  }

  static final _pictureName = RegExp(
    r'\.(png|jpe?g|gif|webp|bmp)$',
    caseSensitive: false,
  );

  static String? _name(String? text) {
    final name = text?.trim() ?? '';
    return name.isEmpty ||
            RegExp(r'\.[a-z]{3,4}$', caseSensitive: false).hasMatch(name) ||
            RegExp(
              r'^(image|img|picture)\W*\d*$',
              caseSensitive: false,
            ).hasMatch(name)
        ? null
        : name;
  }

  static double? _pixels(String? value) {
    final size = double.tryParse(value?.replaceFirst('px', '').trim() ?? '');
    return size == null || !size.isFinite || size < 0 ? null : size;
  }

  static String? _link(dom.Element element) {
    for (dom.Element? at = element.parent; at != null; at = at.parent) {
      final href = at.localName == 'a' ? at.attributes['href']?.trim() : null;
      if (href == null || href.isEmpty) continue;
      final uri = Uri.tryParse(href);
      // A link to the same picture, only larger, is what the viewer is for.
      return uri == null || _pictureName.hasMatch(uri.path) ? null : href;
    }
    return null;
  }

  static const _blocks = {'p', 'div', 'li', 'td', 'th', 'blockquote', 'h3'};

  static bool _hasWordsBeside(dom.Element element) {
    dom.Element at = element;
    while (at.parent != null && !_blocks.contains(at.localName)) {
      at = at.parent!;
    }
    return at.text.trim().isNotEmpty;
  }
}

/// A picture out of a text, in its own proportions. Until it is there its
/// place is held; if it does not come, one small line says why and offers what
/// helps. A tap shows it large.
class LecturerPicture extends StatefulWidget {
  const LecturerPicture(
    this.picture, {
    super.key,
    required this.client,
    required this.onOpenLink,
  });

  final PictureInText picture;
  final AmathubaClient client;
  final void Function(String url) onOpenLink;

  @override
  State<LecturerPicture> createState() => _LecturerPictureState();
}

/// Larger than the screen can show, and too large to unpack.
const _mostPixels = 40e6, _mostPixelsJpeg = 120e6;

class _LecturerPictureState extends State<LecturerPicture> {
  late CourseFiles files = widget.client.courseFiles;

  /// What came, how large it is, and for which account.
  CourseFile? file;
  Size? size;
  Object? error;
  int? _account;
  int _asked = 0;
  ImageProvider? _shown;

  @override
  void initState() {
    super.initState();
    files.addListener(_changed);
    _load();
  }

  @override
  void didUpdateWidget(covariant LecturerPicture old) {
    super.didUpdateWidget(old);
    if (old.client == widget.client &&
        old.picture.source == widget.picture.source) {
      return;
    }
    files.removeListener(_changed);
    files = widget.client.courseFiles..addListener(_changed);
    _drop();
    _load();
  }

  @override
  void dispose() {
    files.removeListener(_changed);
    _asked++;
    _drop();
    super.dispose();
  }

  void _drop() {
    _shown?.evict();
    _shown = null;
    file = null;
    size = null;
    error = null;
  }

  void _changed() {
    if (!mounted) return;

    final left = _account != files.account;
    if (left && CourseAddress(widget.picture.source).kind.needsSignIn) {
      _account = files.account;
      _asked++;
      setState(() {
        _drop();
        error = const AmathubaException.of(Trouble.signIn);
      });
    } else if (error != null) {
      setState(() => error = null);
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.picture.empty) return;

    final asked = ++_asked;
    _account = files.account;
    CourseFile? came;
    Size? measured;
    Object? trouble;
    try {
      came = await files.picture(widget.picture.source);
      if (came.type != 'image/svg+xml') measured = await _measure(came);
    } catch (e) {
      trouble = e;
    }
    if (!mounted || asked != _asked) return;

    setState(() {
      file = trouble == null ? came : null;
      size = measured;
      error = trouble;
    });
  }

  /// Reads how large a picture is without unpacking it.
  static Future<Size> _measure(CourseFile file) async {
    final ui.ImageDescriptor about;
    final buffer = await ui.ImmutableBuffer.fromUint8List(file.bytes);
    try {
      about = await ui.ImageDescriptor.encoded(buffer);
    } catch (_) {
      throw const AmathubaException('This phone can’t show it.');
    } finally {
      buffer.dispose();
    }
    final size = Size(about.width.toDouble(), about.height.toDouble());
    about.dispose();
    if (size.width * size.height >
        (file.type == 'image/jpeg' ? _mostPixelsJpeg : _mostPixels)) {
      throw const AmathubaException('It is too big to show here.');
    }
    return size;
  }

  /// Large, to look at closely and to keep.
  void _open() {
    final picture = widget.picture;
    if (picture.link case final link?) return widget.onOpenLink(link);

    final files = this.files;
    unawaited(
      openCourseFile(
        context,
        client: widget.client,
        title: picture.name ?? 'Picture',
        load: () async {
          final file = await files.picture(picture.source);
          return RidgeDocument(
            bytes: file.bytes,
            name: picture.fileName(file.type),
            contentType: file.type,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final picture = widget.picture;
    if (picture.empty) return const SizedBox.shrink();
    return RidgeResize(alignment: Alignment.topLeft, child: _state(picture));
  }

  Widget _state(PictureInText picture) {
    if (error case final error?) {
      return _Missing(
        name: picture.name,
        error: error,
        onRetry: files.askAgain,
        onSignIn: () => signInAgain(context, widget.client),
      );
    }

    final file = this.file;
    if (file == null) return _place(picture);
    if (file.type == 'image/svg+xml') {
      return _frame(_drawing(file), opens: picture.link != null);
    }

    final natural = size!;
    if (natural.shortestSide <= 1) return const SizedBox.shrink();
    final ratio = natural.width / natural.height;
    final width =
        picture.width ??
        switch (picture.height) {
          final height? => height * ratio,
          null => natural.width,
        };
    final wanted = math.min(width, MediaQuery.sizeOf(context).width);
    final pixels = (wanted * MediaQuery.devicePixelRatioOf(context)).ceil();
    final shown = _shown = ResizeImage(
      MemoryImage(file.bytes),
      width: math.max(1, math.min(pixels, natural.width.round())),
    );
    return _frame(
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: AspectRatio(
          aspectRatio: ratio,
          child: Image(
            image: shown,
            fit: BoxFit.fill,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
            frameBuilder: (context, child, frame, immediate) => AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: immediate || context.reduceMotion
                  ? Duration.zero
                  : RidgeMotion.standard,
              child: child,
            ),
          ),
        ),
      ),
      // A symbol in a line of words has nothing more to show.
      opens: picture.link != null || math.max(width, natural.width) > 80,
    );
  }

  Widget _drawing(CourseFile file) => HtmlWidget(
    '<img src="data:image/svg+xml;base64,${base64Encode(file.bytes)}"'
    '${widget.picture.width == null ? '' : ' width="${widget.picture.width}"'}'
    '${widget.picture.height == null ? '' : ' height="${widget.picture.height}"'}>',
    onErrorBuilder: (_, _, _) => const SizedBox.shrink(),
  );

  Widget _frame(Widget child, {required bool opens}) {
    final picture = widget.picture;
    final paper = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(RidgeRadius.tag),
      // Diagrams and formulas are often dark ink on nothing, so at night they
      // keep a piece of paper behind them.
      child: ColoredBox(
        color: context.isNight ? Colors.white : Colors.transparent,
        child: child,
      ),
    );
    return Semantics(
      image: true,
      link: picture.link != null,
      button: opens && picture.link == null,
      label: picture.name ?? 'Picture',
      child: !opens
          ? paper
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _open,
              child: paper,
            ),
    );
  }

  /// As large as the picture will be, as far as the text says so.
  static Widget _place(PictureInText picture) {
    final (width, height) = (picture.width, picture.height);
    return Semantics(
      label: 'Loading a picture',
      child: width != null && height != null
          ? ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: AspectRatio(
                aspectRatio: width / height,
                child: const SkeletonBlock(height: double.infinity),
              ),
            )
          : picture.inline
          ? SkeletonBlock(width: width ?? 72, height: height ?? 20)
          : SkeletonBlock(
              width: width ?? double.infinity,
              height: height ?? 120,
              radius: RidgeRadius.control,
            ),
    );
  }
}

/// One small line in place of a picture that did not come.
class _Missing extends StatelessWidget {
  const _Missing({
    required this.name,
    required this.error,
    required this.onRetry,
    required this.onSignIn,
  });

  final String? name;
  final Object error;
  final VoidCallback onRetry, onSignIn;

  @override
  Widget build(BuildContext context) {
    final trouble = troubleOf(error);
    final what = name == null
        ? 'A picture here didn’t load.'
        : 'The picture “$name” didn’t load.';
    final why = switch (trouble) {
      Trouble.superseded => what,
      Trouble.gone =>
        name == null
            ? 'This picture is no longer on Amathuba.'
            : 'The picture “$name” is no longer on Amathuba.',
      _ => '$what ${learningError(error)}',
    };
    return Semantics(
      container: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: RidgeSpace.m,
        children: [
          Text(why, style: context.type.meta),
          switch (trouble) {
            Trouble.signIn => RidgeButton(
              label: 'Sign in to Amathuba again',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: onSignIn,
            ),
            // Asking again brings nothing else.
            Trouble.other || Trouble.gone => const SizedBox.shrink(),
            _ => RidgeButton(
              label: 'Try again',
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: onRetry,
            ),
          },
        ],
      ),
    );
  }
}
