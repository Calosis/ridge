import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../campus_landscape.dart';
import '../ridge_navigation.dart';
import 'ridge_buttons.dart';
import 'ridge_posted.dart';

enum RidgeTone { info, caution, error, success }

extension on RidgeTone {
  Color color(RidgeColors c) => switch (this) {
    RidgeTone.info => c.link,
    RidgeTone.caution => c.amber,
    RidgeTone.error => c.signal,
    RidgeTone.success => c.fynbos,
  };

  IconData get icon => switch (this) {
    RidgeTone.info => PhosphorIconsFill.info,
    RidgeTone.caution => PhosphorIconsFill.warning,
    RidgeTone.error => PhosphorIconsFill.warningCircle,
    RidgeTone.success => PhosphorIconsFill.checkCircle,
  };
}

/// An inline message that belongs to the content next to it. One sentence that
/// says what happened, and an action that fixes it.
class RidgeNote extends StatelessWidget {
  const RidgeNote(
    this.message, {
    super.key,
    this.title,
    this.action,
    this.onAction,
    this.tone = RidgeTone.info,
    this.onDismiss,
    this.posted,
  });

  final String message;
  final String? title;

  /// Under the message, when something of UCT failed.
  final RidgePosted? posted;
  final String? action;
  final VoidCallback? onAction;
  final RidgeTone tone;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final color = tone.color(c);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      decoration: ShapeDecoration(
        color: c.washOf(color),
        shape: ridgeShape(RidgeRadius.control),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(tone.icon, color: color, size: 19),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(title!, style: context.type.label),
                  ),
                Text(
                  message,
                  style: context.type.meta.copyWith(
                    color: title == null ? c.ink : c.ink2,
                  ),
                ),
                ?posted,
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: RidgeButton(
                      label: action!,
                      variant: RidgeButtonStyle.quiet,
                      small: true,
                      onPressed: onAction,
                    ),
                  ),
              ],
            ),
          ),
          if (onDismiss != null)
            RidgeRoundButton(
              icon: PhosphorIconsRegular.x,
              label: 'Close message',
              size: 30,
              background: Colors.transparent,
              onTap: onDismiss,
            ),
        ],
      ),
    );
  }
}

/// Nothing to show, or nothing could be loaded. Says which, and what to do.
class RidgeEmpty extends StatelessWidget {
  const RidgeEmpty({
    super.key,
    required this.title,
    required this.message,
    this.icon,
    this.action,
    this.compact = false,
    this.posted,
  });

  final String title;
  final String message;

  /// Under the message, when something of UCT failed.
  final RidgePosted? posted;

  /// Without an icon the ridge is drawn instead.
  final IconData? icon;
  final Widget? action;

  /// Inside a card or half-height area.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: RidgeSpace.xl,
        vertical: compact ? RidgeSpace.xl : 44,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Container(
              width: 60,
              height: 60,
              decoration: ShapeDecoration(
                color: context.isNight ? c.surface : c.sunk,
                shape: ridgeShape(RidgeRadius.card),
              ),
              child: Icon(icon, size: 28, color: c.ink2),
            )
          else
            _RisingRidge(compact: compact),
          SizedBox(height: compact ? 14 : 20),
          Text(title, style: context.type.heading, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: context.type.body.copyWith(color: c.ink2),
            ),
          ),
          if (posted != null) ...[const SizedBox(height: 4), posted!],
          if (action != null) ...[
            SizedBox(height: posted == null ? 20 : 10),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Nothing could be loaded, and there is nothing from before to show. The one
/// message for that, with the button that helps.
///
/// Use it only for `Standing.missing`. A page that has something to show has a
/// [RidgeUpdated] line instead, and an account that is needed has a
/// `RidgeSignIn`.
class RidgeTrouble extends StatelessWidget {
  const RidgeTrouble(
    this.error, {
    super.key,
    required this.what,
    this.who = 'UCT',
    required this.onRetry,
    this.onOpen,
    this.compact = false,
  });

  /// What was thrown, or a [Trouble].
  final Object error;

  /// What is missing, as in the middle of a sentence: "your results".
  final String what;

  /// Who was asked, as in the middle of a sentence, for an [error] that does
  /// not know it.
  final String who;

  /// Null while it is being asked again.
  final VoidCallback? onRetry;

  /// Opens their own page with the same information.
  final VoidCallback? onOpen;

  /// Inside a card or half-height area.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final trouble = troubleOf(error);
    final again = trouble.passes || onOpen == null;
    return RidgeEmpty(
      compact: compact,
      icon: switch (trouble) {
        Trouble.offline => PhosphorIconsDuotone.wifiSlash,
        Trouble.changed || Trouble.gone => PhosphorIconsDuotone.article,
        _ => PhosphorIconsDuotone.cloudSlash,
      },
      title: 'Couldn’t load $what',
      message: troubleWords(error, who: who),
      posted: RidgePosted(error, who: who, centered: true),
      action: Wrap(
        alignment: WrapAlignment.center,
        spacing: RidgeSpace.s,
        children: [
          if (again)
            RidgeButton(
              label: 'Try again',
              variant: RidgeButtonStyle.tonal,
              small: compact,
              onPressed: onRetry,
            ),
          if (onOpen != null)
            RidgeButton(
              label: 'Open on UCT’s site',
              variant: again ? RidgeButtonStyle.quiet : RidgeButtonStyle.tonal,
              small: compact,
              onPressed: onOpen,
            ),
        ],
      ),
    );
  }
}

/// The student asked for something newer and did not get it, and what is on the
/// page is still good. Never for a refresh that Ridge started by itself.
void showRidgeTrouble(
  BuildContext context,
  Object error, {
  String who = 'UCT',
  VoidCallback? onRetry,
}) {
  if (troubleOf(error) == Trouble.superseded) return;
  // UCT's own word for it says more than that nobody answered.
  final posted = StatusScope.wordsFor(context, error, who);
  showRidgeToast(
    context,
    posted == null
        ? undoneWords('Not updated', error, who: who)
        : 'Not updated. $posted.',
    icon: PhosphorIconsRegular.cloudSlash,
    action: onRetry == null ? null : 'Try again',
    onAction: onRetry,
  );
}

/// When what is on the page was last read: "Updated 14:14". One small line, at
/// the end of the page or under the thing itself, and the only thing a page
/// says about its own state while what it shows is good.
///
/// Older than [goodFor] it says so in one more sentence. Even then it is a line
/// and not a warning.
class RidgeUpdated extends StatelessWidget {
  const RidgeUpdated(
    this.readAt, {
    super.key,
    required this.goodFor,
    this.loading = false,
    this.onRetry,
  });

  /// An instant. Draws nothing without one.
  final DateTime? readAt;

  /// The limit of the source it came from. See [GoodFor].
  final Duration goodFor;

  /// Something newer is on its way.
  final bool loading;

  /// Offered once the copy is old.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final read = readAt;
    if (read == null) return const SizedBox.shrink();

    final c = context.rc;
    final now = ClockScope.now(context), at = uctTime(read);
    if (standingOf(readAt: at, now: now, goodFor: goodFor, loading: loading) !=
        Standing.old) {
      return Text(
        updatedWords(at, now),
        style: context.type.micro.copyWith(color: c.ink3),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                PhosphorIconsRegular.clockCounterClockwise,
                size: 16,
                color: c.ink2,
              ),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                oldWords(at, now),
                style: context.type.meta.copyWith(color: c.ink2),
              ),
            ),
          ],
        ),
        if (onRetry != null)
          RidgeButton(
            label: 'Try again',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: onRetry,
          ),
      ],
    );
  }
}

/// The skyline draws itself and the sun settles above it. Plays once.
class _RisingRidge extends StatelessWidget {
  const _RisingRidge({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final height = compact ? 52.0 : 66.0;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: height * 3.2,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 1100),
          builder: (context, t, _) {
            final sun = const Interval(
              .35,
              1,
              curve: RidgeMotion.enter,
            ).transform(t);
            return Stack(
              children: [
                Align(
                  alignment: Alignment(.62, 1 - sun * 1.9),
                  child: Opacity(
                    opacity: sun.clamp(0, 1),
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.sun,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: RidgeLine(
                    color: c.ink3,
                    progress: Curves.easeInOutCubic.transform(
                      (t / .8).clamp(0, 1),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A bar at the bottom of the window that a toast must not cover. [RidgePage]
/// puts one around its bottom bar.
class RidgeToastFloor extends StatefulWidget {
  const RidgeToastFloor({super.key, required this.child});

  final Widget child;

  @override
  State<RidgeToastFloor> createState() => _RidgeToastFloorState();
}

class _RidgeToastFloorState extends State<RidgeToastFloor> {
  static final _all = <_RidgeToastFloorState>{};

  @override
  void initState() {
    super.initState();
    _all.add(this);
  }

  @override
  void dispose() {
    _all.remove(this);
    super.dispose();
  }

  /// Whether no other page lies over this one, in its own pane or in the
  /// window.
  bool get _onTop {
    BuildContext? at = context;
    while (at != null) {
      final route = ModalRoute.of(at);
      if (route == null) return true;
      if (!route.isCurrent) return false;
      at = route.navigator?.context;
    }
    return true;
  }

  /// The top of the highest bar in view between [left] and [right].
  static double? topBetween(double left, double right) {
    double? top;
    for (final floor in _all) {
      final box = floor.context.findRenderObject();
      if (box is! RenderBox || !box.hasSize || box.size.isEmpty) continue;
      if (!floor._onTop) continue;
      final bar = box.localToGlobal(Offset.zero) & box.size;
      if (bar.right <= left || bar.left >= right) continue;
      top = math.min(top ?? bar.top, bar.top);
    }
    return top;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Brief confirmation of something the user just did. Not for errors that need
/// a decision: use [RidgeNote] next to the content for those.
void showRidgeToast(
  BuildContext context,
  String message, {
  IconData? icon,
  String? action,
  VoidCallback? onAction,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final c = context.rc;
  // The window, not the pane this was called from: a toast shows centred over
  // everything.
  final window = MediaQuery.of(messenger.context);
  final side = math.max(RidgeSpace.gutter, (window.size.width - 480) / 2);
  // Where the toast would stand by itself: above the keyboard or the system's
  // own bar.
  final ground =
      window.size.height -
      math.max(window.viewInsets.bottom, window.viewPadding.bottom);
  final bar = _RidgeToastFloorState.topBetween(side, window.size.width - side);
  final aboveBar = bar == null ? 0.0 : math.max(0.0, ground - bar);
  final aboveDock =
      context.findAncestorWidgetOfExactType<RidgeDockLayout>()?.showDock ??
      false;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: Duration(milliseconds: action == null ? 2800 : 5000),
        // Flutter would keep every message with an action until it is tapped.
        // Only someone using a screen reader needs that much time.
        persist: action != null && MediaQuery.accessibleNavigationOf(context),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        margin: EdgeInsets.fromLTRB(
          side,
          0,
          side,
          math.max(
            aboveDock ? RidgeDock.contentClearance : RidgeSpace.m,
            aboveBar + RidgeSpace.m,
          ),
        ),
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 19, color: c.canvas),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                message,
                style: context.type.label.copyWith(color: c.canvas),
              ),
            ),
          ],
        ),
        action: action == null
            ? null
            : SnackBarAction(label: action, onPressed: onAction ?? () {}),
      ),
    );
}
