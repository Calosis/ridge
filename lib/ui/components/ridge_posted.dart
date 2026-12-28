import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/status/status_words.dart';
import '../../data/status/uct_service.dart';
import '../../data/status/uct_status.dart';
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import 'ridge_press.dart';

/// Gives every message about a failure what UCT has posted, and the way to the
/// page about it.
class StatusScope extends InheritedNotifier<UctStatus> {
  const StatusScope({
    super.key,
    required UctStatus status,
    required this.onOpen,
    required super.child,
  }) : super(notifier: status);

  final void Function(BuildContext context) onOpen;

  /// What UCT has posted about whatever [error] is about, in one sentence.
  /// Null when it is the phone, or UCT has posted nothing that is certain.
  static String? wordsFor(BuildContext context, Object error, String who) {
    final service = _serviceOf(error, who);
    final status = context
        .getInheritedWidgetOfExactType<StatusScope>()
        ?.notifier;
    if (service == null || status == null) return null;

    final view = status.view;
    final alert = view.phoneIsOffline ? null : view.about(service);
    return alert == null
        ? null
        : alertWords(alert, view.named(alert, service), view.now);
  }

  static UctService? _serviceOf(Object error, String who) =>
      switch (troubleOf(error)) {
        Trouble.offline || Trouble.noAnswer => UctService.of(error, who),
        // They answered. Whatever it is, they are not down.
        _ => null,
      };
}

/// Under a message that something of UCT couldn't be loaded: is it me, or is it
/// down for everybody? One line with what UCT has posted, that opens the page.
///
/// It says nothing while the phone itself has no connection, about anybody who
/// isn't UCT, and in a page without a [StatusScope].
class RidgePosted extends StatefulWidget {
  const RidgePosted(
    this.error, {
    super.key,
    this.who = 'UCT',
    this.centered = false,
  });

  /// What was thrown, or a [Trouble].
  final Object error;

  /// Who was asked, for an [error] that does not know it.
  final String who;
  final bool centered;

  @override
  State<RidgePosted> createState() => _RidgePostedState();
}

class _RidgePostedState extends State<RidgePosted> {
  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(RidgePosted old) {
    super.didUpdateWidget(old);
    // It was tried again, and failed again.
    if (!identical(old.error, widget.error)) _ask();
  }

  /// After the frame: a feed may answer at once, and others listen to it.
  void _ask() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _service == null) return;
    context
        .getInheritedWidgetOfExactType<StatusScope>()
        ?.notifier
        ?.somethingFailed();
  });

  UctService? get _service => StatusScope._serviceOf(widget.error, widget.who);

  @override
  Widget build(BuildContext context) {
    final service = _service;
    final scope = context.dependOnInheritedWidgetOfExactType<StatusScope>();
    if (service == null || scope == null) return const SizedBox.shrink();

    final view = scope.notifier!.view;
    if (view.phoneIsOffline) return const SizedBox.shrink();

    final c = context.rc;
    final alert = view.about(service);
    final words = alert != null
        ? alertWords(alert, view.named(alert, service), ClockScope.now(context))
        : view.saysNothing
        ? silenceWords(view, service)
        : 'Is it down for everyone?';
    return RidgePress(
      onTap: () => scope.onOpen(context),
      label: '$words. Open “Is it down?”',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          mainAxisSize: widget.centered ? MainAxisSize.min : MainAxisSize.max,
          children: [
            if (alert != null) ...[
              Icon(PhosphorIconsFill.warning, size: 16, color: c.amber),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                // The time stays with its "at" when the line is full.
                words.replaceAll(' at ', ' at\u00A0'),
                textAlign: widget.centered ? TextAlign.center : null,
                textWidthBasis: TextWidthBasis.longestLine,
                style: context.type.label.copyWith(
                  color: alert == null ? c.link : c.ink,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              PhosphorIconsBold.caretRight,
              size: 12,
              color: alert == null ? c.link : c.ink2,
            ),
          ],
        ),
      ),
    );
  }
}
