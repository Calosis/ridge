import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../data/portal/student_models.dart' show hhmm;
import '../../../data/study/focus_timer.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'ridge_light.dart';

/// "18:24", also for 90 minutes.
String clockLeft(Duration left) {
  final seconds = (left.inMilliseconds / 1000).ceil();
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
      '${(seconds % 60).toString().padLeft(2, '0')}';
}

/// "18 min", for a screen reader or without motion.
String minutesLeft(Duration left) {
  final minutes = (left.inSeconds / 60).ceil();
  return minutes <= 1 ? 'Less than a minute' : '$minutes min';
}

String sessionName(FocusSession session) => session.course.isNotEmpty
    ? session.course
    : session.title.isNotEmpty
    ? session.title
    : 'Study time';

/// Study time that is running, paused or just over: the whole screen in the
/// pigment of its course.
class FocusRunning extends StatelessWidget {
  const FocusRunning({
    super.key,
    required this.timer,
    required this.onStopped,
    required this.onAgain,
  });

  final FocusTimer timer;
  final ValueChanged<Duration> onStopped;
  final ValueChanged<FocusSession> onAgain;

  @override
  Widget build(BuildContext context) {
    final session = timer.current, finished = timer.finished;
    final shown = session ?? finished!.session;
    final paint = context.rc.coursePaint(shown.course);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: paint.solid,
        body: DefaultTextStyle.merge(
          style: TextStyle(color: paint.onSolid),
          child: session == null
              ? _Finished(timer: timer, finish: finished!, onAgain: onAgain)
              : _Ticking(
                  timer: timer,
                  paint: paint,
                  builder: (context, now) => _Running(
                    timer: timer,
                    session: session,
                    now: now,
                    paint: paint,
                    onStopped: onStopped,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Rebuilds when the time that is shown changes: every second, or every minute
/// without motion. It only asks the clock, so nothing is lost while the screen
/// is off.
class _Ticking extends StatefulWidget {
  const _Ticking({
    required this.timer,
    required this.paint,
    required this.builder,
  });

  final FocusTimer timer;
  final RidgePaint paint;
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_Ticking> createState() => _TickingState();
}

class _TickingState extends State<_Ticking> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _next(DateTime now) {
    _tick?.cancel();
    final session = widget.timer.current;
    if (session == null || session.paused) return;
    // No ticking behind another page or in a hidden tab.
    if (!TickerMode.valuesOf(context).enabled) return;
    final step = context.reduceMotion ? 60000 : 1000;
    final left = session.left(now).inMilliseconds;
    _tick = Timer(
      Duration(milliseconds: left % step == 0 ? step : left % step),
      () {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.timer.now;
    _next(now);
    return widget.builder(context, now);
  }
}

class _Running extends StatelessWidget {
  const _Running({
    required this.timer,
    required this.session,
    required this.now,
    required this.paint,
    required this.onStopped,
  });

  final FocusTimer timer;
  final FocusSession session;
  final DateTime now;
  final RidgePaint paint;
  final ValueChanged<Duration> onStopped;

  @override
  Widget build(BuildContext context) {
    final part = session.part(now), left = session.left(now);
    final still = context.reduceMotion;
    final ends = session.endOf(part);
    return _Scene(
      light: RidgeLight(
        paint: paint,
        progress: session.progress(now),
        resting: part.resting,
        dimmed: session.paused,
      ),
      eyebrow: part.resting ? 'Break' : sessionName(session),
      figure: still ? minutesLeft(left) : clockLeft(left),
      said:
          '${minutesLeft(left)} left'
          '${session.paused ? ', paused' : ''}',
      note: [
        if (session.paused)
          'Paused'
        else if (ends != null)
          part.resting ? 'Back at ${hhmm(ends)}' : 'Until ${hhmm(ends)}',
        if (session.rounds > 1)
          part.resting
              ? 'round ${part.round + 2} of ${session.rounds} next'
              : 'round ${part.round + 1} of ${session.rounds}',
      ].join(' · '),
      warning: timer.alertsFailed
          ? 'Your phone won’t notify you this time. Keep an eye on the clock.'
          : null,
      buttons: [
        if (part.resting && !session.paused)
          RidgeButton(
            label: 'Skip break',
            icon: PhosphorIconsFill.skipForward,
            variant: RidgeButtonStyle.onPaint,
            expand: true,
            onPressed: timer.skipRest,
          )
        else
          RidgeButton(
            label: session.paused ? 'Continue' : 'Pause',
            icon: session.paused
                ? PhosphorIconsFill.play
                : PhosphorIconsFill.pause,
            variant: RidgeButtonStyle.onPaint,
            expand: true,
            onPressed: session.paused ? timer.resume : timer.pause,
          ),
        RidgeButton(
          label: 'End',
          icon: PhosphorIconsFill.stop,
          variant: RidgeButtonStyle.onPaint,
          expand: true,
          onPressed: () => onStopped(timer.stop()),
        ),
      ],
    );
  }
}

class _Finished extends StatelessWidget {
  const _Finished({
    required this.timer,
    required this.finish,
    required this.onAgain,
  });

  final FocusTimer timer;
  final FocusFinish finish;
  final ValueChanged<FocusSession> onAgain;

  @override
  Widget build(BuildContext context) {
    final session = finish.session;
    final time = studyTime(finish.studied);
    return _Scene(
      light: RidgeLight(
        paint: context.rc.coursePaint(session.course),
        progress: 1,
      ),
      eyebrow: 'Time is up',
      figure: time,
      said: '$time studied',
      note: session.course.isEmpty && session.title.isEmpty
          ? 'Finished at ${hhmm(session.finishesAt)}'
          : 'for ${sessionName(session)} · '
                'finished at ${hhmm(session.finishesAt)}',
      buttons: [
        RidgeButton(
          label: 'Again',
          icon: PhosphorIconsBold.arrowClockwise,
          variant: RidgeButtonStyle.onPaint,
          expand: true,
          onPressed: () => onAgain(session),
        ),
        RidgeButton(
          label: 'Done',
          icon: PhosphorIconsBold.check,
          variant: RidgeButtonStyle.onPaint,
          expand: true,
          onPressed: timer.acknowledge,
        ),
      ],
    );
  }
}

/// Words above the ridge and buttons on its foot, or side by side when there
/// is little height.
class _Scene extends StatelessWidget {
  const _Scene({
    required this.light,
    required this.eyebrow,
    required this.figure,
    required this.said,
    required this.note,
    required this.buttons,
    this.warning,
  });

  final Widget light;
  final String eyebrow;
  final String figure;
  final String said;
  final String note;
  final String? warning;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    final white = DefaultTextStyle.of(context).style.color!;
    final window = context.window;
    final back = RidgeRoundButton(
      icon: PhosphorIconsRegular.arrowLeft,
      label: 'Back',
      color: white,
      background: white.withValues(alpha: .16),
      onTap: () => Navigator.maybePop(context),
    );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: window.short
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          eyebrow,
          textAlign: TextAlign.center,
          style: context.type.heading.copyWith(color: white),
        ),
        const SizedBox(height: RidgeSpace.xs),
        Semantics(
          label: said,
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              figure,
              textScaler: TextScaler.noScaling,
              maxLines: 1,
              style: RidgeType.figure(
                window.short
                    ? 72
                    : figure.contains(':')
                    ? 104
                    : 64,
                tabular: true,
                color: white,
              ),
            ),
          ),
        ),
        const SizedBox(height: RidgeSpace.s),
        Text(
          note,
          textAlign: window.short ? TextAlign.start : TextAlign.center,
          style: context.type.body.copyWith(
            color: white.withValues(alpha: .88),
          ),
        ),
        if (warning != null)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.m),
            child: Text(
              warning!,
              textAlign: TextAlign.center,
              style: context.type.meta.copyWith(color: white),
            ),
          ),
      ],
    );
    final controls = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Row(
        spacing: RidgeSpace.m,
        children: [for (final button in buttons) Expanded(child: button)],
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        light,
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              RidgeSpace.gutter,
              RidgeSpace.s,
              RidgeSpace.gutter,
              RidgeSpace.l,
            ),
            child: window.short
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: RidgeSpace.l,
                          children: [
                            back,
                            Expanded(
                              child: SingleChildScrollView(child: words),
                            ),
                          ],
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: controls,
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: back,
                      ),
                      const SizedBox(height: RidgeSpace.xl),
                      Expanded(
                        child: Align(
                          alignment: const Alignment(0, -.82),
                          child: SingleChildScrollView(child: words),
                        ),
                      ),
                      controls,
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
