import 'package:material_ui/material_ui.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../core/course_names.dart';
import '../../core/home_widgets/coursework_feed.dart';
import '../../core/week/week_ahead.dart';
import '../../core/week/week_source.dart';
import '../../data/personal/personal_calendar.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/schedule/student_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_skeleton.dart';
import '../amathuba/amathuba_work_page.dart';
import '../amathuba/open_activity.dart';
import '../campus_info/academic_dates_page.dart';
import '../personal/personal_sheets.dart';
import '../schedule/schedule_agenda.dart';
import '../schedule/schedule_event_sheet.dart';
import '../student/student_login_page.dart';
import 'week_days.dart';
import 'week_header.dart';
import 'week_offer.dart';
import 'week_work.dart';

/// Opens the week of [monday], or the one that lies ahead: this one, and from
/// Saturday on the next.
Future<void> openWeekAhead(
  BuildContext context, {
  required CampusStore store,
  required CampusBriefing briefing,
  CalendarReminders? reminders,
  DateTime? monday,
}) => ridgePush<void>(
  context,
  WeekPage(
    store: store,
    briefing: briefing,
    reminders: reminders,
    monday: monday,
  ),
);

/// One week at a glance: what it holds, what to work on first, and day by day
/// what is on.
class WeekPage extends StatefulWidget {
  const WeekPage({
    super.key,
    required this.store,
    required this.briefing,
    this.reminders,
    this.monday,
    this.coursework,
  });

  final CampusStore store;
  final CampusBriefing briefing;
  final CalendarReminders? reminders;

  /// Of this week or the next. Without it, the week that lies ahead.
  final DateTime? monday;

  /// The one that Home and the widgets read, unless a test has its own.
  final CourseworkFeed? coursework;

  @override
  State<WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends State<WeekPage> {
  late final _source = WeekSource(
    briefing: widget.briefing,
    personal: widget.store.personal,
    live: widget.store.live,
    coursework: widget.coursework,
  );

  /// The week in view. It stays when midnight passes.
  late DateTime? _monday = widget.monday;
  var _days = GlobalKey<WeekDaysState>();

  CampusStore get _store => widget.store;
  StudentPortal get _portal => widget.briefing.portal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _monday ??= weekAheadOf(ClockScope.now(context));
  }

  void _show(DateTime monday) => setState(() {
    _monday = monday;
    _days = GlobalKey();
  });

  void _openEvent(StudentEvent event) => event is OwnEvent
      ? openPersonalItem(context, _store, event.item.id)
      : showEventDetail(
          context,
          event,
          store: _store,
          reminders: widget.reminders,
        );

  void _openDue(TaskItem item) => switch (item.work) {
    final work? => openActivity(context, work),
    null => openPersonalItem(context, _store, item.id),
  };

  Future<void> _setDone(PersonalTask task, bool done) async {
    try {
      final change = await _store.personal.setTaskDone(task.id, done);
      if (!mounted) return;
      showRidgeToast(
        context,
        '${task.title} is done',
        action: 'Undo',
        onAction: () => undoPersonalChange(context, change),
      );
    } on PersonalSaveException catch (error) {
      if (mounted) showRidgeToast(context, error.message);
    }
  }

  Future<void> _signIn() => StudentLoginPage.open(context, _portal);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: Listenable.merge([
        _source.changes,
        CourseNames.instance,
        ?widget.reminders,
      ]),
      builder: (context, _) {
        final now = ClockScope.now(context);
        final week = _source.read(_monday!, at: campusInstant(now));
        final thisMonday = campusDay(now)
            .subtract(Duration(days: now.weekday - 1));
        final isNext = week.monday.isAfter(thisMonday);
        return RidgeRefresh(
          onRefresh: widget.briefing.refresh,
          refreshLabel: 'Checking your week',
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              WeekHeader(
                week: week,
                isNext: isNext,
                onOther: () => _show(
                  isNext ? thisMonday : thisMonday.add(const Duration(days: 7)),
                ),
                onDay: (day) => _days.currentState?.show(day),
              ),
              SliverPadding(
                padding: ridgeGutters(
                  context,
                  max: RidgeSpace.maxWide,
                ).copyWith(top: RidgeSpace.l),
                sliver: SliverList.list(children: _body(week, now)),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: RidgeSpace.xxl + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  List<Widget> _body(WeekAhead week, DateTime now) {
    final waiting =
        week.classes == WeekPart.missing &&
        !_store.personal.lapsed &&
        (widget.briefing.loading || _portal.session == .unconfirmed) &&
        !_portal.offline;
    final offer = switch (widget.reminders) {
      final reminders? when WeekOffer.isOpen(reminders) && !week.isEmpty =>
        WeekOffer(reminders),
      _ => null,
    };
    return [
      if (_trouble(week) case final note?)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            constraints: const BoxConstraints(maxWidth: RidgeSpace.maxContent),
            padding: const EdgeInsets.only(bottom: RidgeSpace.xl),
            child: note,
          ),
        ),
      if (waiting && week.isEmpty)
        const RidgeLoadingCards(count: 2)
      else if (week.isEmpty && _portal.session == .visitor)
        _nothing()
      else
        RidgeColumns(
          flow: true,
          minWidth: 330,
          maxColumns: 2,
          gap: RidgeSpace.xxl,
          runGap: RidgeSpace.xxl,
          children: [
            if (WeekFirst.has(week, now))
              _Part(
                'First up',
                child: WeekFirst(
                  week: week,
                  now: now,
                  onDue: _openDue,
                  onEvent: _openEvent,
                  onDone: _setDone,
                  onPlan: (free, title) => addPersonalItem(
                    context,
                    _store,
                    start: free.start,
                    end: free.end,
                    title: title,
                  ),
                  onAmathuba: () => ridgePush(
                    context,
                    AmathubaWorkPage(client: AmathubaClient.instance),
                  ),
                ),
              ),
            _Part(
              'Day by day',
              action: week.due.isEmpty ? null : 'All tasks',
              onAction: () => openTasks(context, _store),
              note: workReach(week),
              child: WeekDays(
                key: _days,
                week: week,
                now: now,
                onEvent: _openEvent,
                onDue: _openDue,
                onDate: (date) => ridgePush(
                  context,
                  AcademicDatesPage(store: _store, day: date.first),
                ),
              ),
            ),
            if (_portal.session == .visitor) _signInCard(),
            ?offer,
          ],
        ),
    ];
  }

  /// For somebody without an account who has not added anything yet.
  Widget _nothing() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeCard(
        child: RidgeEmpty(
          compact: true,
          title: 'Nothing in this week yet',
          message:
              'Add a shift, a practice or something to hand in, and it '
              'shows up here.',
          action: RidgeButton(
            label: 'Add something',
            onPressed: () => addPersonalItem(context, _store, day: _monday),
          ),
        ),
      ),
      const SizedBox(height: RidgeSpace.xl),
      _signInCard(),
    ],
  );

  Widget _signInCard() => RidgeSignIn.section(
    title: 'See your classes, tests and deadlines here too',
    onSignIn: _signIn,
  );

  /// What a student has to know about how much of this is there.
  Widget? _trouble(WeekAhead week) {
    final briefing = widget.briefing;
    if (_portal.session == .ended) {
      return RidgeSignIn.section(
        ended: true,
        message: week.classes == WeekPart.missing
            ? 'Sign in again to see your classes and tests.'
            : 'Sign in again to see changes to your classes.',
        onSignIn: _signIn,
      );
    }
    if (week.classes == WeekPart.missing && _portal.offline) {
      return RidgeOfflineNote(
        waiting: 'Your classes and tests',
        onRetry: _portal.restore,
      );
    }
    if (week.classes != WeekPart.partly && briefing.error == null) return null;
    if (briefing.eventsAt case final at? when !briefing.eventsPartial) {
      return RidgeUpdated(
        at,
        goodFor: StudentTimetable.goodFor,
        loading: briefing.loading,
        onRetry: briefing.refresh,
      );
    }
    return briefing.error == null
        ? null
        : RidgeNote(
            briefing.error!,
            action: 'Try again',
            onAction: briefing.refresh,
          );
  }
}

/// A titled part that can stand in any column.
class _Part extends StatelessWidget {
  const _Part(
    this.title, {
    required this.child,
    this.action,
    this.onAction,
    this.note,
  });

  final String title;

  /// Under [child].
  final String? note;
  final String? action;
  final VoidCallback? onAction;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeSection(title, first: true, action: action, onAction: onAction),
      child,
      if (note case final note?)
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: Text(note, style: context.type.meta),
        ),
    ],
  );
}
