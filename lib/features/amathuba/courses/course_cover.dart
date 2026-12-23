import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:transition_lab/transition_lab.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_navigation.dart';
import '../course_labels.dart';
import '../course_pins.dart';

/// Tall enough for four lines of title at the reader's text size.
double courseCoverHeight(BuildContext context) =>
    46 + MediaQuery.textScalerOf(context).scale(122);

/// Opens [page] out of the cover or row that was touched.
///
/// Pulling the page down refreshes it, so the route's own pull is off. iOS
/// keeps its usual page with the edge swipe.
Future<T?> pushFromCover<T>(BuildContext context, Object tag, Widget page) =>
    context.reduceMotion || Theme.of(context).platform == TargetPlatform.iOS
    ? ridgePush<T>(context, page)
    : Navigator.of(context)
          .push(_CoverRoute<T>(tag: tag, builder: (_) => page));

class _CoverRoute<T> extends ZoomPageRoute<T> {
  _CoverRoute({required super.tag, required super.builder});

  @override
  bool get popGestureEnabled => false;
}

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

/// A course as an object: its name on its own stretch of the ridge.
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
    return ZoomSource(
      tag: tag,
      borderRadius: RidgeRadius.card,
      child: Stack(
        children: [
          Positioned.fill(
            child: RidgeCover(
              paint: paint,
              seed: courseSeed(course),
              onTap: onOpen,
              onLongPress: () => toggleCoursePin(context, course),
              semanticLabel: [
                title,
                if (code.isNotEmpty) code,
                ?news,
                if (pinned) 'Pinned',
              ].join(', '),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => Text(
                        title,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: _titleStyle(
                          context,
                          title,
                          box.maxWidth,
                        ).copyWith(color: paint.onSolid),
                      ),
                    ),
                  ),
                  const SizedBox(height: RidgeSpace.s),
                  Padding(
                    padding: EdgeInsets.only(right: pinButton ? 30 : 0),
                    child: Row(
                      children: [
                        if (pinned && !pinButton) ...[
                          const Icon(PhosphorIconsFill.pushPin, size: 13),
                          const SizedBox(width: 5),
                        ],
                        Expanded(
                          child: Text(
                            code.isEmpty ? '${course.year ?? ''}' : code,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.type.code.copyWith(
                              color: paint.onSolid2,
                            ),
                          ),
                        ),
                        if (news case final news?)
                          Text(
                            news,
                            style: context.type.micro.copyWith(
                              color: paint.onSolid,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (pinButton)
            Positioned(
              right: 4,
              bottom: 3,
              child: CoursePinButton(course: course, onPaint: true),
            ),
        ],
      ),
    );
  }
}

/// The largest style in which the longest word of [title] stays in one piece.
TextStyle _titleStyle(BuildContext context, String title, double room) {
  double longestWord(TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: title, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.minIntrinsicWidth;
    painter.dispose();
    return width;
  }

  final large = context.type.heading;
  if (longestWord(large) <= room) return large;
  final small = context.type.lead;
  final width = longestWord(small);
  return width <= room
      ? small
      // design: a very long word shrinks until it stays in one piece
      : small.copyWith(fontSize: small.fontSize! * room / width * .98);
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
