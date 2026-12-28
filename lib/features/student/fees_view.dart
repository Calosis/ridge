import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/portal/student_models.dart';
import '../../data/student_card/student_numbers.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import '../student_card/card_words.dart';
import 'service_states.dart';

/// "R 48 215.50". Null when UCT sent no amount, and the raw text when it is
/// not a number, so that nothing is lost or guessed.
String? feeAmount(String balance) {
  final raw = balance.trim();
  if (raw.isEmpty) return null;

  final value = double.tryParse(raw.replaceAll(RegExp(r'[,\s\u00a0]'), ''));
  if (value == null) return 'R\u00a0$raw';

  final parts = value.abs().toStringAsFixed(2).split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}\u00a0',
  );
  return '${value < 0 ? '−' : ''}R\u00a0$whole.${parts.last}';
}

/// The balance is the page. UCT sends a balance for each account, without
/// transactions or a due date, so the page says where those are published.
///
/// With room for both, the balance stays in view while the ledger scrolls.
List<Widget> feesSlivers(
  BuildContext context,
  List<FeeBalance> balances, {
  required String checked,
  required VoidCallback onPay,
}) {
  final gutters = ridgeGutters(
    context,
    max: feesWidth(balances),
  ).copyWith(top: RidgeSpace.s);
  if (balances.isEmpty) {
    return [
      SliverPadding(
        padding: gutters,
        sliver: SliverList.list(
          children: ridgeCascade([
            const RidgeEmpty(
              title: 'No fee account to show',
              message:
                  'UCT shows no fee account for you here. You may still owe '
                  'fees.',
            ),
            const SizedBox(height: RidgeSpace.m),
            FeesPaying(onOpen: onPay),
          ]),
        ),
      ),
    ];
  }

  final balance = RidgeCard(
    // Rows of accounts bring their own space underneath.
    padding: EdgeInsets.fromLTRB(20, 20, 20, balances.length == 1 ? 20 : 6),
    child: _Balance(balances: balances),
  );
  final ledger = [
    FeesPaying(onOpen: onPay),
    const SizedBox(height: RidgeSpace.m),
    RidgeCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: _Ledger(balances: balances, checked: checked),
    ),
  ];
  final text = MediaQuery.textScalerOf(context).scale(16) / 16;
  if (context.window.size.width / text < 600) {
    return [
      SliverPadding(
        padding: gutters,
        sliver: SliverList.list(
          children: ridgeCascade([
            balance,
            const SizedBox(height: RidgeSpace.m),
            ...ledger,
          ]),
        ),
      ),
    ];
  }
  return [
    SliverPadding(
      padding: gutters.copyWith(top: 0),
      sliver: SliverCrossAxisGroup(
        slivers: [
          SliverCrossAxisExpanded(
            flex: 1,
            sliver: PinnedHeaderSliver(
              child: Padding(
                padding: const EdgeInsets.only(
                  top: RidgeSpace.s,
                  right: RidgeSpace.s,
                ),
                child: RidgeEntrance(child: balance),
              ),
            ),
          ),
          SliverCrossAxisExpanded(
            flex: 1,
            sliver: SliverPadding(
              padding: const EdgeInsets.only(
                top: RidgeSpace.s,
                left: RidgeSpace.s,
              ),
              sliver: SliverList.list(children: ridgeCascade(ledger)),
            ),
          ),
        ],
      ),
    ),
  ];
}

/// Nothing to put beside anything when UCT returned no account.
double feesWidth(List<FeeBalance> balances) =>
    balances.isEmpty ? RidgeSpace.maxContent : RidgeSpace.maxWide;

/// By when, and how. UCT publishes both for everybody, so they are there
/// without a balance too.
class FeesPaying extends StatelessWidget {
  const FeesPaying({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => RidgeGroup(
    children: [
      RidgeRow(
        title: 'Pay my fees',
        subtitle: 'How to pay, and by when',
        icon: PhosphorIconsDuotone.wallet,
        color: context.rc.fynbos,
        onTap: onOpen,
      ),
    ],
  );
}

/// One amount large, or several in one column.
class _Balance extends StatelessWidget {
  const _Balance({required this.balances});

  final List<FeeBalance> balances;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final heading = Text(
      balances.length == 1 ? 'Term balance' : 'Term balances',
      style: context.type.label.copyWith(color: c.ink2),
    );
    if (balances.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          const SizedBox(height: RidgeSpace.xs),
          _Lines([
            for (final balance in balances)
              (
                label: balance.businessUnit.isEmpty
                    ? 'Student fee account'
                    : balance.businessUnit,
                value: feeAmount(balance.balance) ?? 'No amount',
                figure: feeAmount(balance.balance) != null,
              ),
          ]),
        ],
      );
    }

    final amount = feeAmount(balances.single.balance);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        const SizedBox(height: RidgeSpace.s),
        if (amount != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(amount, style: context.type.figure(46, tabular: true)),
          )
        else ...[
          Text('No amount', style: context.type.title),
          const SizedBox(height: RidgeSpace.xs),
          Text(
            'UCT doesn’t say how much is on your account.',
            style: context.type.meta,
          ),
        ],
      ],
    );
  }
}

/// What the balance belongs to and when it was read.
class _Ledger extends StatelessWidget {
  const _Ledger({required this.balances, required this.checked});

  final List<FeeBalance> balances;
  final String checked;

  /// UCT sends these as EMPLID, its name for the PeopleSoft ID. They are named
  /// by their form, by the rule and in the words of the student card, so that
  /// a student never copies one as the other.
  static String _idLabel(Set<String> ids) {
    final kinds = {for (final id in ids) StudentNumber.ofEmplId(id)};
    final kind = kinds.length == 1 ? kinds.single : null;
    final name = kind?.label ?? 'Account number';
    return ids.length == 1 ? name : '${name}s';
  }

  @override
  Widget build(BuildContext context) {
    final students = {
      for (final balance in balances)
        if (balance.studentId.isNotEmpty) balance.studentId,
    };
    // Payments carry the student number, and the number below is another one.
    final byNumber = students.every(
      (id) => StudentNumber.ofEmplId(id) == StudentNumber.peopleSoft,
    );
    return _Lines([
      if (byNumber)
        // uct.ac.za, Payment methods.
        (
          label: 'Payment reference',
          value: 'Your student number',
          figure: false,
        ),
      if (balances.length == 1 && balances.single.businessUnit.isNotEmpty)
        (label: 'Account', value: balances.single.businessUnit, figure: false),
      if (students.isNotEmpty)
        (label: _idLabel(students), value: students.join(', '), figure: false),
      (label: 'Updated', value: checked, figure: false),
    ]);
  }
}

typedef _Line = ({String label, String value, bool figure});

/// Labels on the left and values against the right edge, so that amounts line
/// up under each other. When large text leaves no room for both, every value
/// moves under its label together and the column of amounts stays intact.
class _Lines extends StatelessWidget {
  const _Lines(this.lines);

  final List<_Line> lines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final stacked =
          box.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 200;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, line) in lines.indexed) ...[
            if (index > 0)
              Divider(color: context.rc.line.withValues(alpha: .7)),
            MergeSemantics(
              child: _line(context, line, box.maxWidth, stacked: stacked),
            ),
          ],
        ],
      );
    },
  );

  Widget _line(
    BuildContext context,
    _Line line,
    double width, {
    required bool stacked,
  }) {
    final label = Text(
      line.label,
      style: line.figure ? context.type.lead : context.type.meta,
    );
    final value = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: Text(
        line.value,
        style: line.figure
            ? context.type.figure(22, tabular: true)
            : context.type.code.copyWith(color: context.rc.ink),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: line.figure ? 15 : 13),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RidgeSpace.xs,
              children: [label, value],
            )
          : Row(
              children: [
                Expanded(child: label),
                const SizedBox(width: RidgeSpace.l),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width * .62),
                  child: value,
                ),
              ],
            ),
    );
  }
}

class FeesSkeleton extends StatelessWidget implements RidgeStandIn {
  const FeesSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const RidgeCard(
    padding: EdgeInsets.all(20),
    child: RidgeSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonLine(.3),
          SizedBox(height: 14),
          SkeletonLine(.72, height: 40),
          SizedBox(height: 34),
          SkeletonLine(1),
          SizedBox(height: 26),
          SkeletonLine(1),
        ],
      ),
    ),
  );
}
