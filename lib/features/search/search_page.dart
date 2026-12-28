import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/building_source.dart';
import '../../data/live/live.dart';
import '../../data/personal/personal_models.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../data/shuttles/shuttle_departures.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/live_campus_page.dart';
import '../campus/places_page.dart';
import '../personal/personal_look.dart';
import '../personal/personal_sheets.dart';
import '../personal/personal_words.dart';
import '../shuttles/next_jammie.dart';
import '../shuttles/shuttles_page.dart';
import '../student/student_login_page.dart';
import '../student/student_service_page.dart';
import '../practical/practical_topics.dart';
import 'campus_destinations.dart';
import 'campus_search.dart';

const _recentKey = 'recentSearches';

/// Everything with a name, one field away: places, courses, what the student
/// added, Jammie routes and services.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.store, required this.briefing});

  final CampusStore store;
  final CampusBriefing briefing;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final controller = TextEditingController();
  final focus = FocusNode();
  final expanded = <String>{};
  Timer? timer;
  String query = '';

  late final buildings = store.live.feed(buildingDirectory);

  CampusStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    buildings.open();
    // Once the page has risen, so the keyboard does not fight the transition.
    timer = Timer(const Duration(milliseconds: 320), () {
      if (mounted) focus.requestFocus();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  void type(String value) => setState(() {
    query = value.trim();
    expanded.clear();
  });

  void fill(String value) {
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    type(value);
  }

  List<String> get recent =>
      store.preferences.getStringList(_recentKey) ?? const [];

  void remember() {
    if (query.length < 2) return;
    store.preferences.setStringList(
      _recentKey,
      [
        query,
        ...recent.where((r) => r.toLowerCase() != query.toLowerCase()),
      ].take(5).toList(),
    );
  }

  Future<void> forget() async {
    await store.preferences.remove(_recentKey);
    if (mounted) setState(() {});
  }

  /// Leaves the keyboard behind, so coming back shows the results.
  void open(FutureOr<void> Function() action) {
    remember();
    focus.unfocus();
    action();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: ridgeGutters(context)
                .copyWith(top: RidgeSpace.s, bottom: RidgeSpace.s),
            child: Row(
              children: [
                Expanded(
                  child: RidgeSearchField(
                    hint: 'Search campus',
                    controller: controller,
                    focusNode: focus,
                    onChanged: type,
                    onSubmitted: (_) => remember(),
                  ),
                ),
                const SizedBox(width: RidgeSpace.l),
                RidgeButton(
                  label: 'Cancel',
                  variant: RidgeButtonStyle.quiet,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                store,
                store.content,
                store.personal,
                store.studentPortal,
                widget.briefing,
              ]),
              builder: (context, _) {
                final groups = query.isEmpty ? null : _results(context);
                final (state, body) = switch (groups) {
                  null => ('start', _start(context)),
                  [] => ('none', _nothing(context)),
                  _ => ('results', _found(context, groups)),
                };
                return AnimatedSwitcher(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : RidgeMotion.quick,
                  switchInCurve: RidgeMotion.curve,
                  child: KeyedSubtree(key: ValueKey(state), child: body),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _list(List<Widget> children, {bool cascade = false}) =>
      ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: ridgeGutters(context).copyWith(
          top: RidgeSpace.xs,
          bottom: RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: children.length,
        itemBuilder: (context, index) => cascade
            ? RidgeEntrance(order: index, child: children[index])
            : children[index],
      );

  // Before typing

  Widget _start(BuildContext context) {
    final recent = this.recent;
    return _list(cascade: true, [
      if (recent.isNotEmpty) ...[
        RidgeSection('Recent', first: true, action: 'Clear', onAction: forget),
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.s),
          child: Wrap(
            spacing: RidgeSpace.s,
            runSpacing: RidgeSpace.s,
            children: [
              for (final search in recent)
                RidgeChip(
                  search,
                  selected: false,
                  onSelected: () => fill(search),
                ),
            ],
          ),
        ),
      ],
      RidgeSection('Go to', first: recent.isEmpty),
      _Rows(_likely(context)),
    ]);
  }

  /// What a student most often opens search for at this moment.
  List<Widget> _likely(BuildContext context) {
    final c = context.rc;
    final now = ClockScope.now(context);
    final signedIn = store.studentPortal.authenticated;
    final next = _nextClass(now);
    final bus = nextJammieFor(store, now);
    final destinations = {
      for (final destination in campusDestinations(store, now: now))
        destination.title: destination,
    };
    return [
      if (next != null)
        SearchRow(
          title: next.location,
          detail: '${next.title} at ${hhmm(next.start!)}',
          leading: RidgeGlyph(
            PhosphorIconsDuotone.mapPin,
            color: c.course(next.courseCode),
          ),
          onTap: () => fill(next.location),
        ),
      if (destinations['Jammie'] case final jammie?)
        SearchRow(
          title: 'Jammie times',
          detail: bus == null || !bus.today
              ? 'Find your next bus'
              : '${bus.trip.time} from ${bus.stop}',
          leading: RidgeGlyph(jammie.icon, color: jammie.tone(c)),
          onTap: () => open(() => jammie.open(context)),
        ),
      for (final title in [
        if (signedIn) ...['Mail', 'Course results'],
        'Exams',
        if (!signedIn) 'Libraries',
        'Campus Protection',
      ])
        if (destinations[title] case final destination?)
          SearchRow(
            title: destination.title,
            leading: RidgeGlyph(destination.icon, color: destination.tone(c)),
            onTap: () => open(() => destination.open(context)),
          ),
    ];
  }

  /// The next class with a venue, today or tomorrow.
  StudentEvent? _nextClass(DateTime now) {
    final soon = widget.briefing.events.where((event) {
      final start = event.start;
      if (start == null || event.location.isEmpty) return false;
      final wait = uctTime(start).difference(now);
      return !wait.isNegative && wait < const Duration(hours: 18);
    }).toList()..sort((a, b) => a.start!.compareTo(b.start!));
    return soon.firstOrNull;
  }

  // While typing

  /// Groups with an answer, the best answer's group first.
  List<_Group> _results(BuildContext context) {
    final now = ClockScope.now(context);
    final groups = [
      _Group('Places', [
        for (final (rank, place) in searchPlaces(store, query))
          (rank, _placeRow(context, place)),
      ]),
      _Group('Courses', [
        for (final (rank, course) in searchCourses(
          widget.briefing.events,
          query,
          now,
        ))
          (rank, _courseRow(context, course, now)),
      ]),
      _Group('Your calendar and tasks', [
        for (final (rank, hit) in searchOwn(store.personal, query, now))
          (rank, _ownRow(context, hit, now)),
      ]),
      _Group('Jammie routes', [
        for (final (rank, route) in searchRoutes(store.routes, query))
          (rank, _routeRow(context, route)),
      ]),
      _Group('Services', [
        for (final (rank, destination) in searchDestinations(
          store,
          query,
          now: now,
        ))
          (rank, _destinationRow(context, destination)),
      ]),
      _Group('How do I', [
        for (final (rank, topic) in searchGuides(query))
          (
            rank,
            SearchRow(
              title: topic.title,
              query: query,
              leading: RidgeGlyph(
                topic.icon,
                color: context.rc.paint(topic.hue).tone,
              ),
              onTap: () =>
                  open(() => openPracticalGuide(context, store, topic.id)),
            ),
          ),
      ]),
    ]..removeWhere((group) => group.rows.isEmpty);
    final indexed = groups.indexed.toList()
      ..sort((a, b) {
        final rank = a.$2.best.compareTo(b.$2.best);
        return rank != 0 ? rank : a.$1.compareTo(b.$1);
      });
    return [for (final (_, group) in indexed) group];
  }

  Widget _placeRow(BuildContext context, PlaceHit place) => SearchRow(
    title: place.name,
    detail: place.campus,
    query: query,
    leading: RidgeGlyph(PhosphorIconsDuotone.mapPin, color: context.rc.kelp),
    onTap: () => open(
      () => switch (place) {
        MappedPlace(:final position) => ridgePush(
          context,
          LiveCampusPage(store: store, initialPosition: position.id),
        ),
        ListedBuilding(:final building) => showBuilding(
          context,
          store,
          building,
        ),
      },
    ),
  );

  Widget _courseRow(BuildContext context, CourseHit course, DateTime now) {
    final named =
        course.title.isNotEmpty && !course.title.contains(course.code);
    final next = course.next;
    return SearchRow(
      title: named ? '${course.code} ${course.title}' : course.code,
      detail: next == null
          ? 'No more classes on your timetable'
          : [
              'Next ${campusDayName(uctTime(next.start!), now)} at ${hhmm(next.start!)}',
              if (next.location.isNotEmpty) next.location,
            ].join(' · '),
      query: query,
      leading: RidgeGlyph(
        PhosphorIconsDuotone.graduationCap,
        color: context.rc.course(course.code),
      ),
      onTap: () => open(
        () => ridgePush(
          context,
          StudentServicePage(
            portal: store.studentPortal,
            area: StudentArea.timetable,
            classes: store.classes,
          ),
        ),
      ),
    );
  }

  Widget _ownRow(BuildContext context, OwnHit hit, DateTime now) => SearchRow(
    title: hit.title,
    detail: switch (hit) {
      OwnEntry(:final occurrence, :final past) => [
        past
            ? 'Was on ${dayWords(occurrence.day, now)}'
            : '${occurrence.repeats ? 'Next ' : ''}'
                  '${campusDayName(occurrence.day, now)}'
                  '${occurrence.allDay ? '' : ' at ${hhmm(occurrence.start)}'}',
        if (occurrence.courseCode.isNotEmpty) occurrence.courseCode,
        if (occurrence.place.isNotEmpty) occurrence.place,
      ].join(' · ').sentence,
      OwnTask(:final task) => [
        if (task.isDone)
          'Done'
        else if (task.dueDay == null)
          'No date'
        else
          '${task.isLate(campusInstant(now)) ? 'Overdue, was due' : 'Due'} ${dueWords(task, now).inSentence}',
        if (task.courseCode.isNotEmpty) task.courseCode,
      ].join(' · '),
    },
    query: query,
    leading: switch (hit) {
      OwnEntry(:final occurrence) => RidgeGlyph(
        personalIcon(occurrence.kind),
        color: personalPaint(context, occurrence).tone,
      ),
      OwnTask(:final task) => RidgeGlyph(
        task.isDone
            ? PhosphorIconsDuotone.checkCircle
            : PhosphorIconsDuotone.circle,
        color: task.courseCode.isEmpty
            ? context.rc.atlantic
            : context.rc.course(task.courseCode),
      ),
    },
    onTap: () => open(() => openPersonalItem(context, store, hit.id)),
  );

  Widget _routeRow(BuildContext context, RouteHit hit) => SearchRow(
    title: hit.route.name,
    detail: hit.stop != null
        ? 'Stops at ${hit.stop}'
        : hit.route.stops.split(' · ').map(shuttleStopName).join(', '),
    query: query,
    leading: SizedBox.square(
      dimension: 38,
      child: FittedBox(child: ShuttleRouteBadge(hit.route.number)),
    ),
    onTap: () => open(() => openRoute(context, hit.route, store)),
  );

  Widget _destinationRow(BuildContext context, CampusDestination destination) =>
      SearchRow(
        title: destination.title,
        detail: destination.detail,
        query: query,
        leading: RidgeGlyph(
          destination.icon,
          color: destination.tone(context.rc),
        ),
        external: destination.external,
        onTap: () => open(() => destination.open(context)),
      );

  Widget _found(BuildContext context, List<_Group> groups) => _list([
    for (final (index, group) in groups.indexed) ...[
      RidgeSection(group.title, first: index == 0),
      _Rows([
        for (final (_, row) in group.rows.take(
          expanded.contains(group.title) ? 40 : _Group.preview,
        ))
          row,
        if (group.rows.length > _Group.preview &&
            !expanded.contains(group.title))
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: RidgeSpace.xs),
              child: RidgeButton(
                label: 'Show ${group.rows.length - _Group.preview} more',
                variant: RidgeButtonStyle.quiet,
                onPressed: () => setState(() => expanded.add(group.title)),
              ),
            ),
          ),
      ]),
    ],
    const SizedBox(height: RidgeSpace.xl),
    _Rows([_websiteRow(context)]),
  ]);

  Widget _websiteRow(BuildContext context) => SearchRow(
    title: 'Search uct.ac.za for “$query”',
    leading: RidgeGlyph(PhosphorIconsDuotone.globe, color: context.rc.ink2),
    onTap: _searchWebsite,
  );

  void _searchWebsite() => open(
    () => openLink(
      context,
      Uri.https('www.uct.ac.za', '/search', {
        'search_api_fulltext': query,
      }).toString(),
    ),
  );

  // Nothing found

  Widget _nothing(BuildContext context) {
    final portal = store.studentPortal;
    // A course code only means something once there is a timetable.
    final course =
        portal.session != StudentSession.active &&
        RegExp(r'^[a-z]{3}\s?\d', caseSensitive: false).hasMatch(query);
    return _list([
      if (course)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.xl),
          child: switch (portal.session) {
            StudentSession.unconfirmed when portal.offline => RidgeOfflineNote(
              waiting: 'Your courses',
              onRetry: portal.restore,
            ),
            StudentSession.unconfirmed => const RidgeEmpty(
              title: 'Nothing yet',
              message: 'Your courses are still loading.',
            ),
            final session => RidgeSignIn.section(
              title: 'Looking for a course?',
              ended: session == StudentSession.ended,
              message:
                  'Sign in to find ${query.toUpperCase()} on your timetable.',
              onSignIn: () =>
                  open(() => StudentLoginPage.open(context, portal)),
            ),
          },
        )
      else
        // A list that is not here cannot say that something does not exist.
        switch (buildings.value) {
          LiveWaiting() when store.buildings.isEmpty => const RidgeEmpty(
            title: 'Nothing yet',
            message: 'UCT’s buildings are still loading.',
          ),
          LiveMissing(:final problem) when store.buildings.isEmpty =>
            RidgeTrouble(
              problem.trouble,
              what: 'UCT’s buildings',
              onRetry: buildings.refresh,
            ),
          // UCT's own map and stops are only for an account.
          _ when store.content.positions.isEmpty =>
            store.content.needsAccount
                ? RidgeEmpty(
                    title: 'No building by that name',
                    message: 'Sign in to search places and Jammie stops too.',
                    action: RidgeButton(
                      label: RidgeAccount.uct.action,
                      onPressed: () =>
                          open(() => StudentLoginPage.open(context, portal)),
                    ),
                  )
                : RidgeTrouble(
                    Trouble.noAnswer,
                    what: 'UCT’s places and stops',
                    onRetry: () => store.content.refresh(force: true),
                  ),
          _ => const RidgeEmpty(
            title: 'No match on campus',
            message: 'Try part of a name, a course code or a Jammie stop.',
          ),
        },
      _Rows([_websiteRow(context)]),
    ]);
  }
}

/// "today", "tomorrow", "Friday" or "2 November". Both are SAST wall-clock
/// values.
String campusDayName(DateTime day, DateTime now) {
  final days = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    > 1 && < 7 => campusDays[day.weekday - 1],
    _ => '${day.day} ${campusMonths[day.month - 1]}',
  };
}

extension on String {
  /// With a capital, to open a line.
  String get sentence =>
      isEmpty ? this : '${this[0].toUpperCase()}${substring(1)}';

  /// "Today, 14:00" after other words. The names of days keep their capital.
  String get inSentence => startsWith(RegExp('Today|Tomorrow|Yesterday'))
      ? '${this[0].toLowerCase()}${substring(1)}'
      : this;
}

class _Group {
  const _Group(this.title, this.rows);

  /// Shown before "Show more". Keeps every group above the keyboard.
  static const preview = 4;

  final String title;
  final List<(int, Widget)> rows;

  int get best => rows.first.$1;
}

/// Results on one surface. They change with every letter, so unlike in a
/// [RidgeGroup] nothing moves when they do.
class _Rows extends StatelessWidget {
  const _Rows(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Divider(indent: 68, color: context.rc.line.withValues(alpha: .7)),
          row,
        ],
      ],
    ),
  );
}

/// One result, with the part that matched in the link colour.
class SearchRow extends StatelessWidget {
  const SearchRow({
    super.key,
    required this.title,
    required this.leading,
    required this.onTap,
    this.detail,
    this.query = '',
    this.external = false,
  });

  final String title;
  final String? detail;
  final String query;
  final Widget leading;
  final bool external;
  final VoidCallback onTap;

  TextSpan _marked(BuildContext context, String text, TextStyle style) {
    final mark = TextStyle(color: context.rc.link);
    final spans = <TextSpan>[];
    var at = 0;
    for (final match in searchMatches(query, text)) {
      spans
        ..add(TextSpan(text: text.substring(at, match.start)))
        ..add(
          TextSpan(text: text.substring(match.start, match.end), style: mark),
        );
      at = match.end;
    }
    return TextSpan(
      style: style,
      children: [
        ...spans,
        TextSpan(text: text.substring(at)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => RidgePress(
    depth: .985,
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.l),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    _marked(context, title, context.type.lead),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (detail case final detail?)
                    Text.rich(
                      _marked(context, detail, context.type.meta),
                      maxLines: MediaQuery.textScalerOf(context).scale(16) > 21
                          ? 3
                          : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ),
          if (external) ...[
            const SizedBox(width: RidgeSpace.s),
            Icon(
              PhosphorIconsRegular.arrowUpRight,
              size: 16,
              color: context.rc.ink3,
            ),
          ],
        ],
      ),
    ),
  );
}
