import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/student_card/student_card.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'card_scene.dart';
import 'card_words.dart';

/// What can be done from the card itself.
class CardActions {
  const CardActions({
    required this.photo,
    required this.enter,
    required this.settle,
    required this.retry,
    required this.signIn,
  });

  final VoidCallback photo;
  final ValueChanged<StudentNumber> enter;
  final ValueChanged<StudentNumber> settle;
  final VoidCallback retry;
  final VoidCallback signIn;
}

/// The paper the card is printed on.
class CardPaper extends StatelessWidget {
  const CardPaper({
    super.key,
    required this.child,
    this.radius = RidgeRadius.sheet,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => Semantics(
    // Each line and button on its own, not the whole card as one button.
    container: true,
    explicitChildNodes: true,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: context.rc.surface,
        shape: ridgeShape(radius),
        // At night a card stands out by being lighter, like every other.
        shadows: context.isNight
            ? null
            : [
                BoxShadow(
                  color: context.rc.shadow.withValues(alpha: .1),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
      ),
      child: child,
    ),
  );
}

/// The mountain, the name and the numbers.
class CardFront extends StatelessWidget {
  const CardFront({
    super.key,
    required this.card,
    required this.actions,
    this.wide = false,
  });

  final StudentCard card;
  final CardActions actions;

  /// The name and the number side by side under a lower mountain.
  final bool wide;

  /// Where the foot of the mountain is. The student number belongs on the first
  /// screen, also on a small phone.
  double sceneHeight(BuildContext context) => context.window.short
      ? 100.0
      : (context.window.size.height * .28).clamp(120.0, wide ? 176.0 : 240.0);

  @override
  Widget build(BuildContext context) {
    final hue = context.rc.paint(RidgeColors.hueFor(card.seed));
    return CardPaper(
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: CardScene(
              paint: hue,
              seed: card.seed,
              height: sceneHeight(context),
              onDisc: actions.photo,
              discLabel: card.photo == null ? 'Add a photo' : 'Your photo',
              disc: CardDisc(card: card, paint: hue, asks: true),
            ),
          ),
          words(context),
        ],
      ),
    );
  }

  /// Everything on the paper, below the mountain.
  Widget words(BuildContext context) {
    final name = CardName(
      card.name ?? 'Your card',
      style: context.type.title,
      maxLines: 5,
    );
    final [student, ...more] = [
      for (final number in card.shown)
        CardNumber(
          key: ValueKey(number),
          number: number,
          facts: card.facts(number),
          gap: number == StudentNumber.student ? card.gap : null,
          actions: actions,
        ),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        RidgeSpace.xl,
        sceneHeight(context) + RidgeSpace.m,
        RidgeSpace.m,
        RidgeSpace.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: RidgeSpace.xl),
                Expanded(child: student),
              ],
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(right: RidgeSpace.m),
              child: name,
            ),
            const SizedBox(height: RidgeSpace.m),
            student,
          ],
          for (final number in more) ...[
            Divider(color: context.rc.line, endIndent: RidgeSpace.m),
            number,
          ],
          const SizedBox(height: RidgeSpace.m),
          Padding(
            padding: const EdgeInsets.only(right: RidgeSpace.m),
            child: Text(
              // General Rules 2026, G10.1 and G20.12: the registration card
              // identifies at examinations and opens venues.
              'Exams and doors still need your real card.',
              style: context.type.micro,
            ),
          ),
        ],
      ),
    );
  }
}

/// On one line when it nearly fits, or wrapped between words. A word that is
/// wider than the card is set smaller, not broken.
class CardName extends StatelessWidget {
  const CardName(
    this.name, {
    super.key,
    required this.style,
    this.maxLines = 3,
  });

  final String name;
  final TextStyle style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: name, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout();
        final line = box.maxWidth / painter.maxIntrinsicWidth;
        final word = box.maxWidth / painter.minIntrinsicWidth;
        painter.dispose();
        final fit = math.min(1.0, line > .8 ? line : word);
        return Text(
          name,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          textScaler: TextScaler.linear(
            scaler.scale(style.fontSize!) / style.fontSize! * fit,
          ),
          style: style,
        );
      },
    );
  }
}

/// The student in the sky: their photo, or the first letter of their name.
class CardDisc extends StatelessWidget {
  const CardDisc({
    super.key,
    required this.card,
    required this.paint,
    this.asks = false,
    this.filled = false,
  });

  final StudentCard card;
  final RidgePaint paint;

  /// The initial in white on the card's colour instead of the other way round.
  final bool filled;

  /// Shows that a photo can go here while there is none.
  final bool asks;

  @override
  Widget build(BuildContext context) {
    final photo = card.photo;
    final initial = card.name?.characters.firstOrNull?.toUpperCase();
    final disc = LayoutBuilder(
      builder: (context, box) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: filled ? paint.solid : paint.onSolid,
          shape: BoxShape.circle,
        ),
        child: AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
          child: photo == null
              ? Center(
                  key: const ValueKey('initial'),
                  child: initial == null
                      ? Icon(
                          PhosphorIconsRegular.user,
                          size: box.maxWidth * .4,
                          color: filled ? paint.onSolid : paint.solid,
                        )
                      : Text(
                          initial,
                          textScaler: TextScaler.noScaling,
                          style: RidgeType.figure(
                            box.maxWidth * .5,
                            color: filled ? paint.onSolid : paint.solid,
                          ),
                        ),
                )
              : ClipOval(
                  key: ObjectKey(photo),
                  child: Image.memory(
                    photo,
                    width: box.maxWidth,
                    height: box.maxWidth,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    excludeFromSemantics: true,
                  ),
                ),
        ),
      ),
    );
    if (!asks || photo != null) return disc;

    return LayoutBuilder(
      // In a low window the badge would cover the initial.
      builder: (context, box) => box.maxWidth < 64
          ? disc
          : Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                disc,
                Positioned(
                  right: -3,
                  top: -3,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: paint.onSolid,
                      shape: BoxShape.circle,
                      border: Border.all(color: paint.solid, width: 3),
                    ),
                    child: Icon(
                      PhosphorIconsFill.camera,
                      size: 15,
                      color: paint.solid,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// One number, which a tap anywhere copies. The student number is the largest
/// thing on the card, the PeopleSoft ID a line below it.
class CardNumber extends StatefulWidget {
  const CardNumber({
    super.key,
    required this.number,
    required this.facts,
    required this.gap,
    required this.actions,
  });

  final StudentNumber number;
  final NumberFacts facts;
  final NumberGap? gap;

  final CardActions actions;

  @override
  State<CardNumber> createState() => _CardNumberState();
}

class _CardNumberState extends State<CardNumber> {
  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  Future<void> _copy(String value) async {
    HapticFeedback.lightImpact();
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    showRidgeToast(
      context,
      '${widget.number.label} copied',
      icon: PhosphorIconsRegular.check,
    );
    _copied?.cancel();
    setState(
      () => _copied = Timer(
        const Duration(seconds: 2),
        () => setState(() => _copied = null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final value = widget.facts.value;
    final label = Text(
      widget.number.cardLabel,
      style: context.type.label.copyWith(color: c.ink2),
    );
    if (value == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, RidgeSpace.m, RidgeSpace.m, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            const SizedBox(height: RidgeSpace.s),
            _missing(context),
          ],
        ),
      );
    }

    final own = widget.facts.source == NumberSource.student;
    const tag = RidgeTag('You typed this');
    final small = widget.number != StudentNumber.student;
    final figure = Text(
      value,
      maxLines: 1,
      // The student number shrinks to one line, and this one stays below it.
      textScaler: small
          ? MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3)
          : null,
      style: context.type
          .figure(small ? 22 : 48, tabular: true)
          .copyWith(letterSpacing: .4),
    );
    final icon = SizedBox.square(
      dimension: 44,
      child: AnimatedSwitcher(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
        child: _copied == null
            ? Icon(
                PhosphorIconsRegular.copy,
                key: const ValueKey('copy'),
                size: 21,
                color: c.ink2,
              )
            : Icon(
                PhosphorIconsBold.check,
                key: const ValueKey('copied'),
                size: 21,
                color: c.link,
              ),
      ),
    );
    return RidgePress(
      onTap: () => _copy(value),
      depth: .985,
      label:
          '${widget.number.cardLabel}, ${spelled(value)}'
          '${own ? ', typed by you' : ''}. Copy',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: RidgeSpace.s),
        child: small
            ? Row(
                children: [
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: RidgeSpace.m,
                      runSpacing: RidgeSpace.xs,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: RidgeSpace.xs,
                          children: [label, if (own) tag],
                        ),
                        figure,
                      ],
                    ),
                  ),
                  icon,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: RidgeSpace.s,
                    runSpacing: RidgeSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [label, if (own) tag],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: figure,
                        ),
                      ),
                      icon,
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _missing(BuildContext context) {
    final c = context.rc;
    final actions = widget.actions, number = widget.number;
    if (widget.facts.disputed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  PhosphorIconsFill.warning,
                  size: 18,
                  color: c.amber,
                ),
              ),
              const SizedBox(width: RidgeSpace.s),
              Expanded(
                child: Text(
                  'Ridge found two different numbers.',
                  style: context.type.body,
                ),
              ),
            ],
          ),
          const SizedBox(height: RidgeSpace.m),
          RidgeButton(
            label: 'Choose yours',
            small: true,
            variant: RidgeButtonStyle.tonal,
            onPressed: () => actions.settle(number),
          ),
        ],
      );
    }

    final gap = widget.gap ?? NumberGap.looking;
    if (gap == NumberGap.looking) {
      return Semantics(
        label: gapMessage(gap),
        child: const RidgeSkeleton(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBlock(width: 190, height: 36),
              SizedBox(height: RidgeSpace.m),
              SkeletonBlock(width: 150),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(gapMessage(gap), style: context.type.body),
        const SizedBox(height: RidgeSpace.m),
        Wrap(
          spacing: RidgeSpace.l,
          runSpacing: RidgeSpace.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RidgeButton(
              label: 'Type it in',
              small: true,
              variant: RidgeButtonStyle.tonal,
              onPressed: () => actions.enter(number),
            ),
            if (gap == NumberGap.unreachable || gap == NumberGap.offline)
              RidgeButton(
                label: 'Try again',
                small: true,
                variant: RidgeButtonStyle.quiet,
                onPressed: actions.retry,
              ),
            if (gap == NumberGap.signedOut)
              RidgeButton(
                label: 'Sign in again',
                small: true,
                variant: RidgeButtonStyle.quiet,
                onPressed: actions.signIn,
              ),
          ],
        ),
      ],
    );
  }
}
