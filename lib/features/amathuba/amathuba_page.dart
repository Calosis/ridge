import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../app/campus_store.dart';
import '../../data/amathuba/amathuba_learning.dart';
import '../../core/course_names.dart';
import '../../core/home_widgets/coursework_feed.dart';
import '../../data/amathuba/amathuba_overview.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart' show hhmm, uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_select.dart';
import '../../ui/ridge_skeleton.dart';
import '../services/uct_web_page.dart';
import 'amathuba_account.dart';
import 'amathuba_overview.dart';
import 'amathuba_sign_in.dart';
import 'amathuba_work_page.dart';
import 'course_labels.dart';
import 'course_pins.dart';
import 'courses/course_cover.dart';
import 'forget_amathuba.dart';
import 'known_courses.dart';
import 'learning_content.dart';
import 'learning_course_components.dart';
import 'open_activity.dart';
import 'updates_seen.dart';

class AmathubaPage extends StatefulWidget {
  const AmathubaPage({
    super.key,
    this.embedded = false,
    this.preload = false,
    this.scrollController,
    this.client,
    this.store,
  });

  final bool embedded;
  final bool preload;
  final ScrollController? scrollController;
  final AmathubaClient? client;

  /// Holds the student's own plans, such as the mark they aim for. Without it
  /// the study tools are left out.
  final CampusStore? store;

  @override
  State<AmathubaPage> createState() => _AmathubaPageState();
}

class _AmathubaPageState extends State<AmathubaPage>
    with WidgetsBindingObserver {
  late final client = widget.client ?? AmathubaClient.instance;
  late final overview = AmathubaOverviewController(
    client,
    deferDetails: widget.preload,
    lastCourses: () => KnownCourses.instance.all,
    lastWork: _lastWork,
  );
  final _coursework = CourseworkFeed.instance;

  /// The sign-in is the one from the last time, and what is remembered is about
  /// the same student.
  bool _sameStudent = false;

  RememberedWork? _lastWork() {
    if (!_sameStudent) return null;
    // The notices may have been first.
    final items = _coursework.items, synced = _coursework.synced;
    return items == null || synced == null
        ? _coursework.remembered.value
        : RememberedWork(items, synced);
  }

  bool restoring = true;

  /// Amathuba worked here and the student did not disconnect it. Without a
  /// connection that means it has ended.
  bool _wasConnected = false;
  bool seenReady = false;
  String? connectionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    overview.addListener(_shareWork);
    overview.addListener(_shareNames);
    _coursework.remembered.addListener(overview.recallWork);
    if (widget.embedded) {
      overview.addListener(_answerRequest);
      requestedActivity.addListener(_answerRequest);
    }
    restore();
    CoursePins.instance.load();
    UpdatesSeen.instance.load().then((_) {
      seenReady = true;
      if (!mounted) return;
      _countNews();
      overview.addListener(_countNews);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    requestedActivity.removeListener(_answerRequest);
    _coursework.remembered.removeListener(overview.recallWork);
    overview.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant AmathubaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _answerRequest();
    if (oldWidget.preload && !widget.preload) {
      overview.showDetails();
      if (!restoring) unawaited(_identify());
      if (!restoring && client.connected && overview.needsRefresh) {
        unawaited(overview.refresh(asked: false));
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !client.connected) return;

    if (widget.preload) {
      // The notices want the same answer in a moment, and share it.
      unawaited(overview.warmUp());
    } else if (overview.needsRefresh) {
      unawaited(overview.refresh(asked: false));
    }
  }

  Future<void> restore() async {
    try {
      // Off the phone, and only once it is known whose they are.
      final known = KnownCourses.instance.load();
      await client.restore();
      _wasConnected = _sameStudent = client.connected;
      if (client.connected) await known;
      if (mounted && client.connected) {
        unawaited(overview.refresh(asked: false));
        unawaited(_identify());
      }
      // Only now is it known. While restoring, and when that fails, the last
      // list stays.
      if (mounted && !client.connected) _stopSharing();
    } catch (_) {
      connectionError =
          'Ridge couldn’t open your saved sign-in. Sign in to Amathuba again.';
    }
    if (mounted) setState(() => restoring = false);
    _answerRequest();
  }

  DateTime? _shared;

  List<AmathubaCourse>? _named;

  /// Today and Schedule call a course what Amathuba calls it.
  void _shareNames() {
    final courses = overview.courses.value;
    // Those from the last time are already known, and say nothing new.
    if (courses == null ||
        overview.courses.synced == null ||
        identical(courses, _named)) {
      return;
    }
    _named = courses;
    KnownCourses.instance.publish(overview.orderedCourses);
    CourseNames.instance.fromAmathuba({
      // This year's site comes last here, so its name is the one that stays.
      for (final course in overview.orderedCourses.reversed)
        learningCourseCode(course): learningCourseTitle(course),
    });
  }

  /// Hands every newly loaded list to Today and the home-screen widgets. After
  /// a failed refresh they keep the older one with its older time.
  void _shareWork() {
    final work = overview.workPreview, synced = overview.work.synced;
    if (work != null && synced != null && synced != _shared) {
      _shared = synced;
      _coursework.publish(work, synced, later: overview.workLater);
    } else if (!client.connected && (_shared != null || _sameStudent)) {
      _stopSharing();
    }
  }

  void _stopSharing() {
    _shared = null;
    _sameStudent = false;
    _coursework.clear();
    // Whoever signs in next may be a different student.
    unawaited(AmathubaAccount.instance.ended());
  }

  /// Whose pins and read marks to show. Preloading asks for nothing extra: it
  /// knows the student from the last time.
  Future<void> _identify({bool again = false}) async {
    if (widget.preload || !client.connected) return;
    await AmathubaAccount.instance.identify(client, again: again);
    if (mounted) _countNews();
  }

  bool _answering = false;

  /// Opens the requested activity, now or when its work has loaded.
  void _answerRequest() {
    if (_answering || !widget.embedded || requestedActivity.value == null) {
      return;
    }
    _answering = true;
    // A request can also arrive while the tab is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _answering = false;
      final id = requestedActivity.value;
      if (!mounted || id == null || widget.preload || restoring) return;
      final work = overview.workPreview;
      final item = work?.where((item) => item.id == id).firstOrNull;
      if (client.connected &&
          item == null &&
          (overview.work.loading || overview.refreshing)) {
        return;
      }
      // Answered, or it cannot be. Either way it must not open later.
      requestedActivity.value = null;
      if (!client.connected || work == null) return;
      if (item != null && activityPage(item) != null) {
        openLearning(UctWebPage(title: item.title, url: activityPage(item)!));
      } else {
        openLearning(_workPage(AmathubaWorkFilter.toDo));
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _workPage(AmathubaWorkFilter filter) => AmathubaWorkPage(
    client: client,
    initialItems: overview.workPreview,
    pendingItems: overview.fullWork(),
    initialFilter: filter,
  );

  Future<void> connect() async {
    final signedIn = await signInToAmathuba(context, client);
    if (mounted && signedIn) {
      // Also when the last sign-in could not be read, and nobody said yet that
      // it is over.
      if (_sameStudent || _coursework.items == null) _coursework.clear();
      setState(() {
        _sameStudent = false;
        connectionError = null;
        _wasConnected = true;
      });
      unawaited(_identify(again: true));
      await overview.refresh();
    }
  }

  Future<void> openLearning(Widget page, {Object? from}) async {
    await (from == null
        ? ridgePush(context, page)
        : pushFromCover(context, from, page));
    if (!mounted) return;
    if (!client.connected) {
      _stopSharing();
      overview.clear();
      setState(() {});
    }
  }

  Future<void> disconnect() async {
    _wasConnected = false;
    await client.disconnect();
    // Also when this page is gone by now.
    await forgetAmathuba();
    if (!mounted) return;

    overview.clear();
    setState(() => connectionError = null);
  }

  /// The first list this phone ever sees is where "new" starts counting.
  void _countNews() {
    final updates = overview.updates.value;
    if (updates != null && seenReady) {
      UpdatesSeen.instance.begin(updates, overview.now());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.preload) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: Listenable.merge([overview, ?widget.store?.studentPortal]),
      builder: (context, _) {
        final connected = !restoring && client.connected;
        final page = widget.embedded
            ? RidgePage.tab(
                title: 'Amathuba',
                view: LandscapeView.amathuba,
                scrollKey: 'amathuba-overview',
                subtitle: connected ? _status() : null,
                actions: [_menu()],
                maxWidth: RidgeSpace.maxWide,
                controller: widget.scrollController,
                children: _children(context),
              )
            : RidgePage(
                title: 'Amathuba',
                scrollKey: 'amathuba-overview',
                subtitle: connected ? _status() : null,
                actions: [_menu()],
                maxWidth: RidgeSpace.maxWide,
                controller: widget.scrollController,
                children: _children(context),
              );
        if (!connected) return page;
        return RidgeRefresh(
          onRefresh: _refresh,
          refreshing: overview.refreshing,
          progressPercent: overview.refreshPercent,
          refreshLabel: overview.lastSynced == null
              ? 'Loading Amathuba'
              : 'Refreshing Amathuba',
          child: page,
        );
      },
    );
  }

  /// The student asked. Sections without anything to show say so themselves.
  Future<void> _refresh() async {
    await overview.refresh();
    if (!mounted) return;
    if (overview.work.loading) {
      // The page is ready without the deadlines, and so is the mountain.
      unawaited(overview.workSettled.then((_) => _tellTrouble()));
    } else {
      _tellTrouble();
    }
  }

  void _tellTrouble() {
    if (!mounted || overview.refreshing || overview.lastSynced == null) return;
    final trouble =
        overview.work.trouble ??
        overview.courses.trouble ??
        overview.updates.trouble;
    if (trouble == null) return;
    showLearningTrouble(
      context,
      trouble,
      onRetry: () {
        if (mounted) _refresh();
      },
    );
  }

  /// The one place that says how fresh all of this is.
  String _status() {
    final synced = overview.lastSynced;
    if (synced == null) {
      return overview.refreshing ? 'Loading your courses' : 'Not updated yet';
    }
    final now = uctTime(overview.now());
    return DateUtils.isSameDay(uctTime(synced), now)
        ? 'Updated ${hhmm(synced)}'
        : 'Updated ${inSentence(plainDeadline(synced, now))}';
  }

  Widget _menu() => RidgeActionMenu<String>(
    label: 'Amathuba options',
    onSelected: (value) {
      switch (value) {
        case 'refresh':
          if (!overview.refreshing) _refresh();
        case 'website':
          openLearning(
            const UctWebPage(
              title: 'Amathuba',
              url: 'https://amathuba.uct.ac.za/d2l/home',
            ),
          );
        case 'disconnect':
          disconnect();
      }
    },
    options: [
      if (client.connected && !restoring)
        const RidgeOption(
          'refresh',
          'Refresh now',
          icon: PhosphorIconsRegular.arrowsClockwise,
        ),
      const RidgeOption(
        'website',
        'Open Amathuba website',
        icon: PhosphorIconsRegular.globeSimple,
      ),
      if (client.connected)
        const RidgeOption(
          'disconnect',
          'Sign out of Amathuba',
          icon: PhosphorIconsRegular.linkBreak,
          destructive: true,
        ),
    ],
  );

  List<Widget> _children(BuildContext context) {
    if (restoring) return const [RidgeLoadingCards(count: 2)];
    if (!client.connected) {
      return [
        // It fades into the courses once the student is signed in.
        RidgeArrival(
          stamp: 'sign in',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (connectionError case final message?)
                Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.xl),
                  child: ReadableWidth(
                    child: RidgeNote(message, tone: RidgeTone.error),
                  ),
                ),
              RidgeSignIn(
                account: RidgeAccount.amathuba,
                title: 'Keep up with your courses',
                message: _wasConnected
                    ? 'Sign in again to see your courses and deadlines.'
                    : null,
                ended: _wasConnected,
                scene: DeskScene.courses,
                signedIn: widget.store?.studentPortal.authenticated ?? false,
                gives: const [
                  RidgeBenefit(
                    PhosphorIconsDuotone.calendarCheck,
                    'What’s due, here and on Home',
                    RidgeHue.disa,
                  ),
                  RidgeBenefit(
                    PhosphorIconsDuotone.megaphoneSimple,
                    'Announcements from your courses',
                    RidgeHue.atlantic,
                  ),
                  RidgeBenefit(
                    PhosphorIconsDuotone.chartBar,
                    'New marks and feedback',
                    RidgeHue.fynbos,
                  ),
                  RidgeBenefit(
                    PhosphorIconsDuotone.chats,
                    'Discussions you can reply to',
                    RidgeHue.erica,
                  ),
                ],
                onSignIn: connect,
              ),
            ],
          ),
        ),
      ];
    }
    return AmathubaOverview(
      controller: overview,
      store: widget.store,
      open: openLearning,
      openWork: (filter) => openLearning(_workPage(filter)),
    ).sections(context);
  }
}
