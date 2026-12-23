import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../core/campus_clock.dart';
import '../../data/portal/student_models.dart' show hhmm;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../notices/ridge_notice.dart' show noticeDay;
import 'alert_watch.dart';
import 'student_login_page.dart';

/// The switch for notifications about new UCT notices, with what is really
/// happening: the last check, or why there is none and what helps.
///
/// Empty on platforms without the background check.
class AlertNotificationSettings extends StatefulWidget {
  const AlertNotificationSettings({
    super.key,
    required this.portal,
    this.offerSignIn = true,
    this.watch = const AlertWatch(),
  });

  final StudentPortal portal;

  /// Off where the page around it already asks for the UCT sign-in.
  final bool offerSignIn;
  final AlertWatch watch;

  @override
  State<AlertNotificationSettings> createState() =>
      _AlertNotificationSettingsState();
}

class _AlertNotificationSettingsState extends State<AlertNotificationSettings>
    with WidgetsBindingObserver {
  AlertWatchStatus status = AlertWatchStatus.unavailable;
  bool busy = false;

  /// Android said no the last time the student switched this on.
  bool refused = false;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.portal.addListener(restore);
    restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.portal.removeListener(restore);
    super.dispose();
  }

  /// Back from Android's settings, where all of this can have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) restore();
  }

  Future<void> restore() async {
    final value = await widget.watch.status();
    if (!mounted) return;
    setState(() {
      status = value;
      if (value.allowed) refused = false;
    });
  }

  Future<void> toggle(bool value) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      refused = false;
    });
    try {
      if (!value) {
        await widget.watch.disable();
      } else {
        final portal = widget.portal;
        if (!portal.authenticated && !await portal.restore()) {
          if (portal.offline) {
            error = Trouble.offline.words();
            return;
          }
          if (!mounted) return;
          await StudentLoginPage.open(context, portal);
        }
        final owner = widget.portal.personId;
        if (owner == null) return;
        // Everything already in the inbox is not news.
        final known = [
          for (final alert in await widget.portal.alerts()) alert.code,
        ];
        refused = !await widget.watch.enable(owner, known);
      }
    } on PortalException catch (e) {
      error = e.message;
    } catch (reason) {
      error = undoneWords('Not switched on', reason);
    } finally {
      if (mounted) {
        final now = await widget.watch.status();
        if (mounted) {
          setState(() {
            busy = false;
            status = now;
          });
        }
      }
    }
  }

  Future<void> signIn() async {
    await StudentLoginPage.open(context, widget.portal);
    await restore();
  }

  String _checked(DateTime now) {
    final last = status.lastSuccess;
    if (last == null) return 'On. Ridge hasn’t checked yet.';
    final day = noticeDay(last, now);
    final when = switch (day) {
      'Today' || 'Yesterday' => day.toLowerCase(),
      _ => day,
    };
    return status.failing
        ? 'Last checked $when at ${hhmm(last)}'
        // Android decides: every quarter of an hour, or once a day for an app
        // that is rarely opened.
        : 'Checked $when at ${hhmm(last)}. A new notice can take up to a day '
              'to show.';
  }

  @override
  Widget build(BuildContext context) {
    if (!status.available) return const SizedBox.shrink();

    final state = status.state(
      ended: widget.portal.session == StudentSession.ended,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeGroup(
          children: [
            RidgeSwitchRow(
              title: 'Notify me of new UCT notices',
              subtitle: switch (state) {
                AlertWatchState.on => _checked(ClockScope.now(context)),
                AlertWatchState.paused => 'Paused. Your UCT sign-in ended.',
                AlertWatchState.blocked ||
                AlertWatchState.restricted => 'Not working yet',
                _ =>
                  'Also when your exam timetable is out. The notification '
                      'doesn’t show what it says.',
              },
              icon: PhosphorIconsDuotone.megaphone,
              color: context.rc.atlantic,
              value: status.enabled,
              onChanged: busy ? null : toggle,
            ),
          ],
        ),
        RidgeResize(child: _below(context, state)),
      ],
    );
  }

  Widget _below(BuildContext context, AlertWatchState state) {
    final note = error != null
        ? RidgeNote(error!, tone: RidgeTone.error)
        : switch (state) {
            // Without an offer, the page already has one.
            AlertWatchState.paused when widget.offerSignIn => RidgeNote(
              'Sign in again to get notices.',
              tone: RidgeTone.caution,
              action: 'Sign in with UCT',
              onAction: signIn,
            ),
            AlertWatchState.blocked => _blocked,
            AlertWatchState.off when refused =>
              status.allowed
                  ? const RidgeNote(
                      'Your phone didn’t allow this. Try again later.',
                      tone: RidgeTone.error,
                    )
                  : _blocked,
            AlertWatchState.restricted => RidgeNote(
              'Your phone only lets Ridge check for notices while it’s open. '
              'Allow background use in Ridge’s battery settings.',
              tone: RidgeTone.caution,
              action: 'Open phone settings',
              onAction: () => widget.watch.openSettings(battery: true),
            ),
            _ => null,
          };
    return note == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.m),
            child: note,
          );
  }

  RidgeNote get _blocked => RidgeNote(
    'Your phone doesn’t let Ridge show notifications.',
    tone: RidgeTone.caution,
    action: 'Open phone settings',
    onAction: widget.watch.openSettings,
  );
}
