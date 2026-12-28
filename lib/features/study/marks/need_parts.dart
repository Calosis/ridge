import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/study/mark_outlook.dart';
import '../../../data/study/mark_plan.dart';
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_skeleton.dart';
import 'mark_scale.dart';
import 'need_answer.dart' show className;
import 'part_bar.dart';

/// A note with the space it needs above it.
class NeedRemark extends StatelessWidget {
  const NeedRemark(
    this.message, {
    super.key,
    this.tone = RidgeTone.info,
    this.action,
    this.onAction,
  });

  final String message;
  final RidgeTone tone;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.l),
    child: RidgeNote(message, tone: tone, action: action, onAction: onAction),
  );
}

/// Before the weights are known. Says what is missing and who has it.
class NeedStart extends StatelessWidget {
  const NeedStart({
    super.key,
    required this.grades,
    required this.hasParts,
    required this.error,
    required this.onWeights,
  });

  /// Null for a course that is not in Amathuba, or whose marks did not load.
  final List<AmathubaGrade>? grades;
  final bool hasParts;
  final String? error;
  final VoidCallback onWeights;

  @override
  Widget build(BuildContext context) {
    final released = grades?.length ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          RidgeNote(
            '$error You can enter your marks yourself.',
            title: 'Your Amathuba marks haven’t loaded',
          ),
          const SizedBox(height: RidgeSpace.l),
        ],
        RidgeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RidgeSpace.l,
            children: [
              if (released > 0)
                _Step(
                  released == 1
                      ? '1 mark from Amathuba'
                      : '$released marks from Amathuba',
                  state: _StepState.done,
                ),
              _Step(
                hasParts
                    ? 'How much each part counts'
                    : 'What counts, and how much',
                line: 'It’s in your course outline',
                state: _StepState.now,
              ),
              const _Step('The mark you need in the rest'),
              RidgeButton(
                label: 'Enter the weights',
                expand: true,
                onPressed: onWeights,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _StepState { done, now, later }

class _Step extends StatelessWidget {
  const _Step(this.title, {this.line, this.state = _StepState.later});

  final String title;
  final String? line;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final (icon, color) = switch (state) {
      _StepState.done => (PhosphorIconsFill.checkCircle, c.fynbos),
      _StepState.now => (PhosphorIconsBold.arrowCircleRight, c.link),
      _StepState.later => (PhosphorIconsRegular.circleDashed, c.ink3),
    };
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: RidgeSpace.m,
        children: [
          Icon(
            icon,
            size: 24,
            color: color,
            semanticLabel: state == _StepState.done ? 'Done' : null,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.type.lead.copyWith(
                    color: state == _StepState.later ? c.ink2 : null,
                  ),
                ),
                if (line case final line?) Text(line, style: context.type.meta),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One part of the course, with its mark or a mark to play with.
class PartRow extends StatelessWidget {
  const PartRow({
    super.key,
    required this.part,
    required this.paint,
    required this.needed,
    required this.guess,
    required this.onGuess,
    required this.onTap,
  });

  final PartOutlook part;
  final RidgePaint paint;
  final double? needed;
  final double? guess;
  final ValueChanged<double> onGuess;
  final VoidCallback onTap;

  String get _source {
    final several = part.counted + part.dropped > 1;
    final from = switch (part.origin) {
      MarkOrigin.amathuba => 'from Amathuba',
      MarkOrigin.typed => 'you typed this',
      MarkOrigin.mixed => 'some from Amathuba, some typed',
      MarkOrigin.none =>
        part.unread > 0
            ? 'not loaded'
            : part.part.marks.any((mark) => mark.gradeId != null)
            ? 'no percentage in Amathuba'
            : 'still to come',
    };
    if (!several) return from;
    final marks = part.dropped == 0
        ? 'average of ${part.counted}'
        : 'best ${part.counted} of ${part.counted + part.dropped}';
    return '$marks, $from';
  }

  @override
  Widget build(BuildContext context) {
    final info = part.part;
    return PartRowBody(
      title: info.name,
      meta: !info.counts
          ? 'Doesn’t count'
          : [
              info.weight == null
                  ? 'No weight yet'
                  : info.weight == 0
                  ? 'Counts 0%'
                  : markText(info.weight!),
              _source,
              if (info.minimum case final minimum?)
                'minimum ${markText(minimum)}',
            ].join(' · '),
      paint: paint,
      share: part.share,
      mark: part.mark,
      typed: part.origin == MarkOrigin.typed,
      muted: !info.counts,
      needed: needed,
      guess: guess,
      onGuess: onGuess,
      onTap: onTap,
    );
  }
}

class PartRowBody extends StatelessWidget {
  const PartRowBody({
    super.key,
    required this.title,
    required this.meta,
    required this.paint,
    required this.share,
    required this.onTap,
    this.mark,
    this.needed,
    this.guess,
    this.onGuess,
    this.typed = false,
    this.muted = false,
  });

  final String title;
  final String meta;
  final RidgePaint paint;
  final double share;
  final double? mark;
  final double? needed;

  /// What the student is trying out. Null for a part that has its mark.
  final double? guess;
  final ValueChanged<double>? onGuess;
  final VoidCallback onTap;
  final bool typed;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = context.rc, guess = this.guess;
    final value = mark ?? guess;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        RidgeSpace.l,
        0,
        RidgeSpace.l,
        value == null || muted || share == 0
            ? 0
            : mark != null
            ? RidgeSpace.m
            : RidgeSpace.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgePress(
            onTap: onTap,
            depth: .99,
            focusRadius: RidgeRadius.tile,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.m, bottom: 6),
                child: Row(
                  spacing: RidgeSpace.s,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: context.type.lead.copyWith(
                              color: muted ? c.ink2 : null,
                            ),
                          ),
                          Text(meta, style: context.type.meta),
                        ],
                      ),
                    ),
                    if (value != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            if (mark == null)
                              TextSpan(text: 'if ', style: context.type.meta),
                            TextSpan(
                              text: mark == null
                                  ? '${guess!.round()}%'
                                  : markText(
                                      double.parse(mark!.toStringAsFixed(1)),
                                    ),
                              style: RidgeType.figure(
                                22,
                                tabular: true,
                                color: muted
                                    ? c.ink3
                                    : mark == null
                                    ? paint.tone
                                    : c.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                      color: c.ink3,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (value != null && !muted && share > 0)
            PartBar(
              name: title,
              mark: value,
              share: share,
              paint: paint,
              typed: typed,
              needed: mark == null ? needed : null,
              onChanged: mark == null ? onGuess : null,
            ),
        ],
      ),
    );
  }
}

/// What the course asks before the exam, and where the student stands.
class RuleRow extends StatelessWidget {
  const RuleRow({
    super.key,
    required this.rule,
    required this.parts,
    required this.onTap,
    required this.onMet,
  });

  final DpOutlook rule;
  final List<CoursePart> parts;
  final VoidCallback onTap;
  final ValueChanged<bool> onMet;

  @override
  Widget build(BuildContext context) {
    final c = context.rc, minimum = rule.rule.minimum;
    final done = rule.standing == DpStanding.met;
    final icon = Icon(
      switch (rule.standing) {
        DpStanding.met => PhosphorIconsFill.checkCircle,
        DpStanding.outOfReach => PhosphorIconsRegular.warningCircle,
        _ => PhosphorIconsRegular.circle,
      },
      size: 24,
      color: switch (rule.standing) {
        DpStanding.met => c.fynbos,
        DpStanding.outOfReach => c.amber,
        _ => c.ink3,
      },
    );
    if (minimum == null) {
      return RidgeRow(
        title: rule.rule.text,
        subtitle: done ? 'Done' : null,
        titleLines: 4,
        leading: RidgeRoundButton(
          icon: done
              ? PhosphorIconsFill.checkCircle
              : PhosphorIconsRegular.circle,
          label: done ? 'Mark as not done' : 'Mark as done',
          size: 40,
          color: done ? c.fynbos : c.ink3,
          background: Colors.transparent,
          onTap: () => onMet(!done),
        ),
        onTap: onTap,
      );
    }

    final names = [
      for (final part in parts)
        if (rule.rule.partIds.contains(part.id)) part.name,
    ].join(', ');
    final average = rule.average, needed = rule.needed;
    final now = average == null ? '' : 'You’re on ${estimateText(average)}. ';
    return RidgeRow(
      title: 'At least ${markText(minimum)} for $names',
      titleLines: 4,
      subtitleLines: 4,
      subtitle: switch (rule.standing) {
        DpStanding.met => '${now}Reached',
        DpStanding.onTrack =>
          '${now}On track if you get ${neededWhole(needed!)}% in the rest',
        DpStanding.open =>
          '${now}You need ${neededWhole(needed!)}% in the rest',
        DpStanding.outOfReach =>
          '${now}Out of reach with these numbers. Ask your course convenor',
        DpStanding.unknown => 'Add the weights and marks for these parts first',
      },
      leading: SizedBox.square(dimension: 40, child: Center(child: icon)),
      onTap: onTap,
    );
  }
}

/// Where the course ends up with the marks on the sliders. Stays in view while
/// they move.
class NeedForecast extends StatelessWidget {
  const NeedForecast({
    super.key,
    required this.outlook,
    required this.mark,
    required this.target,
    required this.paint,
    required this.played,
    required this.onReset,
  });

  final MarkOutlook outlook;
  final double mark;
  final int target;
  final RidgePaint paint;

  /// The student moved something.
  final bool played;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    // With large text the words would push the page off the screen.
    final short =
        context.window.short || MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final band = className(mark);
    final text = estimateText(mark);
    final lead = played
        ? 'With these marks'
        : outlook.soFar == null
        ? 'If you get $target% in everything'
        : 'If you carry on like this';
    final figure = Text(text, style: context.type.figure(short ? 26 : 34));
    final scale = MarkScale(
      outlook: outlook,
      mark: mark,
      target: target,
      paint: paint,
    );
    final reset = played
        ? RidgeButton(
            label: 'Reset',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: onReset,
          )
        : null;
    return RidgeActionBar(
      child: Semantics(
        container: true,
        liveRegion: played,
        label: '$lead you finish on about $text, $band',
        child: short
            ? Row(
                spacing: RidgeSpace.l,
                children: [
                  ExcludeSemantics(child: figure),
                  Expanded(child: scale),
                  ?reset,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: RidgeSpace.m,
                    children: [
                      Expanded(
                        child: ExcludeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(lead, style: context.type.meta),
                              Text(band, style: context.type.lead),
                            ],
                          ),
                        ),
                      ),
                      ?reset,
                      ExcludeSemantics(child: figure),
                    ],
                  ),
                  const SizedBox(height: RidgeSpace.xs),
                  scale,
                ],
              ),
      ),
    );
  }
}

class NeedSkeleton extends StatelessWidget implements RidgeStandIn {
  const NeedSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: RidgeSpace.l,
    children: [
      SkeletonBlock(height: 44),
      RidgeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: RidgeSpace.m,
          children: [
            SkeletonBlock(width: 150, height: 60),
            SkeletonBlock(width: 240, height: 22),
            SizedBox(height: RidgeSpace.xs),
            SkeletonBlock(width: 180, height: 14),
          ],
        ),
      ),
    ],
  );
}
