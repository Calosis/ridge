import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/amathuba/amathuba_overview.dart';
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/subjects/course_scene.dart';
import '../../../ui/ridge_components.dart';
import '../course_labels.dart';
import '../learning_course_components.dart';
import '../news/news_plan.dart' show bareNumberNote, isBareNumber;
import 'mark_book.dart';
import 'mark_row.dart';
import 'mark_scene.dart';

/// The newest mark of all courses, large in the world of its own.
class LatestMark extends StatelessWidget {
  const LatestMark({
    super.key,
    required this.mark,
    required this.now,
    required this.onOpen,
  });

  final AmathubaReleasedMark mark;

  /// Campus time.
  final DateTime now;
  final VoidCallback onOpen;

  /// How much of the course's world shows under the words.
  static const _picture = 104.0;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final label = courseLabel(mark.update.course);
    final seed = label.code.isEmpty ? label.title : label.code;
    final paint = context.rc.coursePaint(seed);
    final grade = mark.grade.value;
    final name = grade == null ? mark.update.message : titleOf(grade);
    final percentage = grade?.percentage;
    final value = grade?.value.trim() ?? '';
    final figure = percentage != null
        ? percentText(percentage)
        : value.isEmpty
        ? null
        : value;
    final points = grade == null ? null : pointsOf(grade);
    final bare = isBareNumber(value);
    final date = mark.update.date;
    final failed = grade == null && mark.grade.trouble != null;

    return RidgeCover(
      paint: paint,
      seed: seed,
      onTap: onOpen,
      padding: EdgeInsets.zero,
      semanticLabel: [
        'Latest mark',
        name,
        if (grade != null) grade.value,
        label.title,
        if (date != null) plainDeadline(date, now),
        if (bare) bareNumberNote,
        if (failed) 'This mark didn’t load. Open it to try again.',
      ].join(', '),
      child: LayoutBuilder(
        builder: (context, box) {
          final room = box.maxWidth - 40;
          final large = largeText(context);
          final number = type.figure(
            figure != null && percentage == null && figure.length > 6 ? 32 : 60,
          );
          final under = type.meta.copyWith(color: paint.onSolid2);
          final heading = type.heading.copyWith(color: paint.onSolid);
          final facts = [
            if (date != null) plainDeadline(date, now),
            seed,
          ].join(' · ');
          double tall(String text, TextStyle style) =>
              measureText(context, text, style, room).height;
          final words =
              18 +
              tall('Latest mark', type.micro) +
              (figure == null ? 6 : tall(figure, number)) +
              math.min(tall(name, heading), tall('A\nA\nA', heading)) +
              4 +
              tall(facts, under) +
              (bare ? tall(bareNumberNote, under) : 0) +
              (failed ? 4 + tall(_retry, under) : 0) +
              10;
          return SizedBox(
            height: words + (large ? _picture * .8 : _picture),
            child: Stack(
              children: [
                Positioned.fill(child: CourseScene(seed, words: words)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Latest mark',
                        style: type.micro.copyWith(color: paint.onSolid2),
                      ),
                      if (figure == null)
                        const SizedBox(height: 6)
                      else
                        Text.rich(
                          TextSpan(
                            text: figure,
                            children: [
                              if (points != null && !large)
                                TextSpan(text: '\u2002$points', style: heading),
                            ],
                          ),
                          style: number.copyWith(color: paint.onSolid),
                        ),
                      Text(
                        name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: heading,
                      ),
                      const SizedBox(height: 4),
                      Text(facts, style: under),
                      if (bare) Text(bareNumberNote, style: under),
                      if (failed) ...[
                        const SizedBox(height: 4),
                        Text(
                          _retry,
                          style: type.meta.copyWith(color: paint.onSolid),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static const _retry = 'This mark didn’t load. Open it to try again.';
}
