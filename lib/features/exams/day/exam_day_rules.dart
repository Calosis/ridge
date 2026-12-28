import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/exams/exam_day.dart';
import '../../../data/exams/exam_rules.dart';
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'exam_day_parts.dart';

/// The hours in the hall, as far as UCT's timetable and its rules give them.
List<ExamMoment> examHours(ExamPaper paper, ExamRules? rules) {
  final start = paper.start, end = paper.end;
  DateTime after(int minutes) => start.add(Duration(minutes: minutes));
  final read = paper.info.readingMinutes ?? 0;
  final first = rules?.stayFirst, last = rules?.stayLast;
  final late = rules?.closesAfter;
  // On a short paper the two of them would run into each other.
  final canLeave =
      first != null &&
      last != null &&
      end != null &&
      after(first).isBefore(end.subtract(Duration(minutes: last)));
  return [
    if (rules?.opensBefore case final minutes?)
      (
        at: after(-minutes),
        title: 'Doors open',
        detail: '$minutes minutes before the start',
      ),
    (
      at: start,
      title: 'The exam starts',
      detail: read > 0 ? 'First you have $read minutes to read' : null,
    ),
    if (read > 0) (at: after(read), title: 'You may write', detail: null),
    if (late != null && canLeave && late == first)
      (
        at: after(late),
        title: 'You may leave from now',
        detail: 'And nobody is let in any more',
      )
    else ...[
      if (late != null)
        (at: after(late), title: 'Nobody is let in any more', detail: null),
      if (canLeave)
        (at: after(first), title: 'You may leave from now', detail: null),
    ],
    if (canLeave)
      (
        at: end.subtract(Duration(minutes: last)),
        title: 'Nobody leaves any more',
        detail: 'For the last $last minutes',
      ),
    if (end != null) (at: end, title: 'The exam ends', detail: null),
  ]..sort((a, b) => a.at.compareTo(b.at));
}

typedef _Thing = ({IconData icon, Color color, String title, String said});

/// What has to be there, and what must not be on the desk, each with UCT's own
/// sentence.
class ExamThings extends StatelessWidget {
  const ExamThings(this.rules, {super.key});

  final ExamRules rules;

  static bool hasAny(ExamRules rules) =>
      rules[ExamRule.card] != null ||
      rules[ExamRule.devices] != null ||
      rules[ExamRule.notes] != null;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    _Thing? thing(
      List<ExamRule> about,
      IconData icon,
      Color color,
      String title,
    ) {
      final said = [for (final rule in about) ?rules[rule]].join(' ');
      return said.isEmpty
          ? null
          : (icon: icon, color: color, title: title, said: said);
    }

    final bring = [
      ?thing(
        [ExamRule.card],
        PhosphorIconsDuotone.identificationCard,
        c.atlantic,
        'Your student card',
      ),
    ];
    final away = [
      ?thing(
        [ExamRule.devices],
        PhosphorIconsDuotone.deviceMobile,
        c.erica,
        'Phone, watch and every other device',
      ),
      ?thing(
        [ExamRule.notes],
        PhosphorIconsDuotone.books,
        c.disa,
        'Books, notes and bags',
      ),
      ?thing(
        [ExamRule.exceptions],
        PhosphorIconsDuotone.calculator,
        c.fynbos,
        'A calculator, unless your convenor allows it',
      ),
      ?thing(
        [ExamRule.dictionaries],
        PhosphorIconsDuotone.bookOpen,
        c.restio,
        'A dictionary',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (bring.isNotEmpty) ...[
          const RidgeSection('Bring', first: true),
          _list(context, bring),
        ],
        if (away.isNotEmpty) ...[
          RidgeSection('Not on you or your desk', first: bring.isEmpty),
          _list(context, away),
        ],
      ],
    );
  }

  Widget _list(BuildContext context, List<_Thing> things) => RidgeCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        for (final thing in things)
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RidgeGlyph(thing.icon, color: thing.color, size: 44),
                const SizedBox(width: RidgeSpace.l),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(thing.title, style: context.type.lead),
                      const SizedBox(height: 2),
                      Text(thing.said, style: context.type.meta),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// What to do when the day goes another way, folded until somebody needs it.
class ExamTroubles extends StatelessWidget {
  const ExamTroubles(this.rules, this.paper, {super.key});

  final ExamRules rules;
  final ExamPaper paper;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final late = rules.closesAfter;
    RidgeFold? fold(
      ExamRule rule,
      String title,
      IconData icon,
      Color color, [
      String? summary,
    ]) => switch (rules[rule]) {
      final said? => RidgeFold(
        title: title,
        summary: summary,
        icon: icon,
        color: color,
        child: Text(said, style: context.type.body),
      ),
      null => null,
    };
    final folds = [
      ?fold(
        ExamRule.late,
        'If you are late',
        PhosphorIconsDuotone.clock,
        c.protea,
        late == null
            ? null
            : 'You can go in until '
                  '${clockTime(paper.start.add(Duration(minutes: late)))}',
      ),
      ?fold(
        ExamRule.forgotten,
        'If your student card is at home',
        PhosphorIconsDuotone.identificationCard,
        c.atlantic,
      ),
      ?fold(
        ExamRule.ill,
        'If you feel ill in the exam',
        PhosphorIconsDuotone.stethoscope,
        c.disa,
      ),
      ?fold(
        ExamRule.extraTime,
        'If you have extra time',
        PhosphorIconsDuotone.hourglass,
        c.kelp,
      ),
    ];
    return folds.isEmpty ? const SizedBox.shrink() : RidgeFolds(folds);
  }
}
