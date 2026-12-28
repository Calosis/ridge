import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/shuttles/place_search.dart';
import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/exams/exam_day.dart';
import '../../../data/exams/exam_details.dart' show upcomingExams;
import '../../../data/exams/exam_outlook.dart';
import '../../../data/exams/exam_release.dart' show ExamManual;
import '../../../data/exams/exam_rules.dart';
import '../../../data/exams/exam_sync.dart';
import '../../../data/exams/exam_way.dart';
import '../../../data/freshness.dart';
import '../../../data/live/live.dart';
import '../../../data/personal/personal_models.dart' show campusInstant;
import '../../../data/portal/student_models.dart' show clockTime;
import '../../../data/shuttles/shuttle_departures.dart'
    show shuttleFreshness, shuttleStopName;
import '../../../data/shuttles/shuttle_journeys.dart' show JourneyLeg;
import '../../../data/shuttles/shuttle_places.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/common.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_live.dart';
import '../../../ui/ridge_refresh.dart';
import '../../../ui/ridge_skeleton.dart';
import '../../schedule/find_venue.dart';
import '../../shuttles/journeys/journey_place_picker.dart';
import '../exam_cards.dart';
import '../exam_reminder_switch.dart';
import '../exam_stage.dart';
import '../exam_sync_widgets.dart';
import 'exam_day_facts.dart';
import 'exam_day_header.dart';
import 'exam_day_parts.dart';
import 'exam_day_rules.dart';

/// Everything for the day of an exam, in the order a student needs it: where
/// and which seat, when to leave, the hours in the hall, what to bring, and
/// what to do when something goes wrong. When it is over there is nothing left
/// to ask, and it says so.
class ExamDayPage extends StatefulWidget {
  const ExamDayPage({
    super.key,
    required this.store,
    required this.day,
    this.placeSearch,
  });

  final CampusStore store;

  /// A campus date.
  final DateTime day;
  final ShuttlePlaceSearch? placeSearch;

  @override
  State<ExamDayPage> createState() => _ExamDayPageState();
}

class _ExamDayPageState extends State<ExamDayPage> {
  CampusStore get store => widget.store;
  LiveFeed<ExamManual> get _manual => store.live.examManual;

  late final _changes = Listenable.merge([
    store,
    store.studentPortal,
    store.personal,
    store.examSync,
    store.examWatch.start,
    _manual,
  ]);

  /// Whether Ridge is still finding out if it may ask for the rules.
  bool _reading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_readRules());
  }

  Future<void> _readRules({bool asked = false}) async {
    if (asked) setState(() => _reading = true);
    await store.examWatch.openRules(asked: asked);
    if (mounted) setState(() => _reading = false);
  }

  Future<void> _chooseStart() async {
    final space = store.personal.space;
    final search = widget.placeSearch ?? ShuttlePlaceSearch();
    final place = await showRidgeSheet<JourneyPlace>(
      context,
      title: 'Where do you leave from?',
      scrollable: false,
      builder: (_) => JourneyPlacePicker(
        store: store,
        stops: examStops(store),
        search: search,
        // Where they are now says nothing about tomorrow morning.
        starting: false,
      ),
    );
    if (widget.placeSearch == null) search.dispose();
    // Somebody else may be here by now.
    if (place == null || store.personal.space != space) return;
    await store.examWatch.start.choose(place);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final now = ClockScope.now(context);
      final day = examDayOn(store, widget.day, now);
      if (day == null) {
        return const RidgePage(
          title: 'Exam day',
          children: [
            RidgeEmpty(
              title: 'No exam on this day',
              message: 'It isn’t in your timetable any more.',
            ),
          ],
        );
      }
      return Scaffold(
        body: RidgeRefresh(
          onRefresh: () => refreshExams(context, store.examSync),
          child: CustomScrollView(
            key: const PageStorageKey('ridge-page-exam-day'),
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              ExamDayHeader(day: day, paper: day.lead),
              SliverPadding(
                padding: ridgeGutters(
                  context,
                  max: context.window.compact
                      ? RidgeSpace.maxContent
                      : RidgeSpace.maxWide,
                ).copyWith(top: RidgeSpace.l),
                sliver: SliverToBoxAdapter(child: _content(context, day)),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _content(BuildContext context, ExamDay day) {
    final paper = day.lead, now = day.now;
    if (day.isOver) return _over(context, day);

    final rules = _rules(paper);
    return RidgeColumns(
      flow: true,
      maxColumns: 2,
      minWidth: 300,
      gap: RidgeSpace.xl,
      // What a section leaves over its title, so that it needs none here.
      runGap: 20,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: ridgeCascade([
            _place(context, paper, now),
            if (paper.hasVenue && !paper.begunBy(now)) ..._way(context, paper),
          ]),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: ridgeCascade([
            if (paper.isAtUct)
              ..._bring(context, rules, paper)
            else if (!paper.isOwn) ...[
              const RidgeSection('If something goes wrong', first: true),
              const _ExamsOffice(),
            ],
          ]),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: ridgeCascade([
            if (day.later.isNotEmpty) ...[
              RidgeSection(
                day.isToday ? 'Later today' : 'Later that day',
                first: true,
              ),
              for (final later in day.later)
                Padding(
                  padding: const EdgeInsets.only(bottom: RidgeSpace.m),
                  child: later.isOwn
                      ? RidgeCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                examHoursOf(later),
                                style: context.type.heading,
                              ),
                              const SizedBox(height: RidgeSpace.s),
                              ExamDayName(later),
                              if (later.info.venue.isNotEmpty) ...[
                                const SizedBox(height: RidgeSpace.m),
                                Text(
                                  later.info.venue,
                                  style: context.type.lead,
                                ),
                              ],
                            ],
                          ),
                        )
                      : ExamCard(
                          event: later.event,
                          store: store,
                          dated: false,
                          note: examNote(store.examSync, later.event, now),
                        ),
                ),
            ],
            // It is about the exams from UCT.
            if (!paper.isOwn) ExamReminderSwitch(watch: store.examWatch),
          ]),
        ),
      ],
    );
  }

  Widget _place(BuildContext context, ExamPaper paper, DateTime now) {
    final portal = store.studentPortal;
    final note = paper.isOwn
        ? null
        : changeWords(store.examSync.changesOf(paper.event), now);
    return RidgeCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExamDayName(paper),
          const SizedBox(height: 20),
          ExamDayPlace(paper),
          if (note != null) ...[
            const SizedBox(height: RidgeSpace.m),
            QuietWarning(note),
          ],
          if (paper.waitsForSeat) ...[
            const SizedBox(height: RidgeSpace.l),
            Text(
              'UCT’s Exams Office gives out the seats. Ridge shows yours as '
              'soon as it is in your timetable. Pull down to look again.',
              style: context.type.meta,
            ),
          ],
          if (paper.hasVenue) ...[
            const SizedBox(height: 20),
            RidgeButton(
              label: 'Find the venue',
              icon: PhosphorIconsRegular.personSimpleWalk,
              expand: true,
              onPressed: () => findVenue(context, store, paper.info.venue),
            ),
          ],
          if (!paper.isOwn) ...[
            const SizedBox(height: RidgeSpace.m),
            RidgeUpdated(
              portal.examsUpdated,
              goodFor: ExamSync.goodFor,
              loading: store.examSync.loading,
              onRetry: () => refreshExams(context, store.examSync),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _way(BuildContext context, ExamPaper paper) {
    final now = ClockScope.now(context);
    final trip = ExamTrip.of(store, paper, now);
    if (!trip.located) return const [];

    final type = context.type;
    final from = trip.from, way = trip.way;
    return [
      const RidgeSection('The way there'),
      RidgeCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (from == null) ...[
              Text('Where do you leave from?', style: type.lead),
              const SizedBox(height: RidgeSpace.xs),
              Text(
                'Choose a place or a stop, and Ridge says when to leave. It '
                'stays on this phone.',
                style: type.meta,
              ),
            ] else if (way == null) ...[
              Text('Ridge knows no way in time', style: type.lead),
              const SizedBox(height: RidgeSpace.xs),
              Text(
                'It’s too far to walk from ${from.name}, and none of the '
                'Jammies in UCT’s timetable is there before the exam.',
                style: type.meta,
              ),
            ] else ...[
              _Leave(way),
              const SizedBox(height: 20),
              ExamMoments(_steps(way, paper)),
              const SizedBox(height: RidgeSpace.l),
              for (final (i, line) in _doubts(way).indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : RidgeSpace.xs),
                  child: Text(line, style: type.meta),
                ),
              if (oldTimes(way, now) case (:final readAt)?) ...[
                const SizedBox(height: RidgeSpace.m),
                if (readAt == null)
                  Text(shuttleFreshness(null, now), style: type.meta)
                else
                  RidgeUpdated(readAt, goodFor: GoodFor.today),
              ],
            ],
            const SizedBox(height: RidgeSpace.l),
            RidgeButton(
              label: from == null ? 'Choose a place' : 'Leave from elsewhere',
              icon: PhosphorIconsRegular.mapPin,
              variant: RidgeButtonStyle.tonal,
              expand: true,
              onPressed: _chooseStart,
            ),
          ],
        ),
      ),
    ];
  }

  static List<ExamMoment> _steps(ExamWay way, ExamPaper paper) => [
    if (!way.isFromStop || !way.isInTime)
      (
        at: way.leave,
        title: way.isFromStop
            ? 'At the ${way.from.name} stop'
            : 'Leave ${way.from.name}',
        detail: null,
      ),
    for (final leg in way.journey?.legs ?? const <JourneyLeg>[]) ...[
      (
        at: leg.board.at,
        title: 'Jammie ${leg.run.numbers}',
        detail: 'from ${shuttleStopName(leg.board.stop)}',
      ),
      (at: leg.alight!.at, title: 'Get off at ${leg.to}', detail: null),
    ],
    (
      at: way.arrive,
      title: paper.info.venue,
      detail: 'About ${way.walk} min on foot',
    ),
  ];

  /// What of it is UCT's, and what is only Ridge's.
  static List<String> _doubts(ExamWay way) => [
    if (way.journey != null)
      [
        'Jammie times are from UCT’s timetable, and a bus can be late.',
        if (way.earlier case final earlier?)
          'The one before leaves at ${clockTime(earlier.departure)}.',
      ].join(' '),
    way.isInTime
        ? 'Ridge estimates the walk, and adds half an hour of its own before '
              'the start.'
        : 'Ridge estimates the walk.',
  ];

  /// Null when UCT's page says something else by now, or was never read.
  ExamRules? _rules(ExamPaper paper) => !paper.isAtUct
      ? null
      : switch (_manual.value) {
          LiveCopy(:final value, :final problem)
              when problem != LiveProblem.changed =>
            value.rules,
          _ => null,
        };

  List<Widget> _bring(BuildContext context, ExamRules? rules, ExamPaper paper) {
    if (rules != null && ExamThings.hasAny(rules)) {
      return [
        ExamThings(rules),
        ..._hours(paper, rules),
        const RidgeSection('If something goes wrong'),
        ExamTroubles(rules, paper),
        const SizedBox(height: RidgeSpace.m),
        const _ExamsOffice(),
        LiveSourceLine(_manual),
      ];
    }
    final waiting = _reading || _manual.value is LiveWaiting && _reading;
    return [
      const RidgeSection('What to bring', first: true),
      if (waiting)
        const RidgeLoadingCards(count: 1)
      else
        RidgeCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'UCT’s rules for exams aren’t on this phone',
                style: context.type.lead,
              ),
              const SizedBox(height: RidgeSpace.xs),
              Text(
                'They say what to bring and what stays off your desk. Loading '
                'them takes about half a megabyte of data.',
                style: context.type.meta,
              ),
              const SizedBox(height: RidgeSpace.l),
              RidgeButton(
                label: 'Load the rules',
                variant: RidgeButtonStyle.tonal,
                expand: true,
                onPressed: () => _readRules(asked: true),
              ),
              RidgeButton(
                label: 'Read them at UCT',
                variant: RidgeButtonStyle.quiet,
                expand: true,
                onPressed: () =>
                    openLink(context, OfficialPage.examPolicy.address),
              ),
            ],
          ),
        ),
      ..._hours(paper, rules),
      const SizedBox(height: RidgeSpace.m),
      const _ExamsOffice(),
    ];
  }

  /// What the timetable gives without the rules is little, but certain.
  static List<Widget> _hours(ExamPaper paper, ExamRules? rules) {
    final hours = examHours(paper, rules);
    if (hours.length < 2) return const [];
    return [
      const RidgeSection('During the exam'),
      RidgeCard(padding: const EdgeInsets.all(20), child: ExamMoments(hours)),
    ];
  }

  /// Nobody is asked how it went.
  Widget _over(BuildContext context, ExamDay day) {
    final next = upcomingExams(
      store.studentPortal.examEvents,
      campusInstant(day.now),
    ).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExamDayName(day.lead),
              const SizedBox(height: RidgeSpace.l),
              Text('This exam is over.', style: context.type.body),
            ],
          ),
        ),
        if (next != null) ...[
          const RidgeSection('Your next exam'),
          ExamCard(
            event: next,
            store: store,
            note: examNote(store.examSync, next, day.now),
          ),
        ],
      ],
    );
  }
}

/// The one thing to know about the way.
class _Leave extends StatelessWidget {
  const _Leave(this.way);

  final ExamWay way;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            way.isInTime && way.isFromStop
                ? 'Be at the ${way.from.name} stop by'
                : way.isInTime
                ? 'Leave by'
                : way.journey == null
                ? 'If you leave now, you are there at about'
                : 'The next Jammie is there at about',
            style: type.lead,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              clockTime(way.isInTime ? way.leave : way.arrive),
              style: type.figure(46),
            ),
          ),
          if (way.isInTime)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xs),
              child: Text(
                'to be at the venue by ${clockTime(way.aim)}',
                style: type.meta,
              ),
            ),
        ],
      ),
    );
  }
}

/// Whoever can help on the day. Both were on the first page of UCT's exam site,
/// https://examtimetable.uct.ac.za/, on 28 December 2026.
class _ExamsOffice extends StatelessWidget {
  const _ExamsOffice();

  @override
  Widget build(BuildContext context) => RidgeGroup(
    children: [
      RidgeRow(
        title: 'Call the Exams Office',
        subtitle: '021 650 3694',
        icon: PhosphorIconsDuotone.phone,
        color: context.rc.kelp,
        external: true,
        onTap: () => openLink(context, 'tel:0216503694'),
      ),
      RidgeRow(
        title: 'Write to the Exams Office',
        subtitle: 'ExamsOffice@uct.ac.za',
        icon: PhosphorIconsDuotone.envelopeSimple,
        color: context.rc.atlantic,
        external: true,
        onTap: () => openLink(context, 'mailto:ExamsOffice@uct.ac.za'),
      ),
    ],
  );
}
