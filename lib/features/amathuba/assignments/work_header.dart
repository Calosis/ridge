import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../core/campus_clock.dart' show campusDays;
import '../../../data/amathuba/assignment_deadline.dart';
import '../../../data/portal/student_models.dart' show uctTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'work_picture.dart';

/// What an assignment's page says first, and how it breaks into lines.
@visibleForTesting
class WorkAnswer {
  const WorkAnswer(this.line, {this.time, this.left, this.note});

  factory WorkAnswer.of(
    AmathubaAssignment assignment,
    AssignmentReceipt? receipt,
    DateTime now, {
    bool marked = false,
  }) {
    final since = receipt?.date;
    final plain = since == null ? null : plainDeadline(since, now);
    // The day of a receipt is said in full.
    final when = plain != null && RegExp(r'^\d').hasMatch(plain)
        ? fullDeadline(since!, now)
        : plain;
    if (marked) {
      return WorkAnswer(
        'Marked',
        note: plain == null || receipt?.state != ReceiptState.submitted
            ? null
            : 'Handed in ${inSentence(plain)}',
      );
    }
    if (receipt?.settled ?? false) {
      return WorkAnswer(
        receipt!.state == ReceiptState.submitted ? 'Handed in' : 'Completed',
        note: when,
      );
    }

    final due = assignment.due;
    if (due == null) return const WorkAnswer('No due date');
    final past = uctTime(due).isBefore(now);
    final answer =
        '${past ? 'Was due' : 'Due'} ${inSentence(plainDeadline(due, now))}';
    final time = answer.lastIndexOf(' ');
    final left = past ? null : timeLeft(due, now);
    return WorkAnswer(
      answer.substring(0, time),
      time: answer.substring(time + 1),
      left: left == null ? null : '${left.value} ${left.unit} left',
      // A date that is further away than its weekday says.
      note: !past && RegExp(r'\d').hasMatch(answer.substring(0, time))
          ? campusDays[uctTime(due).weekday - 1]
          : null,
    );
  }

  /// "Due tomorrow," or "Handed in".
  final String line;

  /// "23:59", which belongs to a deadline only.
  final String? time;
  final String? left, note;
}

/// The answer of an assignment's page, under its title and on the wall over
/// the desk: the deadline, or that it is handed in or marked.
///
/// Gives [RidgePage] both the words and the picture that goes with them.
class WorkHeader {
  WorkHeader._({required this.words, required this.scene});

  factory WorkHeader.of(
    BuildContext context, {
    required AmathubaAssignment assignment,
    required AssignmentReceipt? receipt,
    required bool marked,
    required WorkSheet sheet,
    required String? seed,
    required DateTime now,
  }) {
    final ink = seed == null
        ? context.rc.ink
        : context.rc.coursePaint(seed).onSolid;
    final gutters = ridgeGutters(context);
    final width = MediaQuery.sizeOf(context).width;
    final room = math.max(0.0, width - gutters.horizontal);
    // As large as the title over it.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final due = assignment.due;
    final scale = WorkPicture.scaleFor(width);
    // Beside the window there is room for a narrower column.
    final beside =
        !context.window.short && scaler.scale(1) <= 1.2 && room >= 330;
    final column = beside ? room - 158 * scale : room;
    TextStyle figure(double size) =>
        context.type.figure(size).copyWith(color: ink);
    Size sizeOf(InlineSpan text) =>
        measureWords(context, text, width: column, scaler: scaler);
    // The largest size at which [text] takes one line.
    double fit(String text, List<double> sizes) => sizes.firstWhere(
      (size) =>
          sizeOf(TextSpan(text: text, style: figure(size))).height <
          scaler.scale(size) * 1.7,
      orElse: () => sizes.last,
    );

    final answer = WorkAnswer.of(assignment, receipt, now, marked: marked);
    final line = answer.line;
    final whole = [line, ?answer.time].join(' ');
    final past = due != null && uctTime(due).isBefore(now);
    final TextSpan big;
    if (answer.time case final time? when beside) {
      // The time is largest, on a line of its own.
      big = TextSpan(
        children: [
          TextSpan(
            text: '$line\n',
            style: figure(
              fit(line, past ? const [26, 24, 22] : const [30, 28, 26, 24]),
            ).copyWith(height: 1.15),
          ),
          TextSpan(
            text: time,
            style: figure(past ? 40 : 54).copyWith(height: 1.02),
          ),
        ],
      );
    } else {
      final fits =
          sizeOf(TextSpan(text: whole, style: figure(26))).height <
          scaler.scale(26) * 1.7;
      big = TextSpan(
        text: fits || answer.time == null ? whole : '$line\n${answer.time}',
        style: figure(beside ? fit(line, const [40, 36, 32, 28]) : 26)
            .copyWith(height: 1.1),
      );
    }

    final small = context.type.label.copyWith(color: ink);
    TextSpan rest(String between) => TextSpan(
      children: [
        if (answer.left case final left?)
          TextSpan(
            text: left,
            style: context.type.heading.copyWith(color: ink),
          ),
        if (answer.note case final note?)
          TextSpan(text: answer.left == null ? note : '$between$note'),
      ],
      style: small,
    );
    final oneLine = sizeOf(rest(' · ')).height < scaler.scale(34);
    final detail = answer.left == null && answer.note == null
        ? null
        : rest(oneLine ? ' · ' : '\n');
    final bigSize = sizeOf(big);
    final detailSize = detail == null ? Size.zero : sizeOf(detail);
    // Air under the title, so that one of the two leads.
    const above = 18.0, between = 6.0;
    final height =
        above +
        bigSize.height +
        (detail == null ? 0 : between + detailSize.height) +
        // Lines are rounded up when they are laid out.
        2;
    // The desk is only worth it where enough of the page stays in sight.
    final screen = MediaQuery.sizeOf(context).height;
    final title = measureWords(
      context,
      TextSpan(text: assignment.name, style: figure(22)),
      width: room,
      scaler: scaler,
    );
    final below =
        screen -
        MediaQuery.paddingOf(context).top -
        64 -
        title.height -
        height -
        WorkPicture.deskFor(width);
    return WorkHeader._(
      words: PreferredSize(
        preferredSize: Size.fromHeight(height),
        child: Padding(
          padding: const EdgeInsets.only(top: above),
          child: Semantics(
            container: true,
            // Said aloud when Amathuba's answer changes it.
            liveRegion: receipt?.settled ?? false,
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: between,
                children: [
                  SizedBox(
                    width: column,
                    child: Text.rich(big, textScaler: scaler),
                  ),
                  if (detail != null)
                    SizedBox(
                      width: column,
                      child: Text.rich(detail, textScaler: scaler),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      scene: seed == null || below < 330 * scaler.scale(1)
          ? null
          : RidgeHeaderScene(
              // As high for short words as for a deadline, so that the page
              // stays where it is when Amathuba's answer arrives.
              height:
                  WorkPicture.deskFor(width) +
                  math.max(10 * scale, 150 * math.min(scale, 1.1) - height),
              builder: (context, clear) => WorkPicture(
                course: seed,
                sheet: sheet,
                at: due,
                scale: scale,
                calm: Size(
                  gutters.left + math.max(bigSize.width, detailSize.width),
                  clear - 14,
                ),
                // The title reaches across, the deadline does not.
                clear: clear - 14 - height,
                framed: false,
              ),
            ),
    );
  }

  final PreferredSizeWidget words;

  /// Without a course there is no wall in its pigment.
  final RidgeHeaderScene? scene;
}
