import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/learning_api.dart';
import '../../../app/campus_store.dart';
import '../../../data/study/mark_outlook.dart';
import '../../../data/study/mark_plan.dart';
import '../../../data/study/mark_plan_store.dart';
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_select.dart';
import '../../../ui/ridge_skeleton.dart';
import '../../amathuba/course_labels.dart';
import '../study_controls.dart';
import 'course_sheet.dart';
import 'need_answer.dart';
import 'need_parts.dart';
import 'part_sheet.dart';
import 'requirement_sheet.dart';
import 'weights_sheet.dart';

/// Reads the released marks of an Amathuba course.
typedef ReadGrades = Future<List<AmathubaGrade>> Function(
  String courseId, {
  required bool fresh,
});

Future<List<AmathubaGrade>> readAmathubaGrades(
  String courseId, {
  required bool fresh,
}) => AmathubaClient.instance.grades(courseId, preferCached: !fresh);

/// Marks by id, the way [MarkOutlook] wants them.
Map<String, double?> releasedMarks(List<AmathubaGrade> grades) => {
  for (final grade in grades) grade.id: grade.percentage,
};

/// "What do I need?": what a course's marks add up to, what the rest has to
/// be, and what would happen if.
class NeedPage extends StatefulWidget {
  /// A course in Amathuba, with its marks if they are on screen already.
  const NeedPage.course(
    AmathubaCourse this.course, {
    super.key,
    required this.store,
    this.grades,
    this.readGrades = readAmathubaGrades,
  }) : planId = null;

  /// A course the student has set up before.
  const NeedPage.plan(
    String this.planId, {
    super.key,
    required this.store,
    this.readGrades = readAmathubaGrades,
  }) : course = null,
       grades = null;

  final CampusStore store;
  final AmathubaCourse? course;
  final String? planId;
  final List<AmathubaGrade>? grades;
  final ReadGrades readGrades;

  @override
  State<NeedPage> createState() => _NeedPageState();
}

class _NeedPageState extends State<NeedPage> {
  late final MarkPlanStore marks = widget.store.study.marks;
  late final int turn = marks.turn;

  /// Not saved until there is something in it.
  late final MarkPlan? draft = switch (widget.course) {
    null => null,
    final course => MarkPlan(
      id: newStudyId(),
      amathubaId: course.id,
      code: learningCourseCode(course),
      title: learningCourseTitle(course),
    ),
  };

  List<AmathubaGrade>? grades;
  String? error;

  /// Marks the student is playing with, by part. [_rest] stands for what has
  /// not been filled in.
  Map<String, double> whatIf = {};
  static const _rest = '';

  bool get stale => marks.turn != turn;

  MarkPlan? get plan {
    if (stale) return null;
    if (widget.planId case final id?) return marks.byId(id);
    final draft = this.draft!;
    return marks.forCourse(draft.amathubaId!, draft.code) ?? draft;
  }

  @override
  void initState() {
    super.initState();
    grades = widget.grades;
    marks.addListener(_changed);
    marks.open().whenComplete(() {
      if (mounted && grades == null) _load();
    });
  }

  @override
  void dispose() {
    marks.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool fresh = false}) async {
    final course = plan?.amathubaId;
    if (course == null) return;
    if (error != null) setState(() => error = null);
    try {
      final read = await widget.readGrades(course, fresh: fresh);
      if (mounted && !stale) setState(() => grades = read);
    } on AmathubaException catch (failure) {
      if (!mounted || stale) return;
      if (grades != null) return _say(failure.message);
      setState(() => error = failure.message);
    }
  }

  void _say(String message) => showRidgeToast(context, message);

  void _save(MarkPlan next) {
    if (stale) return;
    marks.save(
      widget.course == null
          ? next
          : next.copyWith(amathubaId: draft!.amathubaId),
    );
  }

  Future<void> _weights(MarkPlan plan) async {
    final next = await showWeightsSheet(context, plan, grades ?? const []);
    if (next != null) _save(next);
  }

  /// Edits [part], or adds one that starts as [preset].
  Future<void> _part(
    MarkPlan plan, [
    CoursePart? part,
    CoursePart? preset,
  ]) async {
    final edit = await showPartSheet(
      context,
      part ?? preset ?? CoursePart(id: newStudyId(), name: ''),
      grades: grades ?? const [],
      isNew: part == null,
    );
    if (edit == null || !mounted) return;
    final next = edit.part;
    if (next != null) {
      whatIf.remove(next.id);
      return _save(plan.withPart(next));
    }
    _save(plan.withoutPart(part!.id));
    showRidgeToast(
      context,
      '${part.name} removed',
      action: 'Undo',
      onAction: () => _save(plan),
    );
  }

  Future<void> _requirement(MarkPlan plan, [DpRequirement? rule]) async {
    final edit = await showRequirementSheet(
      context,
      rule ?? DpRequirement(id: newStudyId()),
      parts: [
        for (final part in plan.parts)
          if (part.counts) part,
      ],
      isNew: rule == null,
    );
    if (edit == null) return;
    final next = edit.rule;
    _save(
      plan.copyWith(
        requirements: [
          for (final known in plan.requirements)
            if (known.id != rule?.id) known else ?next,
          if (rule == null) ?next,
        ],
      ),
    );
  }

  /// A released mark that no part has yet.
  Future<void> _place(MarkPlan plan, AmathubaGrade grade) async {
    final parts = [
      for (final part in plan.parts)
        if (part.counts) part,
    ];
    final choice = await showRidgeOptions<String>(
      context,
      title: grade.name,
      options: [
        const RidgeOption(
          'new',
          'A part of its own',
          icon: PhosphorIconsRegular.plus,
        ),
        for (final part in parts) RidgeOption(part.id, 'Part of ${part.name}'),
      ],
    );
    if (choice == null || !mounted) return;
    final mark = PlanMark(
      id: newStudyId(),
      name: grade.name,
      gradeId: grade.id,
    );
    if (choice != 'new') {
      final part = parts.firstWhere((part) => part.id == choice);
      return _save(plan.withPart(part.copyWith(marks: [...part.marks, mark])));
    }
    await _part(
      plan,
      null,
      CoursePart(id: newStudyId(), name: partName(grade.name), marks: [mark]),
    );
  }

  Future<void> _menu(MarkPlan plan) async {
    final choice = await showRidgeOptions<String>(
      context,
      title: plan.name,
      options: [
        const RidgeOption('weights', 'Edit all weights'),
        if (plan.amathubaId == null)
          const RidgeOption('edit', 'Edit code and name'),
        const RidgeOption('remove', 'Remove what I entered', destructive: true),
      ],
    );
    if (choice == null || !mounted || stale) return;
    switch (choice) {
      case 'weights':
        await _weights(plan);
      case 'edit':
        final next = await showCourseSheet(context, plan);
        if (next != null) _save(next);
      case 'remove':
        final sure = await showRidgeConfirm(
          context,
          title: 'Remove what you entered?',
          message:
              'The weights and marks you typed for ${plan.name} are deleted '
              'from this phone.',
          confirm: 'Remove',
          danger: true,
        );
        if (!sure || !mounted || stale) return;
        await marks.remove(plan.id);
        if (mounted) await Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = this.plan;
    if (plan == null) {
      return const RidgePage(
        title: 'What do I need?',
        children: [
          RidgeEmpty(
            title: 'This course isn’t here any more',
            message: 'It was removed, or belongs to another account.',
          ),
        ],
      );
    }

    final paint = context.rc.coursePaint(plan.seed);
    final outlook = MarkOutlook(
      plan,
      released: releasedMarks(grades ?? const []),
    );
    final saved = marks.byId(plan.id) != null;
    final loading = !marks.loaded || outlook.waiting && error == null;
    final base = outlook.soFar ?? plan.target.toDouble();
    final need = outlook.need(plan.target);
    final needed = need is NeedMark ? need.percent : null;
    whatIf.removeWhere(
      (id, _) =>
          id != _rest && !outlook.pending.any((part) => part.part.id == id),
    );
    final finish = outlook.finish(
      rest: whatIf[_rest] ?? base,
      marks: {
        for (final part in outlook.pending)
          part.part.id: whatIf[part.part.id] ?? base,
      },
    );
    final loose = looseGrades(plan, grades ?? const []);

    final answer = <Widget>[
      if (marks.unreadable)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.l),
          child: RidgeNote(
            'Your phone couldn’t save this. Your changes are gone when you '
            'close Ridge.',
            tone: RidgeTone.error,
            action: 'Try again',
            onAction: marks.open,
          ),
        ),
      if (loading)
        const RidgeSkeleton(child: NeedSkeleton())
      else if (outlook.waiting)
        RidgeNote(
          error!,
          title: 'Your Amathuba marks haven’t loaded',
          action: 'Try again',
          onAction: _load,
        )
      else if (outlook.ready) ...[
        RidgeSegment<int>(
          value: plan.target,
          values: {for (final target in uctTargets) target: '$target%'},
          onChanged: (target) => _save(plan.copyWith(target: target)),
        ),
        const SizedBox(height: RidgeSpace.m),
        NeedAnswer(
          outlook: outlook,
          target: plan.target,
          onTarget: (target) => _save(plan.copyWith(target: target)),
        ),
        for (final part in outlook.belowMinimum)
          NeedRemark(
            '${part.part.name} is on ${markText(part.mark!)}, below the '
            'minimum of ${markText(part.part.minimum!)} you entered. Ask your '
            'course convenor what this means.',
            tone: RidgeTone.caution,
          ),
        for (final part in outlook.heldByMinimum(plan.target))
          NeedRemark(
            '${part.part.name} has a minimum of '
            '${markText(part.part.minimum!)}. Aim for at least that.',
          ),
      ] else
        NeedStart(
          grades: grades,
          hasParts: plan.parts.isNotEmpty,
          error: error,
          onWeights: () => _weights(plan),
        ),
    ];

    final parts = <Widget>[
      if (plan.parts.isNotEmpty) ...[
        RidgeSection(
          'What counts',
          first: StudySplit.wide(context),
          action: 'Add a part',
          onAction: () => _part(plan),
        ),
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            for (final part in outlook.parts)
              PartRow(
                part: part,
                paint: paint,
                needed: needed,
                guess: part.pending && outlook.ready
                    ? whatIf[part.part.id] ?? base
                    : null,
                onGuess: (mark) => setState(() => whatIf[part.part.id] = mark),
                onTap: () => _part(plan, part.part),
              ),
            if (outlook.missing > 0 && outlook.ready)
              PartRowBody(
                title: 'Not filled in yet',
                meta: '${markText(outlook.missing)} of the course',
                paint: paint,
                share: outlook.missing,
                needed: needed,
                guess: whatIf[_rest] ?? base,
                onGuess: (mark) => setState(() => whatIf[_rest] = mark),
                onTap: () => _weights(plan),
              ),
          ],
        ),
        if (outlook.over)
          NeedRemark(
            'Your parts add up to ${markText(outlook.total)}. Ridge scales '
            'them to 100% until you fix them.',
            tone: RidgeTone.caution,
            action: 'Fix the weights',
            onAction: () => _weights(plan),
          )
        else if (outlook.unweighted.isNotEmpty && outlook.total > 0)
          NeedRemark(
            '${_names(outlook.unweighted)} left out until you say how much it '
            'counts.',
            action: 'Add weights',
            onAction: () => _weights(plan),
          ),
      ],
      if (saved && loose.isNotEmpty) ...[
        const RidgeSection('Released, but not counted yet'),
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            for (final grade in loose)
              RidgeRow(
                title: grade.name,
                subtitle: '${grade.value} in Amathuba',
                trailing: Icon(
                  PhosphorIconsBold.plus,
                  size: 18,
                  color: context.rc.link,
                ),
                onTap: () => _place(plan, grade),
              ),
          ],
        ),
      ],
    ];

    final rules = <Widget>[
      if (plan.parts.isNotEmpty) ...[
        RidgeSection(
          'To write the exam',
          action: plan.requirements.isEmpty ? null : 'Add',
          onAction: () => _requirement(plan),
        ),
        if (plan.requirements.isEmpty)
          RidgeGroup(
            children: [
              RidgeRow(
                title: 'Add a DP requirement',
                trailing: Icon(
                  PhosphorIconsBold.plus,
                  size: 18,
                  color: context.rc.link,
                ),
                onTap: () => _requirement(plan),
              ),
            ],
          )
        else
          RidgeGroup(
            inset: RidgeSpace.l,
            children: [
              for (final rule in outlook.requirements)
                RuleRow(
                  rule: rule,
                  parts: plan.parts,
                  onTap: () => _requirement(plan, rule.rule),
                  onMet: (met) => _save(
                    plan.copyWith(
                      requirements: [
                        for (final known in plan.requirements)
                          known.id == rule.rule.id ? known.withMet(met) : known,
                      ],
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: RidgeSpace.xl),
        RidgeFolds([
          RidgeFold(
            title: 'About this estimate',
            summary: 'UCT works out your real mark',
            icon: PhosphorIconsRegular.info,
            child: Text(
              'Ridge only uses the numbers on this page. Moderation, rounding '
              'or a minimum can change your real mark. What you type stays on '
              'this phone.',
              style: context.type.body,
            ),
          ),
        ]),
      ],
    ];

    final wide = StudySplit.wide(context) && plan.parts.isNotEmpty;
    return RidgePage(
      title: 'What do I need?',
      subtitle: [
        if (plan.code.isNotEmpty) plan.code,
        if (plan.title.isNotEmpty) plan.title,
      ].join(' · '),
      paint: paint,
      seed: plan.seed,
      maxWidth: wide ? RidgeSpace.maxWide : RidgeSpace.maxContent,
      onRefresh: plan.amathubaId == null ? null : () => _load(fresh: true),
      actions: [
        if (saved)
          RidgeRoundButton(
            icon: PhosphorIconsBold.dotsThree,
            label: 'Course options',
            color: paint.onSolid,
            background: paint.onSolid.withValues(alpha: .16),
            onTap: () => _menu(plan),
          ),
      ],
      bottomBar: outlook.ready && !outlook.settled
          ? NeedForecast(
              outlook: outlook,
              mark: finish,
              target: plan.target,
              paint: paint,
              played: whatIf.isNotEmpty,
              onReset: () => setState(() => whatIf = {}),
            )
          : null,
      children: [
        const SizedBox(height: RidgeSpace.m),
        // On a phone the requirements come last, under what they are about.
        StudySplit(
          start: wide ? [...answer, ...rules] : answer,
          end: wide ? parts : [...parts, ...rules],
          flex: (5, 6),
        ),
      ],
    );
  }

  static String _names(List<PartOutlook> parts) => parts.length == 1
      ? '${parts.single.part.name} is'
      : '${parts.length} parts are';
}
