import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/home_widgets/coursework_feed.dart';
import '../../data/campus/campus_weather.dart';
import '../../data/campus_info/academic_dates.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/study/focus_log.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/scene_light.dart';
import '../../ui/landscape/weather_sky.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/course_labels.dart';
import '../amathuba/known_courses.dart';
import '../campus_info/academic_dates_page.dart';
import '../campus_info/campus_event_page.dart';
import '../campus_info/library_hours_page.dart';
import '../campus_info/wellness_page.dart';
import '../exams/exams_page.dart';
import '../mail/mail_glance.dart';
import '../mail/outlook_page.dart';
import '../notices/notices_card.dart';
import '../notices/ridge_notice.dart';
import '../practical/practical_topics.dart';
import '../start/start_now.dart';
import '../start/start_tile.dart';
import 'pins/today_pins.dart';
import '../study/study_entries.dart';
import 'tiles/tile_dates.dart';
import 'tiles/tile_hours.dart';
import 'tiles/tile_jammie.dart';
import 'tiles/tile_small.dart';
import 'tiles/tile_weather.dart';
import 'tiles/tile_week.dart';
import 'today_due.dart';
import 'today_facts.dart';
import 'today_jammie.dart';
import 'today_moment.dart';
import 'today_plan.dart';

/// What every tile has to say right now. One with nothing true to say is not
/// there.
class TodayTiles {
  TodayTiles({
    required this.store,
    required this.briefing,
    required this.plan,
    required this.facts,
    required this.onShuttle,
    required this.onOpen,
    this.onWeek,
    this.alert,
    this.weather,
  });

  final CampusStore store;
  final CampusBriefing briefing;
  final TodayPlan plan;
  final TodayFacts facts;
  final VoidCallback onShuttle;
  final ValueChanged<TodayItem> onOpen;

  /// Opens the week ahead, which has no tile without it.
  final VoidCallback? onWeek;

  /// The notice that already has a line at the top of the page.
  final RidgeNotice? alert;
  final CampusWeatherController? weather;

  DateTime get now => plan.now;

  late final _due = dueSoon(
    now,
    work: CourseworkFeed.instance.items ?? const [],
    tasks: store.personal.tasks,
  );

  late final _jammie = JammieToday.of(
    store,
    now,
    vacation: facts.year?.seasonOn(now)?.kind == AcademicKind.vacation,
  );
  late final _mail = MailGlance.of(store.studentPortal).value;
  late final int _studied = store.study.focus.log.minutes(
    FocusLog.weekOf(store.study.focus.now),
  );
  late final _start = StartNow.of(store, now);
  late final _week = onWeek == null ? null : WeekTile.of(store, briefing, now);
  late final _gym = facts.gym?.runs(now) ?? false ? facts.gym : null;

  /// Exams, holidays, events and what is marked for a whole later day.
  late final _dates = nextDates([
    for (final exam in plan.exams)
      if (exam != plan.closeExam &&
          !(plan.examDay?.has(exam) ?? false) &&
          plan.daysTo(exam) <= 60)
        ComingOther(
          _dayOf(uctTime(exam.start!)),
          '${examName(exam)} exam',
          detail: [
            clockTime(uctTime(exam.start!)),
            if (exam.location.isNotEmpty) exam.location,
          ].join(' · '),
          source: exam,
          start: uctTime(exam.start!),
          isExam: true,
        ),
    if (plan.allDayLater case final item?)
      ComingOther(item.day, item.title, detail: 'all day', source: item),
    if (facts.holidays case [final first, ...])
      ComingHoliday(first.first, first.name, last: facts.holidays.last.last),
    for (final event in facts.events) ComingEvent(event),
  ]);
  late final _topic = switch (facts.guide) {
    final guide? => practicalTopic(guide.topic),
    null => null,
  };

  static DateTime _dayOf(DateTime time) =>
      DateTime.utc(time.year, time.month, time.day);

  /// What the student has pinned right above says it already.
  late final Set<TodayTile> pinned = {
    if (TodayShelf.of(store).showsMail) TodayTile.mail,
  };

  bool has(TodayTile tile) => !pinned.contains(tile) && _has(tile);

  bool _has(TodayTile tile) => switch (tile) {
    TodayTile.start => _start.onHome,
    TodayTile.week => _week != null,
    TodayTile.due => _due.isNotEmpty,
    // It stays while another campus loads, or there would be no way back. With
    // an answer that is over, it has nothing to say.
    TodayTile.weather =>
      (weather?.known ?? false) &&
          (weather!.reading?.ahead(now, count: 2).isNotEmpty ?? true),
    TodayTile.jammie => _jammie != null,
    TodayTile.libraries => facts.libraries != null || _gym != null,
    TodayTile.study => _studied > 0,
    TodayTile.mail =>
      store.studentPortal.session == StudentSession.active &&
          (_mail?.unread ?? 0) > 0,
    TodayTile.dates => _dates.isNotEmpty,
    // The start of the year has the parking disc on its list.
    TodayTile.guide =>
      _topic != null && !(_topic.id == 'parking' && _start.onHome),
    TodayTile.notices => store.notices.all.any(
      (notice) =>
          notice.unread &&
          notice.kind != NoticeKind.overdue &&
          notice.id != alert?.id &&
          // Older ones are on the page of all notices.
          (notice.date == null || now.difference(notice.date!).inDays < 14),
    ),
  };

  /// What will not wait for its usual place.
  Set<TodayTile> get pressing => {
    if (_due.any((item) => item.late || campusDaysBetween(now, item.at) == 0))
      TodayTile.due,
    if (facts.libraries?.unusual ?? false) TodayTile.libraries,
  };

  /// One figure, which needs half a row.
  static bool isSmall(TodayTile tile) =>
      tile == TodayTile.mail || tile == TodayTile.study;

  /// [half] as wide as the others, beside another small one.
  Widget build(BuildContext context, TodayTile tile, {bool half = false}) {
    void open(Widget page) => ridgePush(context, page);
    switch (tile) {
      case TodayTile.start:
        return StartTile(store: store);
      case TodayTile.week:
        return WeekTile(
          week: _week!,
          now: now,
          light: _light(context),
          onTap: onWeek!,
        );
      case TodayTile.due:
        return DueTile(
          store: store,
          due: _due,
          now: now,
          checked: CourseworkFeed.instance.synced,
        );
      case TodayTile.weather:
        return CampusWeatherTile(weather: weather!, now: now);
      case TodayTile.jammie:
        return JammieTile(
          jammie: _jammie!,
          light: _light(context),
          onTap: onShuttle,
        );
      case TodayTile.libraries:
        return OpenNowTile(
          libraries: facts.libraries,
          gym: _gym,
          light: _light(context),
          books: _books(context),
          onLibraries: () => openLibraryHours(context, store),
          onGym: () => open(WellnessPage(store: store)),
        );
      case TodayTile.study:
        return StudyTile(
          minutes: _studied,
          onTap: () => openStudyPlanner(context, store),
          half: half,
        );
      case TodayTile.mail:
        final at = uctTime(_mail!.at);
        return MailTile(
          unread: _mail.unread,
          at: now.difference(at).inMinutes >= 15 ? 'at ${clockTime(at)}' : null,
          onTap: () => open(OutlookPage(portal: store.studentPortal)),
          half: half,
        );
      case TodayTile.dates:
        return ComingTile(
          store: store,
          dates: _dates,
          now: now,
          onOpen: (date) => switch (date) {
            ComingHoliday() => open(
              AcademicDatesPage(store: store, day: date.day),
            ),
            ComingEvent(:final event) => open(
              CampusEventPage(store: store, event: event),
            ),
            ComingOther(source: final TodayItem item) => onOpen(item),
            ComingOther() => open(
              ExamsPage(sync: store.examSync, store: store),
            ),
          },
        );
      case TodayTile.guide:
        return GuideTile(
          title: _topic!.title,
          why: facts.guide!.why,
          icon: _topic.icon,
          hue: _topic.hue,
          onTap: () => openPracticalGuide(context, store, _topic.id),
        );
      case TodayTile.notices:
        return NoticesCard(store: store);
    }
  }

  /// The painted tiles stand under the sky of the weather above them.
  SceneLight _light(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final hour = weather?.reading?.ahead(now, count: 1).firstOrNull;
    return SceneLight.at(
      now,
      brightness,
      sky: hour == null ? null : SkyScene(hour, now, brightness).sky,
      weather: hour?.kind,
    );
  }

  /// The student's courses on the shelves, or some of every colour.
  List<Color> _books(BuildContext context) {
    final courses = {
      ...?KnownCourses.instance.all?.map(courseSeed),
      for (final item in [...plan.ahead, ...plan.nextDay])
        if (item.courseCode.isNotEmpty) item.courseCode,
      for (final exam in plan.exams)
        if (exam.courseCode.isNotEmpty) exam.courseCode,
    }.take(6);
    final own = {
      for (final course in courses) context.rc.coursePaint(course).solid,
    };
    return [...own, if (own.length < 3) ...context.rc.solids];
  }
}
