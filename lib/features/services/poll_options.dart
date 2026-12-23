import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/content_json.dart';
import '../../data/portal/student_models.dart';
import '../../data/services/uct_products.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

String pollInstruction(QuickPoll poll) => poll.freeText
    ? 'Answer in your own words'
    : poll.multiple
    ? 'Choose all that apply'
    : 'Choose one';

extension PollAnswerState on QuickPoll {
  /// The ids this student chose, as UCT returned them.
  Set<String> get chosen =>
      scalar(raw['selectedAnswer'])
          .replaceAll(' ', '')
          .split(',')
          .where((id) => id.isNotEmpty)
          .toSet();
}

/// How a poll's responses are divided.
class PollResults {
  const PollResults(this.total, this._byId, this._byAnswer);

  factory PollResults.parse(Map<String, dynamic> data) {
    final raw = data['pollAnswerStats'];
    final rows = raw is Map ? records(raw.values.toList()) : records(raw);
    int count(Map<String, dynamic> row) =>
        int.tryParse(scalar(row['numOfResponses'] ?? row['count'])) ?? 0;
    return PollResults(
      int.tryParse(scalar(data['totalNumOfResponses'])) ??
          rows.fold(0, (sum, row) => sum + count(row)),
      {
        for (final row in rows)
          if (row['answerId'] != null) scalar(row['answerId']): count(row),
      },
      {for (final row in rows) plainText(row['answer']): count(row)},
    );
  }

  final int total;
  final Map<String, int> _byId;
  final Map<String, int> _byAnswer;

  /// The part of all responses that chose [answer], from 0 to 1.
  double share(Map<String, dynamic> answer) {
    if (total <= 0) return 0;
    final count =
        _byId[scalar(answer['answerId'])] ??
        _byAnswer[plainText(answer['answer'])] ??
        0;
    return (count / total).clamp(0, 1);
  }
}

/// One answer. It fills with its share of the responses once they are known.
class PollOption extends StatelessWidget {
  const PollOption({
    super.key,
    required this.label,
    required this.multiple,
    required this.selected,
    required this.locked,
    required this.onTap,
    this.share,
  });

  final String label;
  final bool multiple;
  final bool selected;

  /// Answered already, or showing results.
  final bool locked;
  final double? share;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final share = this.share;
    final fill = selected
        ? c.washOf(c.link)
        : context.isNight
        ? c.raised
        : c.sunk;
    final quiet = locked && !selected && share == null;
    final face = AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
      curve: RidgeMotion.curve,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: selected && share == null ? c.washOf(c.link) : c.surface,
        shape: ridgeShape(
          RidgeRadius.control,
          side: BorderSide(
            color: selected ? c.link : c.line,
            width: selected ? 2 : 1,
          ),
        ),
      ),
      child: Stack(
        children: [
          if (share != null)
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: share),
                duration: context.reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 700),
                curve: RidgeMotion.enter,
                builder: (context, width, _) => FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: width,
                  child: ColoredBox(color: fill),
                ),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  if (!locked || selected) ...[
                    _Mark(selected: selected, multiple: multiple),
                    const SizedBox(width: 13),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      style: context.type.body.copyWith(
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: quiet ? c.ink2 : c.ink,
                      ),
                    ),
                  ),
                  if (share != null) ...[
                    const SizedBox(width: 12),
                    RidgeCount(share * 100, size: 19, suffix: '%'),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      checked: selected,
      inMutuallyExclusiveGroup: !multiple,
      enabled: onTap != null,
      child: RidgePress(onTap: onTap, haptic: true, depth: .985, child: face),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.selected, required this.multiple});

  final bool selected;
  final bool multiple;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: selected ? c.link : Colors.transparent,
        borderRadius: BorderRadius.circular(
          multiple ? RidgeRadius.tag : RidgeRadius.tile,
        ),
        border: Border.all(color: selected ? c.link : c.ink3, width: 1.8),
      ),
      child: AnimatedScale(
        scale: selected ? 1 : 0,
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
        curve: RidgeMotion.settle,
        child: Icon(
          PhosphorIconsBold.check,
          size: 14,
          color: context.isNight ? c.onPrimary : c.surface,
        ),
      ),
    );
  }
}
