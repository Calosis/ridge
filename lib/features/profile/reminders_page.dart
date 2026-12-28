import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../data/schedule/student_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';
import '../../ui/ridge_skeleton.dart';
import '../personal/personal_look.dart';
import '../student/alert_notification_settings.dart';
import '../student/alert_watch.dart';
import '../student/student_login_page.dart';
import '../week/week_offer.dart' show weekHourWords;
import 'reminder_scene.dart';
import 'reminder_timeline.dart';
import 'reminder_words.dart';

/// What will buzz, and when.
class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key, required this.reminders});

  final CalendarReminders reminders;

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage>
    with WidgetsBindingObserver {
  /// Whether the phone shows what Ridge sends. Null until it has said.
  bool? allowed;

  /// Whether this phone can look for new notices by itself.
  bool noticesWatched = false;

  /// The choice the phone refused, to try again once it is allowed.
  ({String name, Future<void> Function() again})? refused;

  /// The note about the refusal, to bring it into view.
  final problem = GlobalKey();

  /// What each bell was set to before it was switched off.
  final remembered = <String, int>{};
  int rememberedHour = defaultWeekHour;

  /// What the week ahead is called in the note about a refusal.
  static const _week = 'your week ahead';

  CalendarReminders get reminders => widget.reminders;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Perhaps back from the phone's settings.
    if (state == AppLifecycleState.resumed) check();
  }

  Future<void> check() async {
    bool? answer;
    try {
      final plugin = reminders.plugin;
      answer =
          await plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.areNotificationsEnabled() ??
          (await plugin
                  .resolvePlatformSpecificImplementation<
                    IOSFlutterLocalNotificationsPlugin
                  >()
                  ?.checkPermissions())
              ?.isEnabled;
    } catch (_) {
      // Unknown is not refused. The page then only says what it knows.
    }
    if (!mounted) return;

    setState(() => allowed = answer);
    final watched = (await const AlertWatch().status()).available;
    if (!mounted) return;

    setState(() => noticesWatched = watched);
    if (refused case final choice? when answer == true) {
      await choice.again();
    }
  }

  Future<void> set(String calendar, int lead) {
    final before = reminders.settings[calendar] ?? -1;
    if (before >= 0) remembered[calendar] = before;
    return _choose(
      calendar,
      () => reminders.setLead(calendar, lead),
      kept: () => lead < 0 || (reminders.settings[calendar] ?? -1) == lead,
      again: () => set(calendar, lead),
    );
  }

  /// Switches the week ahead on at [hour] on Sunday, or off with null.
  Future<void> setWeek(int? hour) {
    rememberedHour = reminders.weekHour ?? rememberedHour;
    return _choose(
      _week,
      () => reminders.setWeekHour(hour),
      kept: () => hour == null || reminders.weekHour == hour,
      again: () => setWeek(hour),
    );
  }

  Future<void> _choose(
    String name,
    Future<void> Function() change, {
    required bool Function() kept,
    required Future<void> Function() again,
  }) async {
    try {
      await change();
    } on PlatformException {
      // Read below: the setting did not change.
    } on MissingPluginException {
      // The same, on a platform without notifications.
    }
    if (!mounted) return;

    setState(() => refused = kept() ? null : (name: name, again: again));
    if (refused == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final note = problem.currentContext;
      if (note == null || !note.mounted) return;
      Scrollable.ensureVisible(
        note,
        alignment: .5,
        duration: note.reduceMotion ? Duration.zero : RidgeMotion.standard,
        curve: RidgeMotion.curve,
      );
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      reminders,
      reminders.briefing,
      reminders.briefing.portal,
      reminders.personal,
    ]),
    builder: (context, _) {
      final briefing = reminders.briefing;
      final signedIn = briefing.portal.authenticated;
      final loaded = calendars.isNotEmpty;
      // The campus clock is SAST wall time, reminders are planned in instants.
      final instant = ClockScope.now(context)
          .subtract(const Duration(hours: 2));
      final planned = reminders.upcoming(instant);
      // A visitor's own entries can buzz too, and so can those of a student
      // whose session UCT has ended.
      final own = planned.isNotEmpty || lapsed;
      // Whoever has added something has a week to hear about.
      final weekly =
          reminders.week != null &&
          (signedIn ||
              own ||
              reminders.weekHour != null ||
              !(reminders.personal?.isEmpty ?? true));
      return RidgePage(
        title: 'Reminders',
        maxWidth: RidgeSpace.maxWide,
        onRefresh: switch (briefing.portal.session) {
          StudentSession.active => briefing.refresh,
          StudentSession.unconfirmed => briefing.portal.restore,
          _ => null,
        },
        refreshLabel: 'Checking your calendars',
        children: [
          if (!signedIn && !own && !weekly)
            RidgeSignIn(
              title: 'A reminder before every class and exam',
              scene: DeskScene.reminders,
              gives: const [
                RidgeBenefit(
                  PhosphorIconsDuotone.clock,
                  'You choose how early it comes',
                  RidgeHue.atlantic,
                ),
                RidgeBenefit(
                  PhosphorIconsDuotone.bellRinging,
                  'It works without internet too',
                  RidgeHue.disa,
                ),
              ],
              onSignIn: signIn,
            )
          else if (signedIn && !loaded && !own && briefing.loading)
            const _RemindersSkeleton()
          else ...[
            // What is below is only a part until UCT answers again.
            if (_noSession(instant) case final note?)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  constraints: const BoxConstraints(
                    maxWidth: RidgeSpace.maxContent,
                  ),
                  padding: const EdgeInsets.only(bottom: RidgeSpace.xl),
                  child: note,
                ),
              ),
            // A choice the phone refused is explained where it was made.
            if (refused == null) ?_problem(context),
            if (signedIn && !loaded && !own && briefing.error == null)
              RidgeEmpty(
                title: 'No calendars yet',
                message: 'UCT has no calendar for you so far.',
                action: RidgeButton(
                  label: 'Check again',
                  onPressed: briefing.refresh,
                ),
              ),
            // The scene and the plan side by side, wherever two columns fit.
            RidgeColumns(
              flow: true,
              minWidth: 290,
              maxColumns: 2,
              gap: RidgeSpace.xxl,
              runGap: RidgeSpace.xl,
              children: [
                if (loaded || own) ..._plan(context, planned, instant),
                if (weekly) _weekAhead(context, planned),
                if (!signedIn && !lapsed)
                  RidgeSignIn.section(
                    key: const ValueKey('sign-in'),
                    scene: DeskScene.reminders,
                    title: 'A reminder before every class and exam',
                    onSignIn: signIn,
                  ),
                if (noticesWatched && (signedIn || lapsed))
                  _Part(
                    'Notices from UCT',
                    key: const ValueKey('notices'),
                    child: AlertNotificationSettings(
                      portal: briefing.portal,
                      offerSignIn: !lapsed,
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
    },
  );

  /// UCT ended the session, or cannot be reached. The student, and what waits
  /// on the phone, stays.
  bool get lapsed => switch (reminders.briefing.portal.session) {
    StudentSession.ended || StudentSession.unconfirmed => true,
    _ => false,
  };

  /// Why there is no session. Ridge does not write down what the reminders say
  /// that were planned before, only that they wait.
  Widget? _noSession(DateTime instant) {
    final portal = reminders.briefing.portal;
    final kept = reminders.kept(instant);
    final one = kept == 1;
    final waiting = one
        ? 'You’ll still get one reminder from your UCT calendars.'
        : 'You’ll still get $kept reminders from your UCT calendars.';
    return switch (portal.session) {
      StudentSession.ended => RidgeSignIn.section(
        ended: true,
        message: kept == 0
            ? 'Sign in again to see what UCT has planned for you.'
            : '$waiting Sign in again to see ${one ? 'it' : 'them'} here.',
        onSignIn: signIn,
      ),
      StudentSession.unconfirmed when portal.offline && kept > 0 => RidgeNote(
        '$waiting ${one ? 'It shows' : 'They show'} here when Ridge can reach UCT again.',
        title: 'Couldn’t load your calendars',
        action: 'Try again',
        onAction: portal.restore,
      ),
      StudentSession.unconfirmed when portal.offline => RidgeOfflineNote(
        waiting: 'What UCT has planned for you',
        onRetry: portal.restore,
      ),
      _ => null,
    };
  }

  Future<void> signIn() =>
      StudentLoginPage.open(context, reminders.briefing.portal);

  List<String> get calendars => {
    ...reminders.briefing.calendars,
    ...reminders.settings.keys,
    ...reminders.events.map((event) => event.calendar),
  }.where((calendar) => calendar.isNotEmpty).toList();

  /// The one thing in the way, if there is one, with what fixes it.
  Widget? _problem(BuildContext context) => switch (_note(context)) {
    final note? => Align(
      key: problem,
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        constraints: const BoxConstraints(maxWidth: RidgeSpace.maxContent),
        padding: const EdgeInsets.only(bottom: RidgeSpace.xl),
        child: note,
      ),
    ),
    null => null,
  };

  Widget? _note(BuildContext context) {
    final on =
        reminders.weekHour != null ||
        reminders.settings.values.any((lead) => lead >= 0);
    if (refused != null ||
        (allowed == false && (on || reminders.error != null))) {
      return RidgeNote(
        on
            ? 'You won’t get any reminders until you allow notifications for '
                  'Ridge.'
            : 'Allow notifications for Ridge first. Until then, '
                  '${refused?.name ?? 'every calendar'} stays off.',
        title: 'Notifications are off',
        tone: RidgeTone.caution,
        action: 'Open phone settings',
        onAction: Geolocator.openAppSettings,
      );
    }
    if (reminders.error case final error?) {
      return RidgeNote(error, tone: RidgeTone.caution);
    }
    final briefing = reminders.briefing;
    if (briefing.error case final error?) {
      final at = briefing.eventsAt;
      return at != null && isOld(at, DateTime.now(), StudentTimetable.goodFor)
          ? RidgeUpdated(
              at,
              goodFor: StudentTimetable.goodFor,
              onRetry: briefing.refresh,
            )
          : RidgeNote(
              error,
              title: calendars.isEmpty ? 'Couldn’t load your calendars' : null,
              action: 'Try again',
              onAction: briefing.refresh,
            );
    }
    return null;
  }

  /// An entry's own pigment, a course's, or that of UCT's calendar.
  RidgePaint _paint(PlannedReminder reminder) {
    final c = context.rc;
    if (reminder.source == ReminderSource.uct) {
      return c.coursePaint(
        reminder.courseCode.isEmpty ? reminder.calendar : reminder.courseCode,
      );
    }
    final entry = reminders.personal?.occurrence(reminder.itemId)?.entry;
    return entry != null
        ? personalPaintOf(context, entry)
        : reminder.courseCode.isEmpty
        ? c.paint(RidgeHue.atlantic)
        : c.coursePaint(reminder.courseCode);
  }

  /// The one notification on Sunday about the week that follows.
  Widget _weekAhead(BuildContext context, List<PlannedReminder> planned) {
    final next = planned
        .where((reminder) => reminder.source == ReminderSource.week)
        .firstOrNull;
    return _Part(
      'Your week ahead',
      key: const ValueKey('week'),
      action: reminders.onOpenWeek == null ? null : 'See your week',
      onAction: reminders.onOpenWeek,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RidgeCard(
            padding: EdgeInsets.zero,
            child: _WeekBell(
              hour: reminders.weekHour,
              result: next != null
                  ? 'the next one ${reminderDayInText(uctTime(next.at), ClockScope.now(context))}'
                  // Nobody knows what waits on the phone without UCT.
                  : lapsed
                  ? ''
                  : 'quiet while nothing is on',
              onHour: setWeek,
              onToggle: (on) => setWeek(on ? rememberedHour : null),
            ),
          ),
          if (refused?.name == _week) ...[
            const SizedBox(height: RidgeSpace.l),
            ?_problem(context),
          ],
        ],
      ),
    );
  }

  List<Widget> _plan(
    BuildContext context,
    List<PlannedReminder> planned,
    DateTime instant,
  ) {
    final now = ClockScope.now(context);
    final events = reminders.events;
    final settings = reminders.settings;
    final on = settings.values.any((lead) => lead >= 0);

    /// What switching this calendar on at [lead] would send first.
    EventReminder? first(String calendar, int lead) =>
        planReminders(events, {calendar: lead}, instant).firstOrNull;

    // Something of the student's own may be planned while every bell is off.
    final offer = on || planned.isNotEmpty
        ? null
        : ([
            for (final calendar in calendars)
              ?first(calendar, remembered[calendar] ?? defaultReminderLead),
          ]..sort((a, b) => a.at.compareTo(b.at))).firstOrNull;
    final hero =
        planned.firstOrNull ??
        (offer == null ? null : PlannedReminder.uct(offer));
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hero != null) ReminderScene(hero),
          if (refused != null && refused?.name != _week) ...[
            if (hero != null) const SizedBox(height: RidgeSpace.l),
            ?_problem(context),
          ] else if (offer != null) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'No reminders yet. This would be the first one.',
                    style: context.type.body,
                  ),
                  const SizedBox(height: RidgeSpace.m),
                  RidgeButton(
                    label: 'Turn on ${offer.event.calendar}',
                    expand: true,
                    onPressed: () => set(
                      offer.event.calendar,
                      remembered[offer.event.calendar] ?? defaultReminderLead,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (hero == null && !lapsed)
            RidgeEmpty(
              compact: true,
              title: on ? 'All quiet' : 'Nothing coming up',
              message: on
                  ? 'No more reminders this week or next.'
                  : 'Your calendars are empty this week and next.',
            ),
        ],
      ),
      if (planned.length > 1)
        _Part(
          'After that',
          key: const ValueKey('after'),
          child: ReminderTimeline(
            planned.sublist(1),
            paint: _paint,
            later: reminders.later(instant),
            onOpen: reminders.onOpenItem,
            onOpenWeek: reminders.onOpenWeek,
          ),
        ),
      // Bells are for UCT's calendars, which a visitor does not have.
      if (calendars.isNotEmpty &&
          (reminders.briefing.portal.authenticated || lapsed))
        _Part(
          'Your calendars',
          // The plan above comes and goes. The bells have to ring through that.
          key: const ValueKey('calendars'),
          child: RidgeCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, calendar) in calendars.indexed) ...[
                  if (index > 0) const _Hairline(),
                  _CalendarBell(
                    key: ValueKey(calendar),
                    calendar: calendar,
                    lead: settings[calendar] ?? -1,
                    next: first(calendar, settings[calendar] ?? -1),
                    now: now,
                    loaded: !lapsed,
                    onLead: (lead) => set(calendar, lead),
                    onToggle: (on) => set(
                      calendar,
                      on ? remembered[calendar] ?? defaultReminderLead : -1,
                    ),
                  ),
                ],
                RidgeResize(
                  child: on
                      ? const _Limits()
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

/// A titled section that can stand in any column.
class _Part extends StatelessWidget {
  const _Part(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    required this.child,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSection(title, first: true, action: action, onAction: onAction),
      child,
    ],
  );
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Divider(
    indent: RidgeSpace.l,
    color: context.rc.line.withValues(alpha: .7),
  );
}

/// What can make a reminder come late or at the wrong time.
class _Limits extends StatelessWidget {
  const _Limits();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const _Hairline(),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
        child: Column(
          spacing: RidgeSpace.s,
          children: [
            for (final (icon, text) in const [
              (
                PhosphorIconsRegular.arrowsClockwise,
                'If UCT moves a class, open Ridge once so its reminder moves too',
              ),
              (
                PhosphorIconsRegular.batteryLow,
                'Battery saver can delay reminders',
              ),
            ])
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 17, color: context.rc.ink3),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(text, style: context.type.meta)),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

/// The week ahead and its bell.
class _WeekBell extends StatelessWidget {
  const _WeekBell({
    required this.hour,
    required this.result,
    required this.onHour,
    required this.onToggle,
  });

  /// Null while it is off.
  final int? hour;
  final String result;
  final ValueChanged<int> onHour;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) => _Bell(
    title: 'What the next week holds',
    label: 'Your week ahead',
    on: hour != null,
    onToggle: onToggle,
    result: Text(result, key: ValueKey(result), style: context.type.meta),
    child: hour == null
        ? null
        : RidgeSelect<int>(
            label: 'When it comes',
            sheetTitle: 'Your week ahead',
            compact: true,
            value: hour!,
            options: [
              for (final hour in weekHours)
                RidgeOption(hour, weekHourWords(hour)),
            ],
            onChanged: onHour,
          ),
  );
}

/// A calendar and its bell. The lead time reads as what it leads to.
class _CalendarBell extends StatelessWidget {
  const _CalendarBell({
    super.key,
    required this.calendar,
    required this.lead,
    required this.next,
    required this.now,
    required this.loaded,
    required this.onLead,
    required this.onToggle,
  });

  final String calendar;
  final int lead;
  final EventReminder? next;
  final DateTime now;

  /// Whether Ridge can see what is on this calendar.
  final bool loaded;
  final ValueChanged<int> onLead;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) => _Bell(
    title: calendar,
    label: '$calendar reminders',
    on: lead >= 0,
    onToggle: onToggle,
    result: Text(
      switch (next) {
        final next? => reminderResult(next, now),
        // Nobody knows without UCT.
        null when !loaded => '',
        null => 'nothing on it this week or next',
      },
      key: ValueKey((next?.id, next?.at)),
      style: context.type.meta,
    ),
    child: lead < 0
        ? null
        : RidgeSelect<int>(
            label: 'Remind me',
            sheetTitle: calendar,
            compact: true,
            value: lead,
            options: [
              for (final entry in reminderLeadTimes.entries)
                if (entry.key >= 0) RidgeOption(entry.key, entry.value),
            ],
            onChanged: onLead,
          ),
  );
}

/// What a bell is for, and under it when it rings and what that comes to.
class _Bell extends StatelessWidget {
  const _Bell({
    required this.title,
    required this.label,
    required this.on,
    required this.onToggle,
    required this.result,
    required this.child,
  });

  final String title;

  /// For a screen reader, on the bell.
  final String label;
  final bool on;
  final ValueChanged<bool> onToggle;
  final Widget result;

  /// Chooses when it rings. Null while it is off.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final duration = context.reduceMotion
        ? Duration.zero
        : RidgeMotion.standard;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.type.lead),
                    if (!on) Text('Off', style: context.type.meta),
                  ],
                ),
              ),
              const SizedBox(width: RidgeSpace.m),
              ReminderBell(label: label, on: on, onChanged: onToggle),
            ],
          ),
          RidgeResize(
            duration: duration,
            child: switch (child) {
              null => const SizedBox(width: double.infinity),
              final child => Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      child,
                      AnimatedSwitcher(duration: duration, child: result),
                    ],
                  ),
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// A switch that looks like what it does. Rings once when it is switched on.
class ReminderBell extends StatefulWidget {
  const ReminderBell({
    super.key,
    required this.label,
    required this.on,
    required this.onChanged,
  });

  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  State<ReminderBell> createState() => _ReminderBellState();
}

class _ReminderBellState extends State<ReminderBell>
    with SingleTickerProviderStateMixin {
  late final ring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(ReminderBell old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !context.reduceMotion) ring.forward(from: 0);
  }

  @override
  void dispose() {
    ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final on = widget.on;
    return Semantics(
      container: true,
      toggled: on,
      label: widget.label,
      onTap: () => widget.onChanged(!on),
      excludeSemantics: true,
      child: RidgePress(
        haptic: true,
        depth: .9,
        focusRadius: 24,
        onTap: () => widget.onChanged(!on),
        child: AnimatedContainer(
          duration: context.motion(RidgeMotion.standard),
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? c.primary : c.primary.withValues(alpha: 0),
            border: Border.all(color: on ? c.primary : c.line, width: 1.5),
          ),
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: ring,
              builder: (context, child) => Transform.rotate(
                // Swings from its handle and dies away.
                alignment: const Alignment(0, -.8),
                angle: ring.isAnimating
                    ? math.sin(ring.value * math.pi * 6) *
                          .42 *
                          math.pow(1 - ring.value, 1.6)
                    : 0,
                child: child,
              ),
              child: Icon(
                on ? PhosphorIconsFill.bell : PhosphorIconsRegular.bellSlash,
                size: 21,
                color: on ? c.onPrimary : c.ink2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RemindersSkeleton extends StatelessWidget implements RidgeStandIn {
  const _RemindersSkeleton();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: RidgeColumns(
      minWidth: 290,
      maxColumns: 2,
      stretch: false,
      gap: RidgeSpace.xxl,
      runGap: RidgeSpace.xl,
      children: [
        SkeletonBlock(height: 330, radius: RidgeRadius.sheet),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBlock(width: 150, height: 20),
            SizedBox(height: 18),
            SkeletonBlock(
              width: double.infinity,
              height: 190,
              radius: RidgeRadius.card,
            ),
          ],
        ),
      ],
    ),
  );
}
