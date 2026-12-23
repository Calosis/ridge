import 'package:material_ui/material_ui.dart';

import '../../../data/study/mark_outlook.dart';
import '../../../data/study/uct_marks.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

/// "Exam", "the rest": what the needed mark is needed in.
String restOf(MarkOutlook outlook) =>
    outlook.pending.length == 1 && outlook.missing == 0
    ? outlook.pending.single.part.name
    : 'the rest';

/// The class a mark is in. An estimate never tells anyone that they fail.
String className(double mark) => switch (UctClass.of(mark)) {
  UctClass.fail => 'Below 50%',
  final band => band.label,
};

/// The whole answer in one sentence, for entries on other pages.
String needLine(MarkOutlook outlook, int target) {
  if (outlook.settled) {
    return 'You finish on ${estimateText(outlook.earned)}';
  }
  return switch (outlook.need(target)) {
    NeedReached() => 'You already have $target%, whatever happens next',
    NeedMark(:final percent) =>
      '${neededWhole(percent)}% in ${restOf(outlook)} to finish on $target%',
    NeedOutOfReach(:final best) =>
      '$target% is out of reach. ${estimateText(best)} is still possible',
  };
}

/// The mark that is needed, as large as it matters.
class NeedAnswer extends StatelessWidget {
  const NeedAnswer({
    super.key,
    required this.outlook,
    required this.target,
    required this.onTarget,
  });

  final MarkOutlook outlook;
  final int target;
  final ValueChanged<int> onTarget;

  /// The highest target that is still possible.
  int? get _within => uctTargets
      .where((edge) => edge < target && reaches(outlook.best, edge))
      .lastOrNull;

  @override
  Widget build(BuildContext context) {
    final soFar = outlook.soFar;
    final need = outlook.need(target);
    final within = _within;
    final end = ('That is', className(outlook.earned));
    final (figure, line, facts) = switch (need) {
      NeedMark(:final percent) => (
        neededWhole(percent),
        outlook.pending.length == 1 && outlook.missing == 0
            ? 'needed in ${restOf(outlook)} to finish on $target%'
            : 'needed on average in the rest to finish on $target%',
        [
          if (soFar != null) ('So far', estimateText(soFar)),
          ('$target% is', UctClass.of(target.toDouble()).label),
        ],
      ),
      NeedReached(settled: true) => (
        outlook.earned,
        'is where you finish',
        [end],
      ),
      NeedReached() => (
        0,
        'needed in ${restOf(outlook)}: you already have $target%',
        [('Earned so far', estimateText(outlook.earned))],
      ),
      NeedOutOfReach(settled: true) => (
        outlook.earned,
        'is where you finish',
        [end, ('Short of $target%', _points(target - outlook.earned))],
      ),
      NeedOutOfReach(:final best) => (
        best,
        'is the most you can still get',
        [('$target%', 'Out of reach with these numbers')],
      ),
    };
    final beyond = need is NeedOutOfReach && !need.settled;
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                figure is int
                    ? RidgeCount(figure, size: 68, suffix: '%')
                    : Text(
                        estimateText(figure.toDouble()),
                        style: context.type.figure(68),
                      ),
                Text(line, style: context.type.heading),
              ],
            ),
          ),
          const Divider(height: 30),
          Wrap(
            spacing: 28,
            runSpacing: RidgeSpace.m,
            children: [
              for (final (label, value) in facts)
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: context.type.meta),
                      Text(value, style: context.type.lead),
                    ],
                  ),
                ),
            ],
          ),
          if (beyond && within != null)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.l),
              child: RidgeButton(
                label: 'Aim for $within%',
                variant: RidgeButtonStyle.tonal,
                onPressed: () => onTarget(within),
              ),
            )
          else if (beyond)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.m),
              child: Text(
                'Check the numbers in your course outline, and talk to your '
                'lecturer or tutor.',
                style: context.type.body,
              ),
            ),
          const SizedBox(height: RidgeSpace.m),
          Text('This is an estimate.', style: context.type.meta),
        ],
      ),
    );
  }

  static String _points(double value) {
    final text = value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    return '$text ${text == '1' ? 'point' : 'points'}';
  }
}
