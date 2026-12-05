import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:transition_lab/transition_lab.dart';

import '../core/calendar_reminders.dart';
import '../core/campus_clock.dart';
import '../data/schedule/campus_briefing.dart';
import '../features/amathuba/amathuba_page.dart';
import '../features/campus/live_campus_page.dart';
import '../features/exams/exam_session_host.dart';
import '../features/hub/hub_page.dart';
import '../features/profile/profile_page.dart';
import '../features/profile/saved_page.dart';
import '../features/safety/safety_page.dart';
import '../features/schedule/schedule_page.dart';
import '../features/search/search_page.dart';
import '../features/shuttles/shuttles_page.dart';
import '../features/student/student_login_page.dart';
import '../features/student/student_service_page.dart';
import '../features/today/today_page.dart';
import '../features/welcome/welcome_page.dart';
import '../theme/ridge_theme.dart';
import '../ui/campus_landscape.dart';
import '../ui/ridge_motion.dart';
import '../ui/ridge_navigation.dart';
import 'campus_store.dart';

class CampusShell extends StatefulWidget {
  const CampusShell({super.key, required this.store});

  final CampusStore store;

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
  late bool welcome =
      !widget.store.welcomed && !widget.store.studentPortal.authenticated;
  late final CampusBriefing briefing = CampusBriefing(
    widget.store.studentPortal,
  );
  final clock = CampusClock();
  late final CalendarReminders reminders = CalendarReminders(
    widget.store.preferences,
    briefing,
  );
  final controllers = List.generate(5, (_) => ScrollController());
  late final AnimationController fade = AnimationController(
    vsync: this,
    duration: RidgeMotion.standard,
  )..value = 1;
  Timer? alertTimer;
  int? mapPointer;
  double swipeDistance = 0;
  bool swipeInProgress = false;
  int? previewIndex;
  bool swipeEntry = false;
  late final slide = AnimationController.unbounded(vsync: this);

  static const sessionChannel = MethodChannel('ridge/session');

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final foreground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      widget.store.examSync.setForeground(foreground);
      widget.store.examSync.start();
    }
    widget.store.onSignedOut = () {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        setState(() {
          welcome = false;
          amathubaOpened = false;
          _preloadAmathuba = false;
          amathubaRevision++;
          if (index == 4) index = 0;
          swipeInProgress = false;
          slide.value = 0;
          previewIndex = null;
        });
      }
    };
    WidgetsBinding.instance.addObserver(this);
    widget.store.security.addListener(_maybePreloadAmathuba);
    if (foreground) _startServicePolling();
    sessionChannel.setMethodCallHandler((call) async {
      if (call.method == 'openStudentAlerts') openAlerts();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _maybePreloadAmathuba();
      reminders.onOpen = () {
        if (mounted) {
          setState(() => welcome = false);
          select(1);
        }
      };
      unawaited(reminders.initialize());

      final portal = widget.store.studentPortal;
      if (portal.authenticated) unawaited(widget.store.content.refresh());
      await briefing.refresh();
      if (!mounted) return;

      if (!portal.authenticated) {
        unawaited(widget.store.content.refresh());
      } else if (welcome) {
        setState(() => welcome = false);
        _maybePreloadAmathuba();
      }
      try {
        final area = await sessionChannel.invokeMethod<String>(
          'initialStudentArea',
        );
        if (mounted && area == 'alerts') openAlerts();
      } on MissingPluginException {
        /* Unsupported platforms use the regular home. */
      } on PlatformException {
        /* Keep the app usable if notification routing fails. */
      }
    });
  }

  void _maybePreloadAmathuba() {
    if (!mounted || welcome || amathubaOpened || _preloadAmathuba) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final locked =
        widget.store.studentPortal.authenticated &&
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
  }

  void _pollServices() {
    unawaited(syncAlerts());
    unawaited(widget.store.content.refresh());
  }

  Future<void> syncAlerts() async {
    if (!mounted) return;

    try {
      if (await widget.store.studentPortal.restore()) {
        await widget.store.studentPortal.alerts();
      }
    } catch (_) {
      /* Service pages expose retry controls. */
    }
  }

  void openAlerts() {
    if (mounted) {
      setState(() => welcome = false);
      ridgePush(
        context,
        StudentServicePage(
          portal: widget.store.studentPortal,
          area: StudentArea.alerts,
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    widget.store.examSync.setForeground(foreground);
    if (foreground) {
      _maybePreloadAmathuba();
      _pollServices();
      _startServicePolling();
    } else {
      alertTimer?.cancel();
      alertTimer = null;
    }
  }

  @override
  void dispose() {
    widget.store.onSignedOut = null;
    widget.store.security.removeListener(_maybePreloadAmathuba);
    widget.store.examSync.setForeground(false);
    alertTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    sessionChannel.setMethodCallHandler(null);
    for (final c in controllers) {
      c.dispose();
    }
    reminders.dispose();
    briefing.dispose();
    clock.dispose();
    fade.dispose();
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

    setState(() {
      index = i;
      swipeEntry = fromSwipe;
      if (i == 4) amathubaOpened = true;
      entryRevisions[i]++;
    });
    fade.forward(from: fromSwipe || context.reduceMotion ? 1 : .72);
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
    fade.value = 1;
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

  void shuttle() => ridgePush(
    context,
    Scaffold(
      appBar: AppBar(title: const Text('Jammie')),
      body: ShuttlesPage(store: widget.store),
    ),
  );

  void safety() => ridgePush(context, const SafetyPage(), modal: true);

  void showWelcome() => ridgePush(
    context,
    WelcomePage(store: widget.store, onFinish: () => Navigator.pop(context)),
    modal: true,
  );

  void saved() => ridgePush(
    context,
    Scaffold(
      appBar: AppBar(title: const Text('Saved')),
      body: SavedPage(store: widget.store),
    ),
  );

  Widget tab(int i, Widget child) {
    final selected = index == i;
    final preview = previewIndex == i;
    final visible = selected || preview;
    final motion = visible ? slide : kAlwaysDismissedAnimation;
    return Offstage(
      offstage: !visible,
      child: IgnorePointer(
        ignoring: !selected,
        child: ExcludeSemantics(
          excluding: !selected,
          child: AnimatedBuilder(
            animation: motion,
            builder: (context, child) => FractionalTranslation(
              translation: Offset(
                _dockPosition(i) - _dockPosition(index) + motion.value,
                0,
              ),
              child: child,
            ),
            child: RidgeMotionScope(
              active: visible && !welcome,
              immediate: preview || (selected && swipeEntry),
              revision: entryRevisions[i],
              child: TickerMode(enabled: selected, child: child),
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
      child: Builder(
        builder: (context) {
          final sky =
              (widget.store.campusLight
                      ? CampusSky.at(ClockScope.now(context))
                      : CampusSky.brand)
                  .forAppearance(Theme.of(context).brightness);
          final dark = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value:
                (index == 0 && sky.text.computeLuminance() > .5 ||
                            index != 0 && dark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark)
                    .copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: Colors.transparent,
                    ),
            child: AnimatedSwitcher(
              duration: context.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 500),
              child: welcome
                  ? WelcomePage(
                      key: const ValueKey('welcome'),
                      store: widget.store,
                      onFinish: () {
                        if (!mounted) return;
                        setState(() => welcome = false);
                        _maybePreloadAmathuba();
                      },
                    )
                  : _buildNavigation(context),
            ),
          );
        },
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
      child: AnimatedBuilder(
        animation: fade,
        builder: (context, child) => Opacity(
          opacity: fade.value,
          child: Transform.translate(
            offset: Offset(0, (1 - fade.value) * 16),
            child: child,
          ),
        ),
        child: _buildPages(context),
      ),
    ),
  );

  Widget _buildPages(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        tab(
          0,
          TodayPage(
            store: widget.store,
            briefing: briefing,
            scrollController: controllers[0],
            onNavigate: select,
            onProfile: () => _openProfile(context),
            onSafety: safety,
            onSignIn: login,
            onShuttle: shuttle,
          ),
        ),
        tab(
          1,
          SchedulePage(
            store: widget.store,
            examSync: widget.store.examSync,
            briefing: briefing,
            scrollController: controllers[1],
            onSignIn: login,
          ),
        ),
        tab(
          2,
          LiveCampusPage(
            store: widget.store,
            onMapPointerDown: (pointer) => mapPointer = pointer,
          ),
        ),
        tab(
          3,
          HubPage(
            store: widget.store,
            scrollController: controllers[3],
            onCampus: () => select(2),
            onShuttle: shuttle,
            onSafety: safety,
            onWelcome: showWelcome,
            onSaved: saved,
          ),
        ),
        tab(
          4,
          amathubaOpened || _preloadAmathuba
              ? AmathubaPage(
                  key: ValueKey(amathubaRevision),
                  embedded: true,
                  preload: !amathubaOpened,
                  scrollController: controllers[4],
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );

  void _openProfile(BuildContext context) {
    final page = ProfilePage(
      store: widget.store,
      reminders: reminders,
      onPins: () {
        Navigator.pop(context);
        select(3);
      },
    );
    Navigator.of(context).push(
      context.reduceMotion
          ? MaterialPageRoute(builder: (_) => page)
          : ZoomPageRoute(
              tag: 'ridge-profile',
              duration: const Duration(milliseconds: 420),
              reverseDuration: const Duration(milliseconds: 350),
              builder: (_) => page,
            ),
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
