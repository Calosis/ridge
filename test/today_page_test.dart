import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, SemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/campus/uct_content_models.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live_storage.dart';
import 'package:ridge/data/live/live_data.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/study/focus_session.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/campus_info/academic_dates_page.dart';
import 'package:ridge/features/notices/notices_bell.dart';
import 'package:ridge/features/notices/notices_feed.dart';
import 'package:ridge/features/notices/ridge_notice.dart';
import 'package:ridge/features/shuttles/jammie_notes.dart' show jammieAdvice;
import 'package:ridge/features/today/today_day.dart';
import 'package:ridge/features/today/today_due.dart';
import 'package:ridge/features/today/today_header.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/features/today/today_way.dart';
import 'package:ridge/features/today/pins/today_pins.dart';
import 'package:ridge/features/today/tiles/tile_dates.dart';
import 'package:ridge/features/today/tiles/tile_frame.dart';
import 'package:ridge/features/today/tiles/tile_hours.dart';
import 'package:ridge/features/today/tiles/tile_jammie.dart';
import 'package:ridge/features/today/today_arrangement.dart';
import 'package:ridge/features/today/today_moment.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/ridge_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/campus_info_fixtures.dart';
import 'support/today_fixtures.dart';

class _Briefing extends CampusBriefing {
  _Briefing(super.portal);

  int refreshes = 0;
  DateTime? _savedAt;

  @override
  DateTime? get savedAt => _savedAt;

  /// All of this week and the next, unless [known] is false. With [savedAt]
  /// they are the ones from the phone.
  void show({
    List<StudentEvent> events = const [],
    String? error,
    bool? known,
    DateTime? savedAt,
    DateTime? until,
    Object? trouble,
    bool partial = false,
  }) {
    known ??= error == null;
    this
      ..events = events
      ..eventsAt = known ? savedAt ?? DateTime.utc(2026, 10, 20, 8) : null
      ..eventsUntil = known ? until ?? DateTime.utc(2026, 11, 1, 22) : null
      ..error = error
      ..trouble = trouble
      ..eventsPartial = partial
      ..updatedAt = savedAt == null ? DateTime.now() : null;
    _savedAt = savedAt;
    notifyListeners();
  }

  @override
  Future<void> refresh() async => refreshes++;
}

class _Notices extends NoticesFeed {
  _Notices({required super.portal, required super.preferences});

  List<RidgeNotice>? _shown;

  void show(List<RidgeNotice> notices) {
    _shown = notices;
    notifyListeners();
  }

  @override
  List<RidgeNotice> get all => _shown ?? super.all;

  @override
  NoticesSummary get summary => switch (_shown) {
    final shown? => NoticesSummary.of(shown),
    null => super.summary,
  };
}

StudentEvent _class(String from, String to, String title) =>
    StudentEvent.fromJson({
      'desc1': title,
      'start': '2026-10-20T$from:00+02:00',
      'end': '2026-10-20T$to:00+02:00',
      'locationDescription': 'Beattie 114',
    }, calendar: 'Class timetable');

void main() {
  late CampusStore store;
  late _Briefing briefing;
  late CampusWeatherController weather;
  late CampusClock clock;
  late _Notices notices;
  final opened = <String>[];

  /// How often UCT was asked about the session.
  var asked = 0;

  Future<void> open(
    WidgetTester tester, {
    bool still = false,
    bool signedIn = true,
    bool restoring = false,
    double height = 1600,
    Size? size,
    double scale = 1,
    String? name,
    bool account = false,
    bool front = true,
    String cookie = 'session=test',
    LiveData? live,
    DateTime? now,
  }) async {
    tester.view.physicalSize = size ?? Size(400, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
    FlutterSecureStorage.setMockInitialValues({
      if (account)
        'uct.account.v1': jsonEncode({'id': '1234567', 'first': 'Nompumelelo'}),
    });
    final preferences = await SharedPreferences.getInstance();
    final portal =
        StudentPortal(
            client: MockClient((request) async {
              if (request.url.path == '/campusm/sso/state') asked++;
              return http.Response('', 503);
            }),
            cookieReader: () async => account ? cookie : '',
          )
          ..authenticated = signedIn
          ..displayName = name;
    notices = _Notices(portal: portal, preferences: preferences);
    store = CampusStore(
      preferences,
      client: MockClient((_) async => http.Response('', 503)),
      portal: portal,
      notices: notices,
      live:
          live ??
          LiveData(
            client: MockClient((_) async => http.Response('', 503)),
            storage: LiveStorage.memory(),
          ),
    );
    // A phone without a sign-in at the exam site. Nobody would answer otherwise,
    // and the reading waits for its whole time.
    final messenger = tester.binding.defaultBinaryMessenger;
    const session = MethodChannel('ridge/session');
    messenger.setMockMethodCallHandler(
      session,
      (call) async => call.method == 'examCookies' ? '' : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(session, null));
    briefing = _Briefing(store.studentPortal);
    weather = CampusWeatherController(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'current': {
              'temperature_2m': 19.4,
              'weather_code': 2,
              'time': '2026-10-20T10:00',
            },
          }),
          200,
        ),
      ),
    );
    clock = CampusClock()..value = now ?? DateTime.utc(2026, 10, 20, 10, 18);
    final scroll = ScrollController();
    // This page's own, also when a test opens another one.
    final owned = [clock, weather, briefing, scroll, store];
    addTearDown(() {
      CourseworkFeed.instance.clear();
      CourseNames.instance.clear();
      for (final notifier in owned) {
        notifier.dispose();
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: still,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: ClockScope(
          clock: clock,
          child: Scaffold(
            body: TickerMode(
              enabled: front,
              child: TodayPage(
                store: store,
                briefing: briefing,
                weather: weather,
                restoring: restoring,
                scrollController: scroll,
                onNavigate: (_) {},
                onProfile: () {},
                onSafety: () {},
                onSignIn: () {},
                onShuttle: () {},
                onEvent: (event) => opened.add(event.title),
              ),
            ),
          ),
        ),
      ),
    );
    if (account) unawaited(portal.recall());
    // The placeholder keeps breathing until the session is known.
    if (restoring || account) {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    } else {
      await tester.pumpAndSettle();
    }
  }

  testWidgets('Without motion, the day and the weather arrive in one step', (
    tester,
  ) async {
    await open(tester, still: true);
    briefing.show();
    await tester.pump();
    expect(find.text('No classes today.'), findsOneWidget);
    briefing.show(
      events: [
        _class('11:00', '11:45', 'CSC2002S/LEC'),
        _class('14:00', '16:00', 'INF2011S/WKS'),
      ],
    );
    await tester.runAsync(weather.refresh);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('19°C'), findsOneWidget);
    expect(find.text('CSC2002S'), findsOneWidget);
    expect(find.text('2 hr 15 min free'), findsOneWidget);
    expect(find.text('Done at 16:00'), findsOneWidget);
  });

  testWidgets('A timetable that did not load is not a free day', (
    tester,
  ) async {
    await open(tester);
    briefing.show(error: Trouble.noAnswer.words(), trouble: Trouble.noAnswer);
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load your classes'), findsOneWidget);
    expect(find.text(Trouble.noAnswer.words()), findsOneWidget);
    expect(find.text('No classes today.'), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(briefing.refreshes, 1);
  });

  testWidgets('Notices that failed leave the day alone and claim nothing', (
    tester,
  ) async {
    await open(tester);
    // The timetable did come.
    briefing.show();
    await store.notices.refresh();
    await tester.pumpAndSettle();
    expect(find.text('No classes today.'), findsOneWidget);
    expect(find.textContaining('didn’t load'), findsNothing);
    expect(find.textContaining('Nothing new'), findsNothing);
    expect(find.text('Notices'), findsNothing);
  });

  testWidgets('Pulled down in vain, a page with classes answers once', (
    tester,
  ) async {
    await open(tester);
    briefing.show(
      events: [_class('11:00', '11:45', 'CSC2002S/LEC')],
      trouble: Trouble.noAnswer,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Not updated'), findsNothing);
    await tester.fling(find.text('CSC2002S'), const Offset(0, 500), 1500);
    await tester.pumpAndSettle();
    expect(briefing.refreshes, 1);
    expect(
      find.text('Not updated. UCT isn’t answering right now.'),
      findsOneWidget,
    );
    expect(find.text('CSC2002S'), findsOneWidget);
  });

  testWidgets('A vacation day says how long it lasts and what is on', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final now = DateTime.utc(2026, 12, 22, 14, 5);
    final live = todayLive(now);
    await tester.runAsync(() async {
      await readCampusInfo(live, libraryEvents: false);
      for (final event in live.events.value.valueOrNull!.events) {
        await live.feed(eventSource(event)).open();
      }
    });
    await open(tester, live: live, now: now);
    briefing.show(until: DateTime.utc(2027, 1, 3, 22));
    await tester.pumpAndSettle();
    Finder on(Type tile, String text) =>
        find.descendant(of: find.byType(tile), matching: find.text(text));
    for (final (tile, text) in [
      (TodayWay, '48'),
      (TodayWay, 'days until lectures start'),
      (TodayWay, 'Monday 8 February'),
      (ComingTile, 'Christmas Day'),
      (ComingTile, 'Friday, in 3 days'),
      (ComingTile, 'Public holidays, Friday to Saturday'),
      (ComingTile, 'Summer school open evening'),
      // A monthly talk is its next time, not eleven months long.
      (ComingTile, 'Ethics at lunchtime'),
      (ComingTile, 'Seminar Room 1, Invented Institute'),
      (ComingTile, '18:00 · Kramer Building, Middle Campus'),
      (OpenNowTile, 'Libraries'),
      (OpenNowTile, 'Main Library'),
      (OpenNowTile, 'Open until 17:00'),
    ]) {
      expect(on(tile, text), findsOneWidget, reason: text);
    }
    // The bus and the gym have said nothing about these days.
    expect(find.byType(JammieTile), findsNothing);
    expect(find.textContaining('Gym', findRichText: true), findsNothing);

    final add = find.text('Add an event or task');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Add your own'), findsOneWidget);
    await tester.tapAt(const Offset(200, 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('48'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('48'));
    await tester.pumpAndSettle();
    expect(find.byType(AcademicDatesPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('Without UCT’s calendars a free day is still whole', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    briefing.show();
    await tester.pumpAndSettle();
    expect(find.byType(TodayWay), findsOneWidget);
    expect(find.text('No classes today.'), findsOneWidget);
    expect(
      find.text('Nothing on your timetable this week or next.'),
      findsOneWidget,
    );
    expect(find.textContaining('days'), findsNothing);
    final add = find.text('Add an event or task');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Add your own'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('A free day shows the next class with its day', (tester) async {
    await open(tester);
    StudentEvent on(String day) => StudentEvent.fromJson({
      'desc1': 'CSC2002S/LEC',
      'start': '${day}T09:00:00+02:00',
      'end': '${day}T09:45:00+02:00',
      'locationDescription': 'Beattie 114',
    }, calendar: 'Class timetable');
    for (final (day, words) in [
      ('2026-10-21', 'Tomorrow'),
      ('2026-10-23', 'Friday'),
      // Next week’s Tuesday is not to be taken for this one.
      ('2026-10-27', 'Tuesday 27 October'),
    ]) {
      briefing.show(events: [on(day)]);
      await tester.pumpAndSettle();
      expect(find.text('No classes today.'), findsOneWidget);
      expect(find.text('CSC2002S'), findsOneWidget);
      expect(find.textContaining(words), findsOneWidget, reason: day);
      expect(find.byType(TodayWay), findsNothing);
    }
  });

  RidgeNotice notice(
    String title, {
    NoticeKind kind = NoticeKind.official,
    int day = 20,
    bool unread = true,
  }) => RidgeNotice(
    key: title,
    kind: kind,
    from: 'UCT',
    title: title,
    date: DateTime.utc(2026, 10, day, 6),
    unread: unread,
    item: title,
  );

  testWidgets('A new notice gets one line above the day, and leaves again', (
    tester,
  ) async {
    await open(tester);
    briefing.show();
    notices.show([notice('Water interruption')]);
    await tester.pumpAndSettle();
    final line = find.textContaining(
      'New  Water interruption',
      findRichText: true,
    );
    expect(line, findsOneWidget);
    expect(
      tester.getTopLeft(line).dy,
      lessThan(tester.getTopLeft(find.text('No classes today.')).dy),
    );

    // One notice is not said twice on a page.
    expect(find.text('Notices'), findsNothing);
    notices.show([notice('Water interruption'), notice('Library hours')]);
    await tester.pumpAndSettle();
    expect(line, findsOneWidget);
    expect(find.text('Notices'), findsOneWidget);

    // Read, or simply no longer new. The bell and the card still have it.
    notices.show([notice('Water interruption', day: 17)]);
    await tester.pumpAndSettle();
    expect(line, findsNothing);
    expect(find.text('Water interruption'), findsOneWidget);

    // Nor does one of the week before last still belong on Today.
    notices.show([notice('Water interruption', day: 5)]);
    await tester.pumpAndSettle();
    expect(find.text('Notices'), findsNothing);
    expect(find.text('Water interruption'), findsNothing);
    notices.show([notice('Water interruption', unread: false)]);
    await tester.pumpAndSettle();
    expect(line, findsNothing);
  });

  testWidgets('Work past its deadline is said once, above the day', (
    tester,
  ) async {
    await open(tester);
    notices.show([
      notice('Essay 2', kind: NoticeKind.overdue, day: 16),
      notice('Library hours'),
    ]);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Overdue  Essay 2', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('Essay 2', findRichText: true), findsOneWidget);
  });

  testWidgets('The landscape knows where the words and buttons are', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final name in ['Test', 'Nompumelelo-Christiaan', null]) {
      for (final (size, scale) in [
        (const Size(320, 640), 1.0),
        (const Size(320, 640), 2.0),
        (const Size(412, 915), 1.0),
        (const Size(412, 380), 1.0),
        (const Size(915, 412), 1.0),
        (const Size(915, 412), 2.0),
        (const Size(820, 1180), 1.0),
      ]) {
        await open(tester, size: size, scale: scale, name: name);
        await tester.runAsync(weather.refresh);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final landscape = tester.widget<CampusLandscape>(
          find.byType(CampusLandscape),
        );
        bool clear(Rect box) => landscape.words.any((word) {
          final near = word.inflate(1.5);
          return near.contains(box.topLeft) && near.contains(box.bottomRight);
        });
        for (final (what, finder) in [
          (
            'greeting',
            find.textContaining(RegExp(r'^Good .*\.$', dotAll: true)),
          ),
          ('date', find.textContaining(RegExp('^Tue.* 20 Oct'))),
          ('temperature', find.text('19°C')),
          ('bell', find.bySemanticsLabel(RegExp('^Notices'))),
          ('safety', find.bySemanticsLabel('Campus Protection')),
          ('you', find.bySemanticsLabel('You')),
        ]) {
          expect(
            clear(tester.getRect(finder.first)),
            isTrue,
            reason:
                '$what at ${tester.getRect(finder.first)} for $name on $size '
                'at $scale, known: ${landscape.words}',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
    semantics.dispose();
  });

  testWidgets('The bell keeps its place while the page scrolls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, height: 700);
    briefing.show(
      events: [
        for (var hour = 11; hour < 18; hour++)
          _class('$hour:00', '$hour:45', 'CSC2002S/LEC'),
      ],
    );
    notices.show([notice('Water interruption'), notice('Library hours')]);
    await tester.pumpAndSettle();
    final bell = find.bySemanticsLabel('Notices, 2 new');
    final place = tester.getCenter(bell);
    expect(place.dy, lessThan(60));
    // The greeting came in once, and the number landed once.
    final header = find.byType(TodayHeader);
    List<State> parts() => [
      tester.state(
        find.descendant(of: header, matching: find.byType(RidgeEntrance)).first,
      ),
      tester.state(
        find.descendant(
          of: find.byType(NoticesBell),
          matching: find.byType(TweenAnimationBuilder<double>),
        ),
      ),
    ];
    final before = parts();
    for (final way in const [Offset(0, -500), Offset(0, 900)]) {
      await tester.drag(find.byType(CustomScrollView), way);
      await tester.pumpAndSettle();
      expect(tester.getCenter(bell), place);
      expect(parts(), before);
    }
    semantics.dispose();
  });

  testWidgets('The class card moves on when a class ends', (tester) async {
    await open(tester);
    briefing.show(
      events: [
        _class('10:00', '10:45', 'CSC2002S/LEC'),
        _class('11:00', '11:45', 'MAM2000W/LEC'),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Now · 27 min left'), findsOneWidget);

    clock.value = DateTime.utc(2026, 10, 20, 10, 45);
    await tester.pumpAndSettle();
    expect(find.text('CSC2002S'), findsNothing);
    expect(find.text('In 15 min'), findsOneWidget);
    // The last one has no list of others under it.
    expect(find.text('Later today'), findsNothing);

    clock.value = DateTime.utc(2026, 10, 20, 11, 45);
    await tester.pumpAndSettle();
    expect(find.text('That’s it for today.'), findsOneWidget);
  });

  testWidgets('A class on the card or in the line opens that class', (
    tester,
  ) async {
    await open(tester);
    opened.clear();
    briefing.show(
      events: [
        _class('10:00', '10:45', 'CSC2002S/LEC'),
        _class('11:00', '11:45', 'MAM2000W/LEC'),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSC2002S'));
    await tester.tap(find.text('MAM2000W'));
    await tester.pumpAndSettle();
    expect(opened, ['CSC2002S/LEC', 'MAM2000W/LEC']);
  });

  testWidgets('A venue of the student’s own stands wherever UCT gave none', (
    tester,
  ) async {
    StudentEvent lecture(String from, String to, String title) =>
        StudentEvent.fromJson({
          'desc1': title,
          'start': '2026-10-20T$from:00+02:00',
          'end': '2026-10-20T$to:00+02:00',
        }, calendar: 'Class timetable');
    final events = [
      lecture('10:00', '10:45', 'CSC2002S/LEC'),
      lecture('11:00', '11:45', 'MAM2000W/LEC'),
    ];
    await open(tester);
    briefing.show(events: events);
    await tester.pumpAndSettle();
    final unknown = find.textContaining('No venue listed');
    expect(unknown, findsNWidgets(2), reason: 'on the card and in the line');

    briefing.show(
      events: [
        for (final (i, event) in events.indexed)
          StudentEvent.placed(event, ownVenue: 'Snape ${i + 1}A'),
      ],
    );
    await tester.pumpAndSettle();
    expect(unknown, findsNothing);
    expect(find.textContaining('Snape 1A'), findsOneWidget);
    expect(find.textContaining('Snape 2A'), findsOneWidget);
  });

  testWidgets('A page that nobody sees asks for nothing', (tester) async {
    final asked = <String>[];
    LiveData counting() => LiveData(
      client: MockClient((request) async {
        asked.add(request.url.host);
        return http.Response('', 503);
      }),
      storage: LiveStorage.memory(),
    );
    await open(tester, front: false, live: counting());
    await tester.pump(const Duration(seconds: 5));
    expect(asked, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await open(tester, live: counting());
    await tester.pump(const Duration(seconds: 5));
    expect(asked, isNotEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  group('Edit Home', () {
    final now = DateTime.utc(2026, 12, 22, 14, 5);

    Future<void> arrange(
      WidgetTester tester, {
      Size? size,
      double scale = 1,
    }) async {
      final live = todayLive(now);
      await tester.runAsync(() => readCampusInfo(live, libraryEvents: false));
      await open(tester, live: live, now: now, size: size, scale: scale);
      briefing.show(until: DateTime.utc(2027, 1, 3, 22));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit Home'));
      await tester.pumpAndSettle();
      expect(find.text('What’s on Home'), findsOneWidget);
    }

    List<TodayTile> saved() =>
        TodayArrangement(store.preferences).all(TodayTile.values);

    testWidgets('a tile switched off leaves the page, and comes back', (
      tester,
    ) async {
      await arrange(tester);
      expect(find.byType(OpenNowTile), findsOneWidget);
      await tester.tap(find.text(TodayTile.libraries.name));
      await tester.pumpAndSettle();
      expect(find.byType(OpenNowTile), findsNothing);
      expect(
        TodayArrangement(store.preferences).shows(TodayTile.libraries),
        isFalse,
        reason: 'kept on the phone',
      );

      await tester.tap(find.text('Reset the order'));
      await tester.pumpAndSettle();
      expect(find.byType(OpenNowTile), findsOneWidget);
      expect(find.text('Reset the order'), findsNothing);
    });

    testWidgets('a tile can be dragged, or moved by a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await arrange(tester);
      Finder name(TodayTile tile) => find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.text(tile.name),
      );
      double top(TodayTile tile) => tester.getTopLeft(name(tile)).dy;
      expect(top(TodayTile.dates), greaterThan(top(TodayTile.weather)));

      final from = Offset(
        tester.getTopLeft(find.byType(ReorderableListView)).dx + 30,
        tester.getCenter(name(TodayTile.dates)).dy,
      );
      final finger = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 200));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(
          Offset(0, (top(TodayTile.weather) - from.dy) / 10 - 3),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(top(TodayTile.dates), lessThan(top(TodayTile.weather)));
      var order = saved();
      expect(
        order.indexOf(TodayTile.dates),
        lessThan(order.indexOf(TodayTile.weather)),
      );

      final before = order.indexOf(TodayTile.weather);
      // What is read out and what can be moved is the same node.
      tester.semantics.customAction(
        find.semantics.byPredicate((node) {
          final data = node.getSemanticsData();
          return !node.isMergedIntoParent &&
              data.label.startsWith(TodayTile.weather.name) &&
              data.hasAction(SemanticsAction.customAction);
        }),
        const CustomSemanticsAction(label: 'Move up'),
      );
      await tester.pumpAndSettle();
      order = saved();
      expect(order.indexOf(TodayTile.weather), before - 1);
      semantics.dispose();
    });

    for (final width in [320.0, 360.0, 384.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('nothing in it is cut at $width, $scale', (tester) async {
          await arrange(tester, size: Size(width, 832), scale: scale);
          final sheet = find.byType(ReorderableListView);
          // However many there are, and whatever they are called.
          expect(
            find.descendant(
              of: sheet,
              matching: find.textContaining(RegExp(r'^\d+ pins?$')),
            ),
            findsOneWidget,
          );
          final texts = find.descendant(
            of: sheet,
            matching: find.byType(RichText),
          );
          for (final text in texts.evaluate()) {
            final words = text.renderObject! as RenderParagraph;
            expect(
              words.didExceedMaxLines,
              isFalse,
              reason: words.text.toPlainText(),
            );
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('it leads to the pins as well', (tester) async {
      await arrange(tester);
      await tester.tap(find.text('Your pins').last);
      await tester.pumpAndSettle();
      expect(find.text('Your pins'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('A running study timer is one tap away, and only then', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('Studying', findRichText: true), findsNothing);
    final now = DateTime.now().toUtc();
    unawaited(
      store.study.focus.start(
        FocusSession(
          course: 'CSC2002S',
          focus: const Duration(minutes: 25),
          startedAt: now.subtract(const Duration(minutes: 5, seconds: 30)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Studying  CSC2002S · 20 min left',
        findRichText: true,
      ),
      findsOneWidget,
    );
    store.study.focus.stop();
    await tester.pumpAndSettle();
    expect(find.textContaining('Studying', findRichText: true), findsNothing);
  });

  testWidgets('A free stretch offers to fill it, and a full line does not', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    briefing.show(
      events: [
        _class('11:00', '11:45', 'CSC2002S/LEC'),
        _class('12:00', '12:45', 'MAM2000W/LEC'),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('min free'), findsNothing);
    expect(find.text('Add an event or task'), findsOneWidget);

    briefing.show(
      events: [
        _class('11:00', '11:45', 'CSC2002S/LEC'),
        _class('14:00', '14:45', 'MAM2000W/LEC'),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel(
        '2 hr 15 min free. Add something between 11:45 and 14:00',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add your own'), findsOneWidget);
    expect(find.textContaining('11:45'), findsWidgets);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('Nobody is asked to sign in while a session is restored', (
    tester,
  ) async {
    await open(tester, signedIn: false, restoring: true);
    expect(find.text('Sign in with UCT'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('A Jammie timetable for other dates is not called missing', (
    tester,
  ) async {
    Future<void> jammie(DateTime now, String notice, {LiveData? live}) async {
      await open(tester, now: now, live: live);
      await store.preferences.setStringList('jammieStops', ['TUGWELL']);
      store.routes = [
        ShuttleRoute(
          id: '1',
          number: '1',
          name: 'Claremont',
          notice: notice,
          sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
          tabs: [
            Timetable(
              label: 'Mon - Fri',
              gid: '0',
              rows: [
                ['TUGWELL', 'UC SOUTH'],
                ['07:30', '07:45'],
              ],
            ),
          ],
          checkedAt: DateTime.utc(2026, 12, 20),
        ),
      ];
      store.notifyListeners();
      await tester.pumpAndSettle();
    }

    for (final (now, notice, title, detail) in [
      // The sheet is over, and UCT published the next one as a PDF.
      (
        DateTime.utc(2026, 12, 22, 14),
        '14 - 20 DECEMBER 2026',
        'No times now',
        'The timetable ended on 20 December',
      ),
      // Its last evening, a Sunday without buses.
      (
        DateTime.utc(2026, 12, 20, 19),
        '14 - 20 DECEMBER 2026',
        'No times now',
        'The timetable ends on 20 December',
      ),
      (
        DateTime.utc(2026, 12, 22, 14),
        '11 - 31 JANUARY 2027',
        'No times yet',
        'They start on 11 January',
      ),
    ]) {
      await jammie(now, notice);
      expect(find.byType(JammieTile), findsOneWidget, reason: '$now');
      expect(find.text(title), findsOneWidget, reason: '$now');
      expect(find.text(detail), findsOneWidget, reason: '$now');
      expect(
        find.textContaining('07:30', findRichText: true),
        findsNothing,
        reason: '$now',
      );
      await tester.pumpWidget(const SizedBox());
    }

    // Within its dates there is a bus, and nothing to explain.
    await jammie(DateTime.utc(2026, 12, 15, 6), '14 - 20 DECEMBER 2026');
    expect(find.textContaining('07:30', findRichText: true), findsOneWidget);
    expect(find.textContaining('No times'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    // An old sheet that names no dates may be about any week.
    await jammie(DateTime.utc(2026, 12, 22, 6), '');
    expect(find.textContaining('07:30', findRichText: true), findsNothing);
    expect(find.text('No times this week'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // UCT's page links to newer times, which the Jammie page lists.
    final now = DateTime.utc(2026, 12, 22, 14);
    final live = todayLive(now);
    await tester.runAsync(live.feed(jammieAdvice).open);
    await jammie(now, '14 - 20 DECEMBER 2026', live: live);
    expect(find.text('Holiday times'), findsOneWidget);
    expect(
      find.text('21 December to 10 January, in UCT’s PDFs'),
      findsOneWidget,
    );
    expect(find.textContaining('No times'), findsNothing);
  });

  testWidgets('Library hours lead on a day that is not like the others', (
    tester,
  ) async {
    // The fixture's last day of term, and an ordinary one a week before.
    for (final (day, line) in [(25, findsOneWidget), (18, findsNothing)]) {
      final now = DateTime.utc(2027, 3, day, 9);
      final live = campusInfoLive(
        now: () => now.subtract(const Duration(hours: 2)),
      );
      await tester.runAsync(live.libraryHours.open);
      await open(tester, live: live, now: now);
      expect(find.byType(OpenNowTile), findsOneWidget);
      expect(find.text('Libraries close at 12:30 today'), line);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('The student card is one of the pins, and nothing else', (
    tester,
  ) async {
    await open(tester, account: true, name: 'Nompumelelo Example');
    expect(
      find.descendant(
        of: find.byType(TodayPins),
        matching: find.text('Student card'),
      ),
      findsOneWidget,
    );
    expect(find.text('Student card'), findsOneWidget);
    // Students know what they are called.
    expect(find.text('Nompumelelo Example'), findsNothing);
    // The pins follow the day as one card follows another.
    expect(
      tester.getTopLeft(find.byType(TodayPins)).dy -
          tester.getBottomLeft(find.byType(TodayDay).first).dy,
      TileFrame.between,
    );
    // Nobody has opened the card, and it still knows whose it is. When somebody
    // else signs in, it forgets this student.
    expect(store.preferences.containsKey('studentCard.owner'), isTrue);
  });

  testWidgets('A visitor gets places, services and the days ahead', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 10, 20, 7, 10);
    final live = todayLive(now);
    await tester.runAsync(() => readCampusInfo(live, libraryEvents: false));
    await open(tester, signedIn: false, live: live, now: now);
    expect(find.text('Sign in with UCT'), findsOneWidget);
    for (final entry in ['Find a place', 'UCT services', 'Libraries', '13']) {
      expect(find.text(entry), findsOneWidget, reason: entry);
    }
    // Only students have these.
    for (final entry in ['Notices', 'Mail', 'Student card', 'Due soon']) {
      expect(find.text(entry), findsNothing, reason: entry);
    }
    // Nothing that could be read as somebody's name.
    expect(find.text('Good morning.'), findsOneWidget);
  });

  testWidgets('A visitor is only promised what UCT gives without an account', (
    tester,
  ) async {
    await open(tester, signedIn: false);
    expect(find.text('Buildings and offices'), findsOneWidget);
    // Nothing is known about any bus.
    expect(find.byType(JammieTile), findsNothing);

    // A copy from before is still on the phone.
    store.content.positions = {
      'p': CampusPosition.fromJson('p', {'desc': 'Beattie 114'}),
    };
    store.content.notifyListeners();
    store.routes = [
      ShuttleRoute(
        id: '1',
        number: '1',
        name: 'Claremont',
        notice: '',
        sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
        tabs: const [],
        checkedAt: DateTime.utc(2026, 10, 20),
      ),
    ];
    store.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Buildings, lecture venues and offices'), findsOneWidget);
    expect(find.text('Where do you get on?'), findsOneWidget);
  });

  testWidgets('A student without timetables yet has no stop to choose', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(JammieTile), findsNothing);
    expect(find.text('Where do you get on?'), findsNothing);
  });

  testWidgets('A visitor sees their own day above the sign-in', (tester) async {
    await open(tester, signedIn: false);
    await store.personal.saveEntry(
      PersonalEntry(
        id: 'e',
        title: 'Hockey practice',
        day: DateTime.utc(2026, 10, 20),
        from: 18 * 60,
        to: 19 * 60,
        kind: PersonalKind.sport,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sport · 1 hr · added by you'), findsOneWidget);
    expect(find.text('No classes today.'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Hockey practice')).dy,
      lessThan(tester.getTopLeft(find.text('Sign in with UCT')).dy),
    );
  });

  testWidgets('Without a connection a student is not asked to sign in', (
    tester,
  ) async {
    await open(tester, signedIn: false, account: true);
    expect(find.textContaining('Nompumelelo'), findsOneWidget);
    expect(find.byType(TodayDayLoading), findsOneWidget, reason: 'asking UCT');
    expect(find.text('Sign in with UCT'), findsNothing);
    expect(find.text('Couldn’t load your classes'), findsNothing);

    unawaited(store.studentPortal.restore());
    await tester.pumpAndSettle();
    expect(find.byType(TodayDayLoading), findsNothing);
    expect(find.text('Couldn’t load your classes'), findsOneWidget);
    expect(find.text('No classes today.'), findsNothing);
    expect(find.text('Sign in with UCT'), findsNothing);
    expect(find.text('Your UCT sign-in ended'), findsNothing);
  });

  testWidgets('Without a connection the saved classes stand, with their age', (
    tester,
  ) async {
    await open(tester, signedIn: false, account: true);
    briefing.show(
      events: [
        _class('11:00', '11:45', 'CSC2002S/LEC'),
        _class('14:00', '14:45', 'MAM2000W/LEC'),
      ],
      savedAt: DateTime.utc(2026, 10, 19, 15, 30),
    );
    await tester.pumpAndSettle();
    expect(find.text('CSC2002S'), findsOneWidget, reason: 'before any answer');
    expect(find.text('Updated yesterday'), findsNothing);

    unawaited(store.studentPortal.restore());
    await tester.pumpAndSettle();
    expect(find.text('CSC2002S'), findsOneWidget);
    expect(find.text('2 hr 15 min free'), findsOneWidget);
    expect(find.text('Updated yesterday'), findsOneWidget);
    // One small line. Nothing is wrong with these classes.
    expect(find.textContaining('onnection'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Sign in with UCT'), findsNothing);
  });

  testWidgets('Classes that are old enough to mislead say so, in full', (
    tester,
  ) async {
    await open(
      tester,
      signedIn: false,
      account: true,
      size: const Size(320, 640),
      scale: 2,
    );
    briefing.show(
      events: [_class('11:00', '11:45', 'CSC2002S/LEC')],
      savedAt: DateTime.utc(2026, 10, 16, 6),
    );
    unawaited(store.studentPortal.restore());
    await tester.pumpAndSettle();
    const words = 'Last updated 4 days ago. It may have changed since.';
    await tester.scrollUntilVisible(find.text(words), 200);
    expect(
      tester.renderObject<RenderParagraph>(find.text(words)).didExceedMaxLines,
      isFalse,
    );
    final before = asked;
    await tester.ensureVisible(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(asked, before + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A day with classes missing is never called free', (
    tester,
  ) async {
    await open(tester);
    briefing.show(
      events: [
        _class('11:00', '11:45', 'CSC2002S/LEC'),
        _class('14:00', '14:45', 'MAM2000W/LEC'),
      ],
      error: 'A class may be missing here.',
      known: true,
      partial: true,
    );
    await tester.pumpAndSettle();
    expect(find.text('MAM2000W'), findsOneWidget);
    expect(find.textContaining(' free'), findsNothing);
    expect(find.textContaining('Done at'), findsNothing);
    expect(find.text('A class may be missing here.'), findsOneWidget);

    briefing.show(
      error: 'A class may be missing here.',
      known: true,
      partial: true,
    );
    await tester.pumpAndSettle();
    expect(find.text('No classes today.'), findsNothing);

    // Nothing is missing, only the newest answer.
    briefing.show(trouble: Trouble.noAnswer);
    await tester.pumpAndSettle();
    expect(find.text('No classes today.'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('Somebody is told that the sign-in ended when UCT says so', (
    tester,
  ) async {
    // Nothing left on the phone to ask UCT with.
    await open(tester, signedIn: false, account: true, cookie: '');
    unawaited(store.studentPortal.restore());
    await tester.pumpAndSettle();
    expect(find.text('Your UCT sign-in ended'), findsOneWidget);
    expect(find.text('Sign in again'), findsOneWidget);
    expect(find.text('Couldn’t load your classes'), findsNothing);
    expect(find.text('See your next class here'), findsNothing);
  });

  testWidgets('A course gets its name as soon as somebody publishes it', (
    tester,
  ) async {
    await open(tester);
    briefing.show(events: [_class('11:00', '11:45', 'CSC2002S/LEC')]);
    await tester.pumpAndSettle();
    expect(find.text('CSC2002S'), findsOneWidget);
    CourseNames.instance.fromAmathuba({'CSC2002S': 'Computer Science 2B'});
    await tester.pumpAndSettle();
    expect(find.text('Computer Science 2B'), findsOneWidget);
    expect(find.text('CSC2002S · Lecture · 45 min'), findsOneWidget);
  });

  testWidgets('Due soon only speaks when it knows of something', (
    tester,
  ) async {
    AmathubaActivity work(int number, {bool completed = false}) =>
        AmathubaActivity.fromJson({
          'id': '$number',
          'dueDate': '2026-10-2${1 + number ~/ 3}T1$number:00:00Z',
          'completed': completed,
          'source': {
            'name': 'Assignment $number',
            'organization': {'name': 'CSC2002S 2026 | Computer Science 2B'},
          },
        });
    // 10:13 in Cape Town, five minutes before the clock on the page.
    final synced = DateTime.utc(2026, 10, 20, 8, 13);
    await open(tester);
    expect(find.text('Due soon'), findsNothing);

    CourseworkFeed.instance.publish([work(1, completed: true)], synced);
    await tester.pumpAndSettle();
    expect(find.text('Due soon'), findsNothing);
    expect(find.textContaining('nothing due'), findsNothing);

    CourseworkFeed.instance.publish([
      for (var i = 1; i <= 5; i++) work(i),
    ], synced);
    await tester.pumpAndSettle();
    expect(find.text('Due soon'), findsOneWidget);
    expect(find.textContaining('Assignment'), findsNWidgets(3));
    expect(find.text('2 more'), findsOneWidget);
    expect(find.textContaining('Updated'), findsNothing);

    // An old list says how old it is.
    CourseworkFeed.instance.publish([
      work(1),
    ], synced.subtract(const Duration(hours: 2)));
    await tester.pumpAndSettle();
    expect(find.text('Updated 08:13'), findsOneWidget);
  });

  testWidgets('A task is ticked off on Home and can be put back', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await store.personal.saveTask(
      PersonalTask(
        id: 't',
        title: 'Return the textbook',
        created: DateTime.utc(2026, 10),
        dueDay: DateTime.utc(2026, 10, 20),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Return the textbook'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Mark Return the textbook as done'));
    await tester.pumpAndSettle();
    expect(find.text('Return the textbook'), findsNothing);
    expect(store.personal.tasks.single.isDone, isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Return the textbook'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('A finished task leaves once its tick was seen', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    for (final title in ['Return the textbook', 'Call home']) {
      await store.personal.saveTask(
        PersonalTask(
          id: title,
          title: title,
          created: DateTime.utc(2026, 10),
          dueDay: DateTime.utc(2026, 10, 20),
        ),
      );
    }
    await tester.pumpAndSettle();
    final tick = find.byIcon(PhosphorIconsFill.checkCircle);
    final tile = find.byType(DueTile);
    final before = tester.getSize(tile).height;

    await tester.tap(find.bySemanticsLabel('Mark Return the textbook as done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Return the textbook'), findsOneWidget);
    expect(find.descendant(of: tile, matching: tick), findsOneWidget);
    expect(tester.getSize(tile).height, before);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Return the textbook'), findsNothing);
    expect(find.text('Call home'), findsOneWidget);
    expect(find.descendant(of: tile, matching: tick), findsNothing);
    expect(tester.getSize(tile).height, lessThan(before));
    semantics.dispose();
  });

  testWidgets('With large text the tick stands over the dates', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, scale: 2, height: 2600);
    final day = DateTime.utc(2026, 10, 20);
    CourseworkFeed.instance.publish([
      AmathubaActivity.fromJson({
        'id': '1',
        'dueDate': '2026-10-21T21:59:00Z',
        'source': {
          'name': 'Essay',
          'organization': {'name': 'CSC2002S 2026 | Computer Science 2B'},
        },
      }),
    ], DateTime.utc(2026, 10, 20, 8, 13));
    await store.personal.saveTask(
      PersonalTask(id: 't', title: 'Call home', created: day, dueDay: day),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Their words begin at the same place.
    expect(
      tester.getTopLeft(find.text('Call home')).dx,
      tester.getTopLeft(find.text('Essay')).dx,
    );
    final tick = find.bySemanticsLabel('Mark Call home as done');
    expect(tester.getSize(tick), const Size.square(48));
    await tester.tap(tick);
    await tester.pumpAndSettle();
    expect(store.personal.tasks.single.isDone, isTrue);
    semantics.dispose();
  });
}
