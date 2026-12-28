import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../api/portal/student_portal.dart';
import '../api/transport/reading.dart';
import '../api/transport/request_log.dart';
import '../core/calendar_reminders.dart';
import '../core/campus_clock.dart';
import '../core/course_names.dart';
import '../core/home_widgets/home_widgets.dart';
import '../core/week/week_source.dart';
import '../data/campus/campus_weather.dart';
import '../data/exams/exam_details.dart';
import '../data/portal/student_models.dart';
import '../data/schedule/campus_briefing.dart';
import '../features/amathuba/amathuba_page.dart';
import '../features/amathuba/forget_amathuba.dart';
import '../features/amathuba/open_activity.dart';
import '../features/campus/live_campus_page.dart';
import '../features/exams/exam_session_host.dart';
import '../features/exams/exams_page.dart';
import '../features/hub/hub_page.dart';
import '../features/mail/outlook_page.dart';
import '../features/notices/notices_page.dart';
import '../features/personal/personal_sheets.dart';
import '../features/profile/profile_page.dart';
import '../features/safety/safety_page.dart';
import '../features/schedule/schedule_agenda.dart' show eventId;
import '../features/schedule/schedule_page.dart';
import '../features/search/search_page.dart';
import '../features/shuttles/shuttles_page.dart';
import '../features/student/student_login_page.dart';
import '../features/study/study_entries.dart';
import '../features/today/today_page.dart';
import '../features/week/week_page.dart';
import '../features/welcome/welcome_page.dart';
import '../theme/ridge_theme.dart';
import '../ui/ridge_components.dart';
import '../ui/ridge_navigation.dart';
import '../ui/ridge_zoom.dart';
import 'campus_store.dart';
import 'ridge_links.dart';

class CampusShell extends StatefulWidget {
  const CampusShell({
    super.key,
    required this.store,
    @visibleForTesting this.now = DateTime.now,
  });

  final CampusStore store;
  final DateTime Function() now;

  @override
  State<CampusShell> createState() => _CampusShellState();
}

class _CampusShellState extends State<CampusShell>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  int index = 0;
  final entryRevisions = [0, 0, 0, 0, 0];
  bool amathubaOpened = false;
  bool _preloadAmathuba = false;
  int amathubaRevision = 0;

  /// The saved session is still being checked.
  bool restoring = true;
  Timer? _restoreLimit;
  final _sessionKnown = Completer<void>();
  final _links = RidgeLinks();
  final _scheduleLink = ScheduleLink();
  late bool welcome =
      !widget.store.welcomed &&
      widget.store.studentPortal.session == StudentSession.visitor;
  late final CampusBriefing briefing = CampusBriefing(
    widget.store.studentPortal,
    classes: widget.store.classes,
  );
  final clock = CampusClock();

  /// One reading for every tab, so they all stand under the same sky.
  late final weather = CampusWeatherController(
    preferences: widget.store.preferences,
  );
  late final CalendarReminders reminders = CalendarReminders(
    widget.store.preferences,
    briefing,
    personal: widget.store.personal,
    week: WeekSource(
      briefing: briefing,
      personal: widget.store.personal,
      live: widget.store.live,
    ),
  );
  late final homeWidgets = HomeWidgets(store: widget.store, briefing: briefing);
  final controllers = List.generate(5, (_) => ScrollController());

  /// Turns from the tab that was open to the one that was tapped.
  late final AnimationController turn = AnimationController(
    vsync: this,
    duration: RidgeMotion.standard,
  )..value = 1;
  late final Animation<double> _turned = CurvedAnimation(
    parent: turn,
    curve: RidgeMotion.enter,
  );
  int? _leaving;
  Timer? alertTimer;
  Timer? _askTimer;

  /// The tabs that have their page. Today comes on the screen by itself, and
  /// the others are built behind it a moment later.
  final _built = <int>{};
  static const _later = [1, 3, 2];
  Timer? _buildTimer;
  static const _buildPause = Duration(milliseconds: 100);

  /// How long they wait for whatever moves on the screen.
  static const _buildLimit = Duration(seconds: 2);

  /// When UCT last said who is here, and which session that was about.
  DateTime? _lookedAt;
  int? _lookedFor;
  int? mapPointer;
  double swipeDistance = 0;
  bool swipeInProgress = false;
  int? previewIndex;
  bool swipeEntry = false;
  late final slide = AnimationController.unbounded(vsync: this);

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final foreground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      widget.store.examWatch.setForeground(foreground);
      widget.store.examSync.setForeground(foreground);
      widget.store.examSync.start();
    }
    widget.store.studentPortal.addListener(_portalChanged);
    Connection.instance.addListener(_connectionChanged);
    _nameExams();
    widget.store.onSignedOut = () {
      // Whatever belongs to the student and outlives the tab that loaded it.
      unawaited(forgetAmathuba());
      CourseNames.instance.clear();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        setState(() {
          welcome = false;
          _leaving = null;
          amathubaOpened = false;
          _preloadAmathuba = false;
          amathubaRevision++;
          if (index == 4) index = 0;
          swipeInProgress = false;
          slide.value = 0;
          previewIndex = null;
        });
        _syncWeather();
      }
    };
    WidgetsBinding.instance.addObserver(this);
    widget.store.security.addListener(_maybePreloadAmathuba);
    if (foreground) _startServicePolling();
    _syncWeather();
    turn.addStatusListener((status) {
      if (status.isCompleted && _leaving != null && mounted) {
        setState(() => _leaving = null);
      }
    });
    // Offline, the check can take a while. Nobody should wait for it.
    _restoreLimit = Timer(const Duration(seconds: 3), _restored);
    _links.listen(openLink);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      logStep(welcome ? 'welcome' : 'first page');
      _links.initial().then((link) {
        if (link != null) openLink(link);
      });
      _maybePreloadAmathuba();
      _buildOthers();
      reminders.onOpen = () {
        if (mounted) {
          _leaveWelcome();
          select(1);
        }
      };
      reminders.onOpenItem = (id) {
        if (mounted) {
          _leaveWelcome();
          openPersonalItem(context, widget.store, id);
        }
      };
      reminders.onOpenFocus = () {
        if (mounted) {
          _leaveWelcome();
          openFocusTimer(context, widget.store);
        }
      };
      reminders.onOpenExams = () {
        if (mounted) {
          _leaveWelcome();
          ridgePush(
            context,
            ExamsPage(sync: widget.store.examSync, store: widget.store),
          );
        }
      };
      reminders.onOpenWeek = () {
        if (mounted) {
          _leaveWelcome();
          _openWeek();
        }
      };
      unawaited(reminders.initialize());
      unawaited(homeWidgets.start());

      final portal = widget.store.studentPortal;
      if (portal.authenticated) {
        unawaited(widget.store.content.refresh());
        unawaited(widget.store.inbox.refresh());
      }
      await briefing.refresh();
      if (!mounted) return;
      _restored();

      if (!portal.authenticated) {
        unawaited(widget.store.content.refresh());
        // Amathuba may be connected without a UCT session.
        unawaited(widget.store.notices.refresh());
      } else if (welcome) {
        _leaveWelcome();
        _maybePreloadAmathuba();
      }
    });
  }

  void _openWeek() => openWeekAhead(
    context,
    store: widget.store,
    briefing: briefing,
    reminders: reminders,
  );

  /// Every tap from outside the app lands here.
  Future<void> openLink(RidgeLink link) async {
    // Reading a saved session takes a moment after a cold start. Going first
    // would show a signed-in student a signed-out page.
    if (link.place.session && !widget.store.studentPortal.authenticated) {
      await _sessionKnown.future;
    }
    if (!mounted) return;

    if (welcome) _leaveWelcome();
    final tab = switch (link.place) {
      RidgePlace.today => 0,
      RidgePlace.schedule => 1,
      RidgePlace.campus => 2,
      RidgePlace.hub => 3,
      RidgePlace.amathuba => 4,
      _ => null,
    };
    if (tab == 4) requestedActivity.value = link.id;
    // From the start each time, so a widget tapped twice does not open two of
    // the same page. One that is holding something unsaved stays open.
    Navigator.of(context).popUntil(
      (route) =>
          route.isFirst || route.popDisposition == RoutePopDisposition.doNotPop,
    );
    if (tab != null) {
      if (tab != index) select(tab);
      if (link.date case final day? when tab == 1) {
        _scheduleLink.show(day, id: link.id);
      }
      return;
    }
    switch (link.place) {
      case RidgePlace.jammie:
        shuttle(stop: link.id);
      case RidgePlace.mail:
        ridgePush(context, OutlookPage(portal: widget.store.studentPortal));
      case RidgePlace.exams:
        ridgePush(
          context,
          ExamsPage(sync: widget.store.examSync, store: widget.store),
        );
      case RidgePlace.notices:
        openAlerts(link.id);
      default:
    }
  }

  /// Opens one entry of the timetable on its own day.
  void _openEvent(StudentEvent event) {
    if (index != 1) select(1);
    if (event.start case final start?) {
      _scheduleLink.show(uctTime(start), id: eventId(event));
    }
  }

  void _portalChanged() {
    _nameExams();
    // The saved session is good. A tapped notification can go on from here; the
    // timetable that loads next may take much longer.
    final portal = widget.store.studentPortal;
    if (restoring && portal.authenticated) _restored();
    // Also at the start. The fingerprint prompt goes away seconds later, and
    // that is a return to Ridge like any other.
    if (portal.authenticated && _lookedFor != portal.generation) {
      _looked();
      unawaited(widget.store.inbox.refresh());
    }
    _keepAsking();
  }

  void _looked() {
    _lookedAt = widget.now();
    _lookedFor = widget.store.studentPortal.generation;
  }

  /// Whether everything is as new as it can be. Only an answer counts, and only
  /// for the session it was about: a student who has just switched on Wi-Fi
  /// comes back to Ridge at the moment when asking again helps.
  bool get _justLooked {
    final at = _lookedAt, portal = widget.store.studentPortal;
    if (at == null ||
        _lookedFor != portal.generation ||
        portal.session == StudentSession.unconfirmed ||
        Connection.instance.lost ||
        widget.store.notices.summary.silent.isNotEmpty) {
      return false;
    }
    final since = widget.now().difference(at);
    return !since.isNegative && since < const Duration(minutes: 1);
  }

  /// Requests get through again, or no longer do.
  void _connectionChanged() {
    _keepAsking();
    if (alertTimer == null || Connection.instance.lost) return;

    if (briefing.trouble != null) unawaited(briefing.refresh());
    _pollServices();
  }

  /// Until UCT answers for a student who was signed in here, a minute is a long
  /// time to wait. The same when nothing gets through.
  void _keepAsking() {
    final portal = widget.store.studentPortal;
    final waiting =
        portal.session == StudentSession.unconfirmed ||
        portal.authenticated && Connection.instance.lost;
    if (alertTimer == null || !waiting) {
      _askTimer?.cancel();
      _askTimer = null;
      return;
    }
    _askTimer ??= Timer.periodic(
      const Duration(seconds: 15),
      (_) => portal.restore(),
    );
  }

  void _restored() {
    if (!_sessionKnown.isCompleted) _sessionKnown.complete();
    _restoreLimit?.cancel();
    if (mounted && restoring) setState(() => restoring = false);
  }

  /// The exam timetable is the only place some courses have a name.
  void _nameExams() => CourseNames.instance.fromExams({
    for (final exam in widget.store.studentPortal.examEvents)
      if (exam.courseCode.isNotEmpty)
        exam.courseCode: ExamDetails(exam).subject,
  });

  void _leaveWelcome() {
    if (welcome) setState(() => welcome = false);
    _buildOthers();
    _syncWeather();
  }

  /// Asks for the weather only while a page that shows it is in use.
  void _syncWeather([AppLifecycleState? state]) {
    state ??= WidgetsBinding.instance.lifecycleState;
    final foreground = state == null || state == AppLifecycleState.resumed;
    foreground && !welcome ? weather.start() : weather.pause();
  }

  void _maybePreloadAmathuba() {
    if (!mounted || welcome || amathubaOpened || _preloadAmathuba) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final locked =
        widget.store.studentPortal.session != StudentSession.visitor &&
        widget.store.security.locked;
    if (locked ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    setState(() => _preloadAmathuba = true);
  }

  void _startServicePolling() {
    alertTimer ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => _pollServices(),
    );
    _keepAsking();
  }

  void _pollServices() {
    unawaited(syncAlerts());
    unawaited(widget.store.content.refresh());
    unawaited(briefing.keepUp());
  }

  Future<void> syncAlerts() async {
    if (!mounted) return;

    try {
      final answered = await widget.store.studentPortal.restore();
      if (answered && mounted) _looked();
    } catch (_) {
      /* Service pages expose retry controls. */
    }
    if (mounted) unawaited(widget.store.inbox.refresh());
    // Amathuba and the Jammie have news for people without a UCT session too.
    if (mounted) await widget.store.notices.refresh();
  }

  void openAlerts([String? id]) {
    if (mounted) {
      _leaveWelcome();
      ridgePush(context, NoticesPage(store: widget.store, openId: id));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    widget.store.examWatch.setForeground(foreground);
    widget.store.examSync.setForeground(foreground);
    _syncWeather(state);
    if (foreground) {
      _maybePreloadAmathuba();
      if (!_justLooked) _pollServices();
      _startServicePolling();
    } else {
      alertTimer?.cancel();
      alertTimer = null;
      _keepAsking();
    }
  }

  @override
  void dispose() {
    widget.store.onSignedOut = null;
    widget.store.security.removeListener(_maybePreloadAmathuba);
    widget.store.examWatch.setForeground(false);
    widget.store.examSync.setForeground(false);
    widget.store.studentPortal.removeListener(_portalChanged);
    Connection.instance.removeListener(_connectionChanged);
    alertTimer?.cancel();
    _askTimer?.cancel();
    _restoreLimit?.cancel();
    _buildTimer?.cancel();
    _links.dispose();
    _scheduleLink.dispose();
    WidgetsBinding.instance.removeObserver(this);
    for (final c in controllers) {
      c.dispose();
    }
    reminders.dispose();
    homeWidgets.dispose();
    briefing.dispose();
    clock.dispose();
    weather.dispose();
    turn.dispose();
    slide.dispose();
    super.dispose();
  }

  void select(int i, {bool fromSwipe = false}) {
    swipeInProgress = false;
    slide.value = 0;
    if (previewIndex != null) setState(() => previewIndex = null);
    if (index == i) {
      if (controllers[i].hasClients) {
        controllers[i].animateTo(
          0,
          duration: context.reduceMotion
              ? Duration.zero
              : RidgeMotion.emphasized,
          curve: RidgeMotion.enter,
        );
      }
      return;
    }

    // A swipe has already brought the page here.
    final still = fromSwipe || context.reduceMotion;
    setState(() {
      _leaving = still ? null : index;
      index = i;
      swipeEntry = fromSwipe;
      if (i == 4) amathubaOpened = true;
      entryRevisions[i]++;
    });
    still ? turn.value = 1 : turn.forward(from: 0);
  }

  bool canStartPageSwipe(PointerEvent event) {
    // The map reports its hit before this ancestor enters the gesture arena.
    if (event.pointer != mapPointer) return true;

    mapPointer = null;
    return false;
  }

  int _dockPosition(int tab) =>
      RidgeDock.shellDestinations.indexWhere((item) => item.index == tab);

  int? _neighbor(double distance) {
    if (distance == 0) return null;

    final next = _dockPosition(index) + (distance < 0 ? 1 : -1);
    final destinations = RidgeDock.shellDestinations;
    return next < 0 || next >= destinations.length
        ? null
        : destinations[next].index;
  }

  void startPageSwipe(DragStartDetails details) {
    swipeInProgress = true;
    slide.stop();
    turn.value = 1;
    swipeDistance = slide.value * MediaQuery.sizeOf(context).width;
  }

  void updatePageSwipe(DragUpdateDetails details) {
    if (!swipeInProgress) return;

    final width = MediaQuery.sizeOf(context).width;
    swipeDistance = (swipeDistance + (details.primaryDelta ?? 0)).clamp(
      -width,
      width,
    );
    if (context.reduceMotion) return;

    final next = _neighbor(swipeDistance);
    if (next != previewIndex) {
      setState(() {
        previewIndex = next;
        if (next == 4) amathubaOpened = true;
      });
    }
    slide.value = next == null ? 0 : swipeDistance / width;
  }

  void finishPageSwipe(DragEndDetails details) {
    if (!swipeInProgress) return;

    swipeInProgress = false;
    final velocity = details.primaryVelocity ?? 0;
    final deliberate =
        swipeDistance.abs() >= MediaQuery.sizeOf(context).width * .26 ||
        (swipeDistance.abs() >= 16 &&
            velocity.abs() >= 500 &&
            velocity.sign == swipeDistance.sign);
    settlePageSwipe(deliberate ? _neighbor(swipeDistance) : null);
  }

  void settlePageSwipe(int? destination) {
    void finish() {
      if (destination != null) {
        select(destination, fromSwipe: true);
      } else if (previewIndex != null) {
        slide.value = 0;
        setState(() => previewIndex = null);
      }
    }

    if (context.reduceMotion || previewIndex == null) {
      finish();
      return;
    }

    final target = destination == null ? 0.0 : swipeDistance.sign;
    slide
        .animateTo(
          target,
          duration: RidgeMotion.standard,
          curve: Curves.easeOutCubic,
        )
        .then((_) {
          if (mounted) finish();
        });
  }

  Future<void> login() async {
    await ridgePush<bool>(
      context,
      StudentLoginPage(portal: widget.store.studentPortal),
    );
    if (mounted) briefing.refresh();
  }

  void shuttle({String? stop}) =>
      ridgePush(context, ShuttlesPage(store: widget.store, initialStop: stop));

  void safety() => ridgePush(context, const SafetyPage(), modal: true);

  /// How far a page moves while the shell turns to it.
  static const _turnDistance = 28.0;

  /// Builds the pages behind Today one at a time, in a pause between frames.
  /// Whoever goes to one before its turn gets it at once.
  void _buildOthers([Duration waited = Duration.zero]) {
    _buildTimer?.cancel();
    if (!mounted || welcome || _built.containsAll(_later)) return;

    _buildTimer = Timer(_buildPause, () {
      final moving = SchedulerBinding.instance.transientCallbackCount > 0;
      if (moving && waited < _buildLimit) {
        return _buildOthers(waited + _buildPause);
      }
      for (final i in _later) {
        if (_built.contains(i)) continue;
        setState(() => _built.add(i));
        break;
      }
      _buildOthers(waited);
    });
  }

  Widget tab(int i, Widget Function() page) {
    final selected = index == i;
    final preview = previewIndex == i;
    final leaving = _leaving == i;
    final visible = selected || preview || leaving;
    if (visible) _built.add(i);
    // The later page in the stack covers the other one, so it does the fading
    // whichever way the turn goes.
    final fades = _leaving != null && (selected ? i > _leaving! : i > index);
    final direction = _leaving == null
        ? 0.0
        : (_dockPosition(index) - _dockPosition(_leaving!)).sign.toDouble();
    return Offstage(
      offstage: !visible,
      child: IgnorePointer(
        ignoring: !selected,
        child: ExcludeSemantics(
          excluding: !selected,
          child: AnimatedBuilder(
            animation: visible
                ? Listenable.merge([slide, _turned])
                : kAlwaysDismissedAnimation,
            builder: (context, child) {
              final t = _turned.value;
              return FractionalTranslation(
                translation: Offset(
                  leaving
                      ? 0
                      : _dockPosition(i) -
                            _dockPosition(index) +
                            (visible ? slide.value : 0),
                  0,
                ),
                child: Transform.translate(
                  offset: Offset(
                    leaving
                        ? -direction * _turnDistance / 2 * t
                        : selected
                        ? direction * _turnDistance * (1 - t)
                        : 0,
                    0,
                  ),
                  child: Opacity(
                    opacity: !fades
                        ? 1
                        : (selected ? t : 1 - t).clamp(0, 1).toDouble(),
                    child: child,
                  ),
                ),
              );
            },
            child: RepaintBoundary(
              child: ColoredBox(
                color: context.rc.canvas,
                child: RidgeMotionScope(
                  active: (selected || preview) && !welcome,
                  immediate: preview || (selected && swipeEntry),
                  revision: entryRevisions[i],
                  child: TickerMode(
                    enabled: selected,
                    child: _built.contains(i) || i == 4
                        ? page()
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ClockScope(
    clock: clock,
    child: ExamSessionHost(
      sync: widget.store.examSync,
      // Headers over the sky set the status bar themselves. This is for
      // everything on plain paper, and for the system navigation bar.
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            (context.isNight
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                ),
        child: ListenableBuilder(
          listenable: Listenable.merge([weather, widget.store]),
          builder: (context, child) => RidgeSkyScope(
            weather: weather.reading?.kind,
            campusLight: widget.store.campusLight,
            child: child!,
          ),
          child: Builder(
            builder: (context) => AnimatedSwitcher(
              duration: context.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 500),
              child: welcome
                  ? WelcomePage(
                      key: const ValueKey('welcome'),
                      store: widget.store,
                      onFinish: () {
                        if (!mounted) return;
                        _leaveWelcome();
                        _maybePreloadAmathuba();
                      },
                    )
                  : _buildNavigation(context),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildNavigation(BuildContext context) => PopScope(
    canPop: index == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && index != 0) select(0);
    },
    child: RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: <Type, GestureRecognizerFactory>{
        _ShellSwipeRecognizer:
            GestureRecognizerFactoryWithHandlers<_ShellSwipeRecognizer>(
              _ShellSwipeRecognizer.new,
              (recognizer) {
                recognizer
                  ..canStart = canStartPageSwipe
                  // The slop of everything inside the pages. On a tie the
                  // inner one wins, so a shelf or the week strip always moves
                  // before the tabs do.
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                  ..dragStartBehavior = DragStartBehavior.down
                  ..onStart = startPageSwipe
                  ..onUpdate = updatePageSwipe
                  ..onCancel = () {
                    if (swipeInProgress) {
                      swipeInProgress = false;
                      settlePageSwipe(null);
                    }
                  }
                  ..onEnd = finishPageSwipe;
              },
            ),
      },
      child: _buildScaffold(context),
    ),
  );

  Widget _buildScaffold(BuildContext context) => Scaffold(
    key: const ValueKey('shell'),
    resizeToAvoidBottomInset: false,
    body: RidgeDockLayout(
      index: index,
      pageOffset: slide,
      immediateSelection: swipeEntry,
      onSelect: select,
      onSearch: () => ridgePush(
        context,
        SearchPage(store: widget.store, briefing: briefing),
        modal: true,
      ),
      child: _buildPages(context),
    ),
  );

  Widget _buildPages(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        tab(
          0,
          () => TodayPage(
            store: widget.store,
            briefing: briefing,
            scrollController: controllers[0],
            onNavigate: select,
            onProfile: () => _openProfile(context),
            onSafety: safety,
            onSignIn: login,
            onShuttle: shuttle,
            onEvent: _openEvent,
            onWeek: _openWeek,
            weather: weather,
            restoring: restoring,
          ),
        ),
        tab(
          1,
          () => SchedulePage(
            store: widget.store,
            examSync: widget.store.examSync,
            briefing: briefing,
            reminders: reminders,
            link: _scheduleLink,
            scrollController: controllers[1],
            onSignIn: login,
          ),
        ),
        tab(
          2,
          () => LiveCampusPage(
            store: widget.store,
            onMapPointerDown: (pointer) => mapPointer = pointer,
          ),
        ),
        tab(
          3,
          () => HubPage(
            store: widget.store,
            scrollController: controllers[3],
            onAmathuba: () => select(4),
            onShuttle: shuttle,
            onSafety: safety,
          ),
        ),
        tab(
          4,
          () => amathubaOpened || _preloadAmathuba
              ? AmathubaPage(
                  key: ValueKey(amathubaRevision),
                  embedded: true,
                  preload: !amathubaOpened,
                  scrollController: controllers[4],
                  store: widget.store,
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );

  void _openProfile(BuildContext context) {
    final page = ProfilePage(store: widget.store, reminders: reminders);
    Navigator.of(context).push(
      context.reduceMotion
          ? MaterialPageRoute(builder: (_) => page)
          : RidgeZoomRoute(tag: 'ridge-profile', builder: (_) => page),
    );
  }
}

class _ShellSwipeRecognizer extends HorizontalDragGestureRecognizer {
  _ShellSwipeRecognizer()
    : super(
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
        },
      );

  bool Function(PointerEvent)? canStart;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (canStart?.call(event) ?? true) && super.isPointerAllowed(event);
}
