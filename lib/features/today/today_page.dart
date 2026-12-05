import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:transition_lab/transition_lab.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/campus_weather.dart';
import '../../data/exams/exam_details.dart';
import '../../data/exams/exam_sync.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/campus_weather.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_skeleton.dart';
import '../amathuba/amathuba_page.dart';
import '../exams/exam_widgets.dart';
import '../exams/exams_page.dart';
import '../mail/outlook_page.dart';
import '../student/student_service_page.dart';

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
  });

  final CampusStore store;
  final CampusBriefing briefing;
  final ScrollController scrollController;
  final ValueChanged<int> onNavigate;
  final VoidCallback onProfile;
  final VoidCallback onSafety;
  final VoidCallback onSignIn;
  final VoidCallback onShuttle;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> with WidgetsBindingObserver {
  final weather = CampusWeatherController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) weather.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      weather.start();
    } else {
      weather.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    weather.dispose();
    super.dispose();
  }

  int cascade = 0;

  Future<void> refresh() async {
    await Future.wait([
      widget.briefing.refresh(),
      weather.refresh(),
      widget.store.content.refresh(force: true),
      widget.store.examSync.refresh(),
    ]);
    if (mounted) setState(() => cascade++);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.store,
      weather,
      widget.briefing,
      widget.store.studentPortal,
      widget.store.examSync,
    ]),
    builder: (context, _) {
      final c = context.rc;
      final now = ClockScope.now(context);
      final date = DateTime.utc(now.year, now.month, now.day);
      final today = widget.briefing.events.where((e) {
        if (e.start == null) return false;
        final t = uctTime(e.start!);
        return t.year == date.year &&
            t.month == date.month &&
            t.day == date.day;
      }).toList()..sort((a, b) => a.start!.compareTo(b.start!));
      final upcoming = today
          .where((e) => (e.end ?? e.start)!.isAfter(DateTime.now()))
          .toList();
      final next = upcoming.isEmpty ? null : upcoming.first;
      final portal = widget.store.studentPortal;
      final exams = upcomingExams(
        portal.examEvents,
        now.subtract(const Duration(hours: 2)),
      );
      void openExams() => ridgePush(
        context,
        ExamsPage(sync: widget.store.examSync, store: widget.store),
      );
      final examWarning =
          examTimetableIsStale(
            portal.examsUpdated,
            now.subtract(const Duration(hours: 2)),
          )
          ? staleExamTimetableWarning
          : widget.store.examSync.needsInteraction
          ? 'Reconnect to keep your exam plan updated'
          : widget.store.examSync.error != null
          ? 'Update interrupted · Check your exam timetable'
          : portal.examsUpdated != null &&
                now
                        .subtract(const Duration(hours: 2))
                        .difference(portal.examsUpdated!) >
                    const Duration(minutes: 15)
          ? 'Check your timetable for the latest updates'
          : null;
      final name = portal.displayName?.split(' ').first;
      final sky =
          (widget.store.campusLight ? CampusSky.at(now) : CampusSky.brand)
              .forAppearance(Theme.of(context).brightness);
      final top = MediaQuery.paddingOf(context).top;
      final headerHeight =
          280 +
          top +
          (MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0) - 1) * 100;
      return RidgeRefresh(
        onRefresh: refresh,
        child: CustomScrollView(
          key: const PageStorageKey('today'),
          controller: widget.scrollController,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedBuilder(
                    animation: widget.scrollController,
                    child: _TodayGreeting(
                      topInset: top,
                      skyColor: sky.text,
                      now: now,
                      name: name,
                      weather: weather,
                      onSafety: widget.onSafety,
                      onProfile: widget.onProfile,
                    ),
                    builder: (context, greeting) {
                      final offset = widget.scrollController.hasClients
                          ? widget.scrollController.offset
                          : 0.0;
                      return CampusLandscape(
                        date: now,
                        weather: weather.reading?.kind,
                        height: headerHeight,
                        campusLight: widget.store.campusLight,
                        parallax: offset.clamp(0, 200),
                        pull: (-offset).clamp(0, 100),
                        stretch: (-offset).clamp(0.0, double.infinity),
                        child: RidgeEntrance(
                          child: Transform.translate(
                            offset: Offset(
                              0,
                              context.reduceMotion
                                  ? 0
                                  : offset.clamp(0, 180) * .35,
                            ),
                            child: Opacity(
                              opacity: (1 - offset.clamp(0, 180) / 200).clamp(
                                0,
                                1,
                              ),
                              child: greeting,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: headerHeight - 40),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 84),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (portal.authenticated && exams.isNotEmpty) ...[
                            RidgeEntrance(
                              replay: exams.first.start ?? 0,
                              child: ExamHomeCard(
                                event: exams.first,
                                remaining: exams.length,
                                onTap: openExams,
                                warning: examWarning,
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (exams.isEmpty || next != null)
                            RidgeEntrance(
                              key: ValueKey('next-$cascade'),
                              replay: widget.briefing.updatedAt ?? 0,
                              child:
                                  portal.authenticated &&
                                      widget.briefing.loading &&
                                      widget.briefing.updatedAt == null
                                  ? const RidgeLoadingCards()
                                  : next != null
                                  ? _nextCard(context, next)
                                  : RidgeCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            portal.authenticated
                                                ? 'Today'
                                                : 'Welcome to UCT',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                              color: c.ink2,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            portal.authenticated
                                                ? (now.weekday > 5
                                                      ? 'A little room to breathe.'
                                                      : 'You’re all caught up.')
                                                : 'Make yourself at home.',
                                            style: RidgeType.display(26),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            portal.authenticated
                                                ? 'No upcoming classes in your synced timetable. Your schedule is a tap away.'
                                                : 'Your classes, results and campus notices, arranged around your day.',
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: c.ink2,
                                              height: 1.5,
                                            ),
                                          ),
                                          const SizedBox(height: 18),
                                          RidgeButton(
                                            label: portal.authenticated
                                                ? 'See your schedule'
                                                : 'Sign in with UCT',
                                            icon:
                                                PhosphorIconsRegular.arrowRight,
                                            onPressed: portal.authenticated
                                                ? () => widget.onNavigate(1)
                                                : widget.onSignIn,
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                          if (upcoming.length > 1) ...[
                            const SizedBox(height: 8),
                            RidgeGroup(
                              children: upcoming
                                  .skip(1)
                                  .take(2)
                                  .map(
                                    (e) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            hhmm(e.start!),
                                            style: RidgeType.mono(
                                              color: c.ink2,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: c.course(e.courseCode),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              e.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          if (widget.briefing.error != null) ...[
                            const SizedBox(height: 12),
                            RidgeNote(widget.briefing.error!),
                          ],
                          const SizedBox(height: 12),
                          RidgeEntrance(
                            order: 1,
                            key: ValueKey('glance-$cascade'),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: RidgeCard(
                                      onTap: widget.onShuttle,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Icon(
                                                PhosphorIconsDuotone.bus,
                                                size: 23,
                                                color: c.fynbos,
                                              ),
                                              Flexible(
                                                child: Text(
                                                  'Timetables',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    color: c.ink2,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 24),
                                          Text(
                                            'The Jammie',
                                            style: RidgeType.display(24),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${widget.store.routes.length} routes · find your next ride',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: c.ink2,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: RidgeCard(
                                      onTap: () => ridgePush(
                                        context,
                                        OutlookPage(portal: portal),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            PhosphorIconsDuotone.envelopeSimple,
                                            size: 23,
                                            color: c.atlantic,
                                          ),
                                          const SizedBox(height: 24),
                                          Text(
                                            'Your inbox',
                                            style: RidgeType.display(24),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            portal.authenticated
                                                ? 'Open your UCT mail'
                                                : 'Connect your UCT mail',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: c.ink2,
                                              height: 1.4,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          RidgeSection(
                            'Your learning space',
                            action: 'Amathuba',
                            onAction: () =>
                                ridgePush(context, const AmathubaPage()),
                          ),
                          RidgeEntrance(
                            order: 2,
                            key: ValueKey('learning-$cascade'),
                            child: RidgeGroup(
                              children: [
                                RidgeRow(
                                  title: 'Pick up where you left off',
                                  subtitle:
                                      'Coursework, announcements and deadlines',
                                  icon: PhosphorIconsDuotone.graduationCap,
                                  color: c.erica,
                                  onTap: () =>
                                      ridgePush(context, const AmathubaPage()),
                                ),
                              ],
                            ),
                          ),
                          RidgeSection(
                            'From UCT',
                            action: portal.authenticated ? 'All notices' : null,
                            onAction: () => ridgePush(
                              context,
                              StudentServicePage(
                                portal: portal,
                                area: StudentArea.alerts,
                              ),
                            ),
                          ),
                          RidgeEntrance(
                            order: 3,
                            key: ValueKey('notices-$cascade'),
                            child: widget.briefing.alerts.isEmpty
                                ? RidgeCard(
                                    onTap: () => ridgePush(
                                      context,
                                      StudentServicePage(
                                        portal: portal,
                                        area: StudentArea.alerts,
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          PhosphorIconsDuotone.megaphone,
                                          color: c.amber,
                                          size: 23,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Stay in the loop',
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                portal.authenticated
                                                    ? 'You have no synced campus notices. Pull down to check again.'
                                                    : 'Sign in to see notices and updates from the university.',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: c.ink2,
                                                  height: 1.45,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : RidgeGroup(
                                    children: widget.briefing.alerts
                                        .take(3)
                                        .map(
                                          (a) => RidgeRow(
                                            title: a.title,
                                            subtitle: a.date == null
                                                ? null
                                                : campusDate(uctTime(a.date!)),
                                            icon:
                                                PhosphorIconsDuotone.megaphone,
                                            color: c.amber,
                                            onTap: () => ridgePush(
                                              context,
                                              AlertDetailPage(
                                                alert: a,
                                                portal: portal,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _nextCard(BuildContext context, StudentEvent event) {
    final c = context.rc;
    final color = c.course(event.courseCode);
    final minutes = event.start!.difference(DateTime.now()).inMinutes;
    final live = minutes <= 0;
    return RidgeCard(
      padding: EdgeInsets.zero,
      onTap: () => widget.onNavigate(1),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: live ? c.fynbos : c.amber,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          live
                              ? 'Now · ends ${hhmm(event.end ?? event.start!)}'
                              : minutes < 90
                              ? 'Next · in $minutes min'
                              : 'Next · ${hhmm(event.start!)}',
                          style: TextStyle(fontSize: 12.5, color: c.ink2),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.3,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      event.courseCode,
                      style: RidgeType.mono(color: c.ink2),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hhmm(event.start!),
                                style: RidgeType.display(32),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                event.location.isEmpty
                                    ? 'Venue to be confirmed'
                                    : event.location,
                                style: TextStyle(fontSize: 13, color: c.ink2),
                              ),
                            ],
                          ),
                        ),
                        RidgeRoundButton(
                          icon: PhosphorIconsRegular.personSimpleWalk,
                          label: 'Find your venue',
                          onTap: () => widget.onNavigate(2),
                          color: color,
                          background: color.withValues(alpha: .14),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayGreeting extends StatelessWidget {
  const _TodayGreeting({
    required this.topInset,
    required this.skyColor,
    required this.now,
    required this.name,
    required this.weather,
    required this.onSafety,
    required this.onProfile,
  });

  final double topInset;
  final Color skyColor;
  final DateTime now;
  final String? name;
  final CampusWeatherController weather;
  final VoidCallback onSafety;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Spacer(),
            RidgeRoundButton(
              icon: PhosphorIconsRegular.shieldCheck,
              label: 'Safety',
              size: 42,
              glass: true,
              onTap: onSafety,
              color: skyColor,
              background: Colors.white.withValues(
                alpha: Theme.of(context).brightness == Brightness.dark
                    ? .10
                    : .38,
              ),
            ),
            const SizedBox(width: 8),
            ZoomSource(
              tag: 'ridge-profile',
              borderRadius: 21,
              child: RidgePress(
                label: 'You',
                onTap: onProfile,
                child: Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: RidgeColors.peakNavy,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .45),
                      width: 2,
                    ),
                  ),
                  child: Text(
                    name?.substring(0, 1).toUpperCase() ?? 'U',
                    style: const TextStyle(
                      color: RidgeColors.cream,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${campusGreeting(now)},\n${name ?? 'Upper Campus'}.',
              style: RidgeType.display(38, color: skyColor),
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.35),
            ),
          ),
        ),
        const SizedBox(height: 16),
        CampusWeather(controller: weather, color: skyColor),
      ],
    ),
  );
}
