import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/learning_api.dart';
import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/study/mark_outlook.dart';
import '../../../data/study/mark_plan.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../study/study_entries.dart';
import '../course_labels.dart';
import '../learning_course_components.dart';
import '../marks/mark_book.dart';
import '../marks/mark_page.dart';
import '../marks/mark_row.dart';
import '../marks/mark_scene.dart' show EvenText;
import '../marks/marks_climb.dart';
import '../marks/marks_none.dart';
import '../marks/marks_range.dart';

export '../marks/mark_book.dart' show percentText, unweightedAverage;
export '../marks/mark_page.dart' show AmathubaGradeLoadPage, UpdateLook;

/// The marks of a course: how it stands as far as that is known, what the rest
/// has to be, and then every mark on a row of its own.
class CourseMarks extends StatefulWidget {
  const CourseMarks({
    super.key,
    required this.grades,
    required this.enabled,
    this.course,
    this.store,
  });

  final List<AmathubaGrade> grades;
  final bool enabled;
  final AmathubaCourse? course;
  final CampusStore? store;

  @override
  State<CourseMarks> createState() => _CourseMarksState();
}

class _CourseMarksState extends State<CourseMarks> {
  String query = '';
  bool searching = false;
  bool feedbackOnly = false;

  /// Marks that were opened here. For the rest of Ridge an update stays new
  /// until it is opened from the updates.
  final _opened = <String>{};

  @override
  void initState() {
    super.initState();
    widget.store?.study.marks.open();
  }

  /// The mark that is still needed. It also works with marks the student types,
  /// so before the first one and in a course that releases none.
  Widget? get _need => switch ((widget.store, widget.course)) {
    (final store?, final course?) => Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.m),
      child: WhatDoINeedCard(
        store: store,
        course: course,
        grades: widget.grades,
      ),
    ),
    _ => null,
  };

  MarkPlan? get _plan => switch ((widget.store, widget.course)) {
    (final store?, final course?) => store.study.marks.forCourse(
      course.id,
      learningCourseCode(course),
    ),
    _ => null,
  };

  /// What the bell knows already. Nobody is asked for it here.
  Map<String, MarkNews> get _news => {
    for (final notice in widget.store?.notices.all ?? const [])
      if (notice.item case AmathubaUpdate(gradeId: final id?))
        id: (date: notice.date, fresh: notice.unread && !_opened.contains(id)),
  };

  @override
  Widget build(BuildContext context) => switch (widget.store) {
    null => _page(context),
    final store => ListenableBuilder(
      listenable: Listenable.merge([store.study.marks, store.notices]),
      builder: (context, _) => _page(context),
    ),
  };

  Widget _page(BuildContext context) {
    final course = widget.course, plan = _plan;
    final paint = course == null
        ? context.rc.coursePaint('')
        : coursePaintOf(context, course);
    final book = MarkBook(widget.grades, plan: plan, news: _news);
    final outlook = book.outlook;
    // Weights alone say nothing about marks that nobody has placed yet.
    final climbs =
        outlook != null && (outlook.soFar != null || book.numbers.isEmpty);

    if (book.marks.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (outlook?.soFar != null)
            MarksClimb(
              outlook: outlook!,
              target: plan!.target,
              pigment: paint.solid,
            )
          else
            MarksNone(enabled: widget.enabled, pigment: paint.solid),
          ?_need,
          if (outlook != null) ...[
            const RidgeSection('What counts'),
            ..._parts(context, book, paint),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (climbs)
          MarksClimb(
            outlook: outlook,
            target: plan!.target,
            pigment: paint.solid,
          )
        else if (book.numbers.isNotEmpty)
          MarksRange(
            book: book,
            pigment: paint.solid,
            course: course == null ? '' : learningCourseCode(course),
          )
        else
          CourseAnswer(
            '${book.marks.length} '
            '${book.marks.length == 1 ? 'mark' : 'marks'} released',
          ),
        ?_need,
        ..._list(context, book, paint),
      ],
    );
  }

  List<Widget> _list(BuildContext context, MarkBook book, RidgePaint paint) {
    final withFeedback = book.marks
        .where((mark) => hasFeedback(mark.grade))
        .length;
    final filtered = feedbackOnly || query.trim().isNotEmpty;
    final visible = [
      for (final mark in book.marks)
        if ((!feedbackOnly || hasFeedback(mark.grade)) &&
            learningMatches(query, [mark.grade.name]))
          mark,
    ];
    return [
      RidgeSection(
        'All marks',
        trailing: book.marks.length < 2
            ? null
            : RidgeRoundButton(
                icon: searching
                    ? PhosphorIconsRegular.x
                    : PhosphorIconsRegular.magnifyingGlass,
                label: searching ? 'Close search' : 'Search marks',
                onTap: () => setState(() {
                  searching = !searching;
                  query = '';
                }),
              ),
      ),
      if (searching)
        Padding(
          padding: const EdgeInsets.only(
            top: RidgeSpace.xs,
            bottom: RidgeSpace.m,
          ),
          child: RidgeSearchField(
            hint: 'Search marks',
            autofocus: true,
            onChanged: (value) => setState(() => query = value),
          ),
        ),
      if (withFeedback > 0 && withFeedback < book.marks.length || feedbackOnly)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: Align(
            alignment: Alignment.centerLeft,
            child: RidgeChip(
              'With feedback',
              selected: feedbackOnly,
              count: withFeedback,
              onSelected: () => setState(() => feedbackOnly = !feedbackOnly),
            ),
          ),
        ),
      if (visible.isEmpty)
        const RidgeEmpty(
          title: 'No marks match',
          message: 'Try another word, or turn off the feedback filter.',
          compact: true,
        )
      else if (book.outlook == null || filtered)
        _group(context, visible, paint)
      else
        ..._parts(context, book, paint),
    ];
  }

  Widget _group(BuildContext context, List<BookMark> marks, RidgePaint paint) =>
      RidgeGroup(
        inset: MarkRowFrame.inset,
        children: [for (final mark in marks) _row(context, mark, paint)],
      );

  Widget _row(
    BuildContext context,
    BookMark mark,
    RidgePaint paint, {
    bool within = false,
  }) => MarkRow(
    within: within,
    key: ValueKey(mark.id),
    mark: mark,
    color: paint.tone,
    now: ClockScope.now(context),
    fresh: mark.fresh,
    selected: RidgeListDetail.selected(context) == mark.id,
    onTap: () {
      if (mark.fresh) setState(() => _opened.add(mark.id));
      RidgeListDetail.open(
        context,
        MarkPage(mark: mark, course: widget.course),
        id: mark.id,
      );
    },
  );

  /// The parts of the course with their weights, each with its marks, and then
  /// the marks that belong to none of them.
  List<Widget> _parts(BuildContext context, MarkBook book, RidgePaint paint) {
    final placed = <String>{};
    final rows = <Widget>[];
    for (final part in book.outlook!.parts) {
      final marks = [
        for (final mark in book.marks)
          if (identical(mark.part, part) && placed.add(mark.id)) mark,
      ];
      // One mark is the part itself.
      if (marks.length == 1 && part.part.marks.length == 1) {
        rows.add(_row(context, marks.single, paint));
        continue;
      }
      rows
        ..add(
          _PartRow(
            part: part,
            color: paint.tone,
            onTap: () => _openNeed(context),
          ),
        )
        ..addAll([
          for (final mark in marks) _row(context, mark, paint, within: true),
        ]);
    }
    final loose = [
      for (final mark in book.marks)
        if (!placed.contains(mark.id)) mark,
    ];
    return [
      if (rows.isNotEmpty)
        RidgeGroup(inset: MarkRowFrame.inset, children: rows),
      if (loose.isNotEmpty) ...[
        const RidgeSection('Not in your weights'),
        _group(context, loose, paint),
      ],
    ];
  }

  void _openNeed(BuildContext context) => openWhatDoINeed(
    context,
    widget.store!,
    widget.course!,
    grades: widget.grades,
  );
}

/// A part of the course that is made of several marks, or that Amathuba has no
/// mark for.
class _PartRow extends StatelessWidget {
  const _PartRow({
    required this.part,
    required this.color,
    required this.onTap,
  });

  final PartOutlook part;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final info = part.part, mark = part.mark;
    final counts = [
      if (!info.counts)
        'Doesn’t count'
      else if (info.weight case final weight?)
        'Counts ${percentText(weight)}'
      else
        'No weight yet',
      if (mark != null && part.dropped > 0)
        'best ${part.counted} of ${part.counted + part.dropped}'
      else if (part.counted > 1)
        'average of ${part.counted}'
      else if (mark != null && part.origin == MarkOrigin.typed)
        'you typed this',
    ].join(' · ');
    return MarkRowFrame(
      icon: markIcon(info.name),
      color: color,
      onTap: onTap,
      figure: mark == null
          ? Text('Still open', style: type.meta)
          : Text(percentText(mark), style: type.figure(22, tabular: true)),
      children: [
        EvenText(info.name.trim(), style: type.lead),
        Text(counts, style: type.meta),
      ],
    );
  }
}

class CourseMarksLoading extends StatelessWidget implements RidgeStandIn {
  const CourseMarksLoading({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MarksSkeleton(),
      SizedBox(height: RidgeSpace.xl),
      RowsSkeleton(),
    ],
  );
}
