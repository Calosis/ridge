import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../core/campus_clock.dart';
import '../data/freshness.dart';
import '../data/live/live.dart';
import '../data/portal/student_models.dart';
import '../data/trouble.dart';
import '../theme/ridge_theme.dart';
import 'common.dart';
import 'ridge_components.dart';

/// Rebuilds with what an official source says, and asks it again when the page
/// opens or the student comes back to Ridge and the copy has aged.
class LiveBuilder<T extends Object> extends StatefulWidget {
  const LiveBuilder({super.key, required this.feed, required this.builder});

  final LiveFeed<T> feed;
  final Widget Function(BuildContext context, LiveState<T> state) builder;

  @override
  State<LiveBuilder<T>> createState() => _LiveBuilderState<T>();
}

class _LiveBuilderState<T extends Object> extends State<LiveBuilder<T>> {
  late final AppLifecycleListener _app;

  /// The feed that knows this page shows it.
  LiveFeed<T>? _on;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onResume: _show, onHide: _hide);
    _begin();
  }

  @override
  void didUpdateWidget(LiveBuilder<T> old) {
    super.didUpdateWidget(old);
    if (old.feed != widget.feed) _begin();
  }

  /// After the frame: the feed may answer at once, and others listen to it.
  void _begin() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _show();
  });

  void _show() {
    if (_on == widget.feed) {
      widget.feed.open();
      return;
    }
    _hide();
    _on = widget.feed..shown();
  }

  void _hide() {
    _on?.hidden();
    _on = null;
  }

  @override
  void dispose() {
    _hide();
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.feed,
    builder: (context, _) => widget.builder(context, widget.feed.value),
  );
}

/// Who was asked, as in the middle of a sentence.
String _who(LiveFeed feed) {
  final publisher = feed.source.page.publisher;
  return publisher.startsWith('UCT') || publisher == 'University of Cape Town'
      ? 'UCT'
      : 'the official page';
}

/// Asks [feeds] again because the student pulled down, and says so when nothing
/// newer came. A page without a copy says it by itself: see [LiveMissingNote].
Future<void> refreshLive(BuildContext context, List<LiveFeed> feeds) async {
  await Future.wait([for (final feed in feeds) feed.refresh()]);
  if (!context.mounted) return;

  for (final feed in feeds) {
    if (feed.value case LiveCopy(:final problem?)) {
      return showRidgeTrouble(context, problem.trouble, who: _who(feed));
    }
  }
}

/// Who says so, when Ridge last read it, and the way to the official page. One
/// under every piece of information that came from a [LiveFeed].
///
/// It is the same calm line whatever became of the last attempt. Only a copy
/// that is older than its source allows says that it may have changed.
class LiveSourceLine extends StatelessWidget {
  const LiveSourceLine(this.feed, {super.key});

  final LiveFeed feed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) => switch (feed.value) {
      final LiveCopy copy => _line(context, copy),
      // LiveMissingNote says it, or a skeleton.
      _ => const SizedBox.shrink(),
    },
  );

  Widget _line(BuildContext context, LiveCopy copy) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final when = readWhen(uctTime(copy.checkedAt), now);
    final said = copy.saysItsAge(now)
        ? 'last updated $when. It may have changed since'
        : 'updated $when';
    final publisher = feed.source.page.publisher;
    return RidgePress(
      onTap: () => openLink(context, '${feed.source.official}'),
      label: '$publisher, $said. Open the official page',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: publisher),
                    TextSpan(
                      text: ', $said',
                      style: TextStyle(color: c.ink3),
                    ),
                  ],
                ),
                style: context.type.micro.copyWith(color: c.ink2),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              linkLeaves(feed.source.official)
                  ? PhosphorIconsBold.arrowUpRight
                  : PhosphorIconsBold.caretRight,
              size: 12,
              color: c.ink3,
            ),
          ],
        ),
      ),
    );
  }
}

/// In place of information that Ridge has no copy of: why, and the page that
/// has it. Shows nothing while there is a copy or one is on its way.
class LiveMissingNote extends StatelessWidget {
  const LiveMissingNote(
    this.feed, {
    super.key,
    required this.what,
    this.onRetry,
  });

  final LiveFeed feed;

  /// What is missing: "Library hours".
  final String what;

  /// Asks again, when this speaks for more than [feed].
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) {
      final state = feed.value;
      if (state is! LiveMissing) return const SizedBox.shrink();

      final changed = state.problem == LiveProblem.changed;
      final official = RidgeButton(
        label: 'Open the official page',
        variant: changed ? RidgeButtonStyle.tonal : RidgeButtonStyle.quiet,
        small: true,
        onPressed: () => openLink(context, '${feed.source.official}'),
      );
      return RidgeEmpty(
        compact: true,
        icon: switch (state.problem) {
          LiveProblem.offline => PhosphorIconsDuotone.wifiSlash,
          LiveProblem.down => PhosphorIconsDuotone.cloudSlash,
          LiveProblem.changed => PhosphorIconsDuotone.article,
        },
        title: 'Couldn’t load ${_within(what)}',
        message: changed
            ? '${Trouble.changed.brief()} Open the official page instead.'
            : state.problem.trouble.words(_who(feed)),
        action: changed
            ? official
            : Wrap(
                alignment: WrapAlignment.center,
                spacing: RidgeSpace.s,
                children: [
                  RidgeButton(
                    label: 'Try again',
                    variant: RidgeButtonStyle.tonal,
                    small: true,
                    onPressed: onRetry ?? feed.refresh,
                  ),
                  official,
                ],
              ),
      );
    },
  );

  /// [what] as in the middle of a sentence.
  static String _within(String what) => what.startsWith('UCT')
      ? what
      : what.replaceRange(0, 1, what[0].toLowerCase());
}
