import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/exams/exam_entry.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/live/live.dart' show OfficialPage;
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart' show linkLeaves, openLink;
import '../../ui/ridge_components.dart';

/// UCT's question before it shows anybody their exams, asked once and in its
/// own words. The answer is the student's, so nothing is ticked before.
class ExamAgreementCard extends StatelessWidget {
  const ExamAgreementCard({
    super.key,
    required this.sync,
    required this.agreement,
  });

  final ExamSync sync;
  final ExamAgreement agreement;

  @override
  Widget build(BuildContext context) => RidgeCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'UCT asks you this before it shows your exams',
          style: context.type.heading,
        ),
        const SizedBox(height: RidgeSpace.m),
        Container(
          padding: const EdgeInsets.all(RidgeSpace.l),
          decoration: ShapeDecoration(
            color: context.rc.neutralFill,
            shape: ridgeShape(RidgeRadius.control),
          ),
          child: Text('“${agreement.sentence}”', style: context.type.body),
        ),
        const SizedBox(height: RidgeSpace.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: RidgeButton(
            label: 'Read the manual',
            icon: linkLeaves(agreement.rules ?? OfficialPage.examPolicy.uri)
                ? PhosphorIconsRegular.arrowUpRight
                : PhosphorIconsRegular.scroll,
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => openLink(
              context,
              '${agreement.rules ?? OfficialPage.examPolicy.uri}',
            ),
          ),
        ),
        const SizedBox(height: RidgeSpace.m),
        RidgeButton(
          label: 'Agree and show my exams',
          expand: true,
          onPressed: sync.loading || sync.interactive ? null : sync.agree,
        ),
        const SizedBox(height: RidgeSpace.s),
        Text(
          'Ridge then ticks it for you until you sign out.',
          style: context.type.meta,
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
