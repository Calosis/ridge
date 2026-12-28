import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/post/post_paper.dart';
import '../../../ui/landscape/subjects/subject_piece.dart';
import '../../../ui/ridge_components.dart';
import '../../today/tiles/tile_frame.dart';
import '../course_labels.dart';
import '../learning_course_components.dart' show largeText;
import '../marks/mark_book.dart' show percentText;
import '../marks/mark_row.dart' show hasFeedback, pointsOf, titleOf;
import 'news_plan.dart';
import 'whole_words.dart';

/// The first thing in "What's new", large enough to read in passing: a letter
/// out of its envelope, or a mark on the sheet that came back.
class NewsLead extends StatefulWidget {
  const NewsLead({
    super.key,
    required this.update,
    required this.now,
    required this.isNew,
    required this.onOpen,
    this.grade,
    this.arrives = false,
  });

  final AmathubaUpdate update;

  /// Campus time.
  final DateTime now;
  final bool isNew;
  final VoidCallback onOpen;

  /// The mark, once it has loaded.
  final AmathubaGrade? grade;

  /// It came while the page was open, and slides out of its envelope once.
  final bool arrives;

  @override
  State<NewsLead> createState() => _NewsLeadState();
}

class _NewsLeadState extends State<NewsLead>
    with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: widget.arrives ? 0 : 1,
  );
  late final _out = CurvedAnimation(
    parent: _slide,
    // The envelope is there first.
    curve: const Interval(.2, 1, curve: RidgeMotion.curve),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_slide.value == 1 || _slide.isAnimating) return;
    context.reduceMotion ? _slide.value = 1 : _slide.forward();
  }

  @override
  void dispose() {
    _out.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final NewsLead(:update, :now, :isNew, :grade) = widget;
    final kind = NewsKind.of(update);
    final course = courseLabel(update.course);
    final seed = course.code.isEmpty ? course.title : course.code;
    final paint = context.rc.coursePaint(seed);
    final title = grade == null ? newsTitle(update) : titleOf(grade);
    final about = [
      kind.word,
      if (update.date case final date?) newsDay(date, now),
    ].join(' · ');
    final value = givenMark(grade);
    final large = largeText(context);
    final figure = switch (grade?.percentage) {
      final percentage? => percentText(percentage),
      null when value.isNotEmpty => value,
      null => null,
    };
    final points = grade == null ? null : pointsOf(grade);
    final feedback = grade != null && hasFeedback(grade)
        ? firstSentence(discussionPreview(grade.feedback!))
        : null;

    return RidgePress(
      onTap: widget.onOpen,
      depth: .985,
      focusRadius: RidgeRadius.card,
      label: [
        if (isNew) 'New',
        about,
        title,
        if (value.isNotEmpty) value,
        if (isBareNumber(value)) bareNumberNote,
        if (course.code.isNotEmpty) course.code,
        if (course.title.isNotEmpty) course.title,
        if (feedback != null) 'Feedback: $feedback',
      ].join('. '),
      child: RepaintBoundary(
        child: PostPaper(
          kind: kind == NewsKind.letter ? PostKind.letter : PostKind.folder,
          paint: paint,
          out: _out,
          sheet: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Large words don't share their line with it.
                if (isNew && large) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: RidgeTag('New', color: context.rc.link),
                  ),
                  const SizedBox(height: RidgeSpace.s),
                ],
                Row(
                  children: [
                    if (isNew && !large) ...[
                      RidgeTag('New', color: context.rc.link),
                      const SizedBox(width: RidgeSpace.s),
                    ],
                    Expanded(child: WholeWords(about, style: type.meta)),
                    const SizedBox(width: RidgeSpace.s),
                    const TileArrow(),
                  ],
                ),
                const SizedBox(height: TileFrame.under),
                if (figure != null) ...[
                  if (grade?.percentage == null)
                    WholeWords(
                      figure,
                      style: type.figure(figure.length > 6 ? 34 : 60),
                    )
                  else
                    // Smaller rather than broken, however large the text is.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text.rich(
                        TextSpan(
                          text: figure,
                          style: type.figure(60),
                          children: [
                            if (points != null)
                              TextSpan(
                                text: large ? '\n$points' : ' $points',
                                style: type.heading,
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: TileFrame.beside),
                ],
                WholeWords(title, style: type.heading),
                if (isBareNumber(value)) ...[
                  const SizedBox(height: 4),
                  Text(bareNumberNote, style: type.meta),
                ],
                if (feedback != null) ...[
                  const SizedBox(height: RidgeSpace.s),
                  _Feedback(feedback),
                ],
              ],
            ),
          ),
          sender: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (course.code.isNotEmpty)
                        Text(
                          course.code,
                          style: type.meta.copyWith(color: paint.onSolid2),
                        ),
                      WholeWords(
                        course.title.isEmpty ? 'Amathuba' : course.title,
                        style: type.label.copyWith(color: paint.onSolid),
                      ),
                    ],
                  ),
                ),
                if (seed.isNotEmpty && SubjectPiece.fits(context)) ...[
                  const SizedBox(width: RidgeSpace.m),
                  CourseSticker(seed, edge: paint.onSolid),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the lecturer wrote first, if it stands whole on two lines. A longer
/// sentence is on the page behind it, and this only says that there is one.
class _Feedback extends StatelessWidget {
  const _Feedback(this.sentence);

  final String sentence;

  @override
  Widget build(BuildContext context) {
    final style = context.type.body.copyWith(color: context.rc.ink2);
    final quote = '“$sentence”';
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: quote, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 2,
        )..layout(maxWidth: box.maxWidth);
        final whole = !painter.didExceedMaxLines;
        painter.dispose();
        return Text(whole ? quote : 'With feedback', style: style);
      },
    );
  }
}
