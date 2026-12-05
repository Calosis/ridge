import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

class ShuttleRouteBadge extends StatelessWidget {
  const ShuttleRouteBadge(this.number, {super.key});

  final String number;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: context.rc.fynbos.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.rc.fynbos.withValues(alpha: .2)),
    ),
    padding: const EdgeInsets.all(5),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        number.replaceAll(' ', ''),
        semanticsLabel: 'Route $number',
        style: RidgeType.mono(
          size: 15,
          color: context.rc.fynbos,
        ).copyWith(fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class ShuttleTravelNote extends StatelessWidget {
  const ShuttleTravelNote({super.key});

  @override
  Widget build(BuildContext context) => const ShuttleBoardNote(
    icon: Icons.credit_card_rounded,
    text: 'Free with your UCT student or staff card. Aim to arrive 10 minutes before departure.',
  );
}

class ShuttleBoardNote extends StatelessWidget {
  const ShuttleBoardNote({
    super.key,
    required this.icon,
    required this.text,
    this.warning = false,
  });

  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: (warning ? context.rc.amber : context.rc.fynbos).withValues(
          alpha: .07,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: warning ? context.rc.amber : context.rc.fynbos,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: context.rc.ink2,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ShuttleCard extends StatelessWidget {
  const ShuttleCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: padding,
    child: Material(type: MaterialType.transparency, child: child),
  );
}

class ShuttleRouteHeading extends StatelessWidget {
  const ShuttleRouteHeading({
    super.key,
    required this.number,
    required this.child,
  });

  final String number;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 24, maxWidth: 72),
        child: Text(
          number.replaceAll(' ', ''),
          semanticsLabel: 'Route $number',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: RidgeType.mono(
            size: 14,
            color: context.rc.fynbos,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 10),
        child: SizedBox(
          width: 1,
          height: 18,
          child: ColoredBox(color: context.rc.line),
        ),
      ),
      Expanded(child: child),
    ],
  );
}
