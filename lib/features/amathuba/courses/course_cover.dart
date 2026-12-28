import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:transition_lab/transition_lab.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/subjects/course_scene.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../../../ui/ridge_zoom.dart';
import '../course_labels.dart';
import '../course_pins.dart';

/// The picture of a cover, and above it the code and the title: three lines of
/// it, or four small ones.
const _picture = 106.0;
double _words(BuildContext context) =>
    26 + MediaQuery.textScalerOf(context).scale(95);

double courseCoverHeight(BuildContext context) => _words(context) + _picture;

/// Opens [page] out of the cover or row that was touched.
///
/// Pulling the page down refreshes it, so the route's own pull is off. iOS
/// keeps its usual page with the edge swipe.
Future<T?> pushFromCover<T>(BuildContext context, Object tag, Widget page) =>
    context.reduceMotion || Theme.of(context).platform == TargetPlatform.iOS
    ? ridgePush<T>(context, page)
    : Navigator.of(
        context,
      ).push(RidgeZoomRoute<T>(tag: tag, pulls: false, builder: (_) => page));

/// Pins or unpins [course] and says what that did.
Future<void> toggleCoursePin(
  BuildContext context,
  AmathubaCourse course,
) async {
  HapticFeedback.selectionClick();
  final pins = CoursePins.instance;
  final pinning = !pins.contains(course);
  final saved = await pins.toggle(course);
  if (!context.mounted) return;
  showRidgeToast(
    context,
    !saved
        ? 'Not saved. This lasts until you close Ridge.'
        : pinning
        ? 'Pinned to the top.'
        : 'Unpinned.',
    icon: pinning
        ? PhosphorIconsFill.pushPin
        : PhosphorIconsRegular.pushPinSlash,
  );
}

/// A course as an object: its name on the wall, and below it the world of its
/// subject. The page of the course has the same picture in its header.
class CourseCover extends StatelessWidget {
  const CourseCover({
    super.key,
    required this.course,
    required this.tag,
    required this.onOpen,
    this.news,
    this.pinButton = false,
  });

  final AmathubaCourse course;

  /// The page grows out of this cover. Unique on the screen.
  final Object tag;
  final VoidCallback onOpen;

  /// What waits inside, such as "5 new".
  final String? news;

  /// Shows the pin as a control. Holding the cover always works.
  final bool pinButton;

  @override
  Widget build(BuildContext context) {
    final paint = coursePaintOf(context, course);
    final code = learningCourseCode(course);
    final title = learningCourseTitle(course);
    final pinned = CoursePins.instance.contains(course);
    final words = _words(context);
    return ZoomSource(
      tag: tag,
      borderRadius: RidgeRadius.card,
      child: Stack(
        children: [
          Positioned.fill(
            child: RidgePress(
              onTap: onOpen,
              onLongPress: () => toggleCoursePin(context, course),
              label: [
                title,
                if (code.isNotEmpty) code,
                ?news,
                if (pinned) 'Pinned',
              ].join(', '),
              focusRadius: RidgeRadius.card,
              child: ClipPath(
                clipper: ShapeBorderClipper(
                  shape: ridgeShape(RidgeRadius.card),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CourseScene(courseSeed(course), words: words),
                    Positioned(
                      left: RidgeSpace.l,
                      right: 12,
                      top: 14,
                      height: words - 14,
                      child: _Words(
                        tag: tag,
                        child: _face(context, paint, code, title, pinned),
                      ),
                    ),
                    if (news case final news?)
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: _Words(tag: tag, child: _News(news)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (pinButton)
            Positioned(
              right: 2,
              top: 1,
              child: CoursePinButton(course: course, onPaint: true),
            ),
        ],
      ),
    );
  }

  Widget _face(
    BuildContext context,
    RidgePaint paint,
    String code,
    String title,
    bool pinned,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: EdgeInsets.only(right: pinButton ? 30 : 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                code.isEmpty ? '${course.year ?? ''}' : code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.code.copyWith(color: paint.onSolid2),
              ),
            ),
            if (pinned && !pinButton)
              Icon(PhosphorIconsFill.pushPin, size: 14, color: paint.onSolid),
          ],
        ),
      ),
      const SizedBox(height: 3),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) {
            final (style, lines) = _titleStyle(context, title, box.biggest);
            return Text(
              title,
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: paint.onSolid),
            );
          },
        ),
      ),
    ],
  );
}

/// The words of a cover. On the way to its page and back only the place moves:
/// they are gone before the title of the page can be read, so that nobody sees
/// two titles on top of each other.
class _Words extends StatelessWidget {
  const _Words({required this.tag, required this.child});

  final Object tag;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The route shows the cover once more while the page fades in over it.
    final route = ModalRoute.of(context);
    if (route is! ZoomPageRoute || route.tag != tag) return child;
    final way = route.animation!;
    return AnimatedBuilder(
      animation: way,
      builder: (context, child) {
        final t = way.value;
        final gone = way.status == AnimationStatus.reverse
            ? t * t * t
            : Curves.easeOutCubic.transform(t);
        return Opacity(opacity: (1 - gone / .1).clamp(0, 1), child: child);
      },
      child: child,
    );
  }
}

/// What is new, on a slip of paper that lies on the picture.
class _News extends StatelessWidget {
  const _News(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: const StadiumBorder(),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(text, style: context.type.micro.copyWith(color: c.ink)),
      ),
    );
  }
}

/// The largest style in which all of [title] shows and its longest word stays
/// in one piece, and how many lines there are for it.
(TextStyle, int) _titleStyle(BuildContext context, String title, Size room) {
  final scaler = MediaQuery.textScalerOf(context);
  ({double word, double height, int lines}) measure(TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: title, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout();
    // Before it is laid out in the room, where a long word is broken.
    final word = painter.minIntrinsicWidth;
    painter.layout(maxWidth: room.width);
    final measured = (
      word: word,
      height: painter.height,
      lines: (room.height / painter.preferredLineHeight).floor(),
    );
    painter.dispose();
    return measured;
  }

  /// [style], or smaller until the longest word is in one piece. Letters don't
  /// shrink exactly with their size, so it is measured again.
  TextStyle fitted(TextStyle style) {
    var fits = style;
    for (var i = 0; i < 4; i++) {
      final word = measure(fits).word;
      if (word <= room.width) break;
      // design: a very long word shrinks until it stays in one piece
      fits = fits.copyWith(fontSize: fits.fontSize! * room.width / word * .99);
    }
    return fits;
  }

  final large = fitted(context.type.heading), at = measure(large);
  if (large.fontSize! >= 17 && at.height <= room.height) {
    return (large, at.lines);
  }
  final small = fitted(context.type.lead);
  return (small, measure(small).lines);
}

/// Two covers side by side on a phone, more with more room, and one when the
/// text is too large for two.
class CourseGrid extends StatelessWidget {
  const CourseGrid({super.key, required this.children});

  static const _most = 6;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Two on every phone. With more room a cover is wide enough for its code,
      // its news and its pin on one line.
      final width = switch (box.maxWidth) {
        < 520 => 148.0,
        < 1000 => 168.0,
        _ => 184.0,
      };
      // One pinned course is the same size as a cover among many.
      final fits =
          (box.maxWidth + RidgeSpace.m) ~/
          (MediaQuery.textScalerOf(context).scale(width) + RidgeSpace.m);
      return RidgeColumns(
        minWidth: width,
        maxColumns: _most,
        children: [
          for (final child in children)
            SizedBox(
              key: child.key,
              height: courseCoverHeight(context),
              child: child,
            ),
          for (var i = children.length; i < fits.clamp(1, _most); i++)
            const SizedBox.shrink(),
        ],
      );
    },
  );
}

/// How many things a course reports as new. Null when it reports nothing.
String? courseNews(AmathubaCourse course, {bool discussionsOnly = false}) {
  final count =
      (course.discussionUpdates ?? 0) +
      (discussionsOnly ? 0 : course.assignmentUpdates ?? 0);
  return count > 0 ? '$count new' : null;
}

class CoursePinButton extends StatelessWidget {
  const CoursePinButton({
    super.key,
    required this.course,
    this.onPaint = false,
  });

  final AmathubaCourse course;
  final bool onPaint;

  @override
  Widget build(BuildContext context) {
    final pinned = CoursePins.instance.contains(course);
    final title = learningCourseTitle(course);
    return RidgeRoundButton(
      icon: pinned ? PhosphorIconsFill.pushPin : PhosphorIconsRegular.pushPin,
      label: pinned ? 'Unpin $title' : 'Pin $title',
      color: onPaint
          ? coursePaintOf(context, course).onSolid
          : pinned
          ? context.rc.link
          : context.rc.ink3,
      background: Colors.transparent,
      onTap: () => toggleCoursePin(context, course),
    );
  }
}
