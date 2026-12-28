import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/campus/campus_weather.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../notices/notices_bell.dart';
import 'today_body.dart';
import 'today_header.dart';

/// What is next, and what do I need right now?
class TodayPage extends StatefulWidget {
  const TodayPage({
    super.key,
    required this.store,
    required this.briefing,
    required this.scrollController,
    required this.onNavigate,
    required this.onProfile,
    required this.onSafety,
    required this.onSignIn,
    required this.onShuttle,
    this.onEvent,
    this.onWeek,
    this.weather,
    this.restoring = false,
  });

  final CampusStore store;
  final CampusBriefing briefing;
  final ScrollController scrollController;
  final ValueChanged<int> onNavigate;
  final VoidCallback onProfile;
  final VoidCallback onSafety;
  final VoidCallback onSignIn;
  final VoidCallback onShuttle;

  /// Opens one class on its day. Without it, classes open Schedule.
  final ValueChanged<StudentEvent>? onEvent;

  /// Opens the week ahead.
  final VoidCallback? onWeek;

  /// Owned by the shell, which shares the same sky with every tab.
  final CampusWeatherController? weather;

  /// A saved session is still being checked, so it is too early to ask the
  /// student to sign in.
  final bool restoring;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  final _body = GlobalKey<TodayBodyState>();

  CampusStore get store => widget.store;

  Future<void> _refresh() => Future.wait([
    widget.briefing.refresh(),
    store.notices.refresh(force: true),
    store.inbox.refresh(asked: true),
    ?widget.weather?.refresh(),
    store.content.refresh(force: true),
    store.examSync.refresh(),
  ]);

  /// For a student who wants to know now. Without any classes on the page, the
  /// page itself says what went wrong.
  Future<void> _ask() async {
    _body.currentState?.arrangeAgain();
    await _refresh();
    final trouble = store.studentPortal.offline
        ? Trouble.offline
        : widget.briefing.trouble;
    if (!mounted || trouble == null || widget.briefing.eventsAt == null) {
      return;
    }
    showRidgeTrouble(context, trouble, onRetry: _ask);
  }

  @override
  Widget build(BuildContext context) => RidgeRefresh(
    onRefresh: _ask,
    child: CustomScrollView(
      key: const PageStorageKey('today'),
      controller: widget.scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        ListenableBuilder(
          listenable: Listenable.merge([store, store.studentPortal]),
          builder: (context, _) {
            final sky = RidgeSkyScope.maybeOf(context);
            final name = store.studentPortal.firstName;
            return TodayHeader(
              name: name == null || name.isEmpty ? null : name,
              weather: widget.weather,
              kind: sky?.weather,
              campusLight: sky?.campusLight ?? store.campusLight,
              bell: (color) => NoticesBell(store: store, color: color),
              onSafety: widget.onSafety,
              onProfile: widget.onProfile,
            );
          },
        ),
        SliverToBoxAdapter(
          child: TodayBody(
            key: _body,
            store: store,
            briefing: widget.briefing,
            weather: widget.weather,
            restoring: widget.restoring,
            onNavigate: widget.onNavigate,
            onSignIn: widget.onSignIn,
            onShuttle: widget.onShuttle,
            onEvent: widget.onEvent,
            onWeek: widget.onWeek,
            onRetry: _ask,
          ),
        ),
        const SliverToBoxAdapter(
          child: SizedBox(height: RidgeDock.contentClearance + RidgeSpace.xl),
        ),
      ],
    ),
  );
}
