import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/device_security.dart';
import 'package:ridge/core/home_widgets/home_widgets.dart';
import 'package:ridge/data/campus/building.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/profile/profile_page.dart';
import 'package:ridge/features/profile/saved_page.dart';
import 'package:ridge/features/profile/sign_out.dart';
import 'package:ridge/features/search/campus_destinations.dart';
import 'package:ridge/features/search/search_page.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery.dart';

/// Wednesday morning in term, so the sky, classes and buses agree.
final _now = DateTime.utc(2026, 10, 21, 9, 12);

class _Clock extends CampusClock {
  @override
  DateTime get value => _now;
}

class _Portal extends StudentPortal {
  _Portal({required bool signedIn})
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ) {
    authenticated = signedIn;
    if (signedIn) {
      displayName = 'Naledi Mokoena';
      personId = 'TEST001';
    }
  }

  /// UCT says that the session is over, or cannot be reached.
  void lose(StudentSession why) {
    lost = why;
    authenticated = false;
    displayName = null;
    personId = null;
    notifyListeners();
  }

  StudentSession? lost;

  @override
  StudentSession get session =>
      authenticated ? StudentSession.active : lost ?? StudentSession.visitor;

  @override
  bool get offline => session == StudentSession.unconfirmed;

  @override
  String? get firstName => session == StudentSession.visitor ? null : 'Naledi';

  @override
  Future<bool> restore() async {
    asked++;
    return false;
  }

  int asked = 0;

  @override
  String? get account => session == StudentSession.visitor ? null : 'TEST001';

  @override
  Future<void> signOut() {
    lost = null;
    return super.signOut();
  }
}

class _Security extends DeviceSecurity {
  _Security(super.preferences);

  @override
  bool get available => true;

  @override
  Future<void> check() async {}

  @override
  Future<bool> authenticate({String reason = ''}) async => false;
}

class _Store extends CampusStore {
  _Store(super.preferences, {required bool signedIn})
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        portal: _Portal(signedIn: signedIn),
      );

  late final _security = _Security(preferences);

  @override
  DeviceSecurity get security => _security;
}

class _Briefing extends CampusBriefing {
  _Briefing(super.portal);

  @override
  Future<void> refresh() async {}
}

ShuttleRoute _route(String id, String number, String name, List<String> stops) {
  final times = [
    for (var hour = 6; hour < 22; hour++)
      for (final minute in [5, 35])
        [
          for (var i = 0; i < stops.length; i++)
            '${'$hour'.padLeft(2, '0')}:${'${minute + i * 6}'.padLeft(2, '0')}',
        ],
  ];
  return ShuttleRoute(
    id: id,
    number: number,
    name: name,
    notice: '',
    sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample-$id/pubhtml',
    tabs: [
      Timetable(label: 'Mon - Fri', gid: '0', rows: [stops, ...times]),
    ],
  );
}

StudentEvent _event(
  String title,
  String code,
  String kind,
  int day,
  String start,
  String end,
  String venue, {
  String calendar = 'Classes',
}) => StudentEvent.fromJson({
  'description1': title,
  'description2': kind,
  'courseCode': code,
  'start': '2026-10-${day}T$start:00+02:00',
  'end': '2026-10-${day}T$end:00+02:00',
  'locationDescription': venue,
}, calendar: calendar);

Future<_Store> _store({
  bool signedIn = true,
  Map<String, Object> preferences = const {},
}) async {
  SharedPreferences.setMockInitialValues(preferences);
  final store = _Store(
    await SharedPreferences.getInstance(),
    signedIn: signedIn,
  );
  store
    ..buildings = const [
      Building(name: 'Menzies Building', campus: 'Upper Campus', grid: 'D4'),
      Building(name: 'Snape Building', campus: 'Upper Campus', grid: 'C5'),
      Building(
        name: 'Leslie Social Science',
        campus: 'Upper Campus',
        grid: 'E3',
      ),
      Building(
        name: 'Kramer Law Building',
        campus: 'Middle Campus',
        grid: 'G2',
      ),
      Building(
        name: 'Molly Blackburn Hall',
        campus: 'Upper Campus',
        grid: 'D3',
      ),
      Building(name: 'Centlivres Building', campus: 'Upper Campus', grid: 'E5'),
    ]
    ..routes = [
      _route('0', '1', 'Claremont', ['UC SOUTH', 'CLAREMONT', 'TUGWELL']),
      _route('1', '2', 'Bremner-Kramer', ['UC NORTH', 'KRAMER', 'BREMNER']),
      _route('2', '10 / 17', 'Hiddingh', ['UC SOUTH', 'HIDDINGH', 'FHS']),
      _route('3', '9A', 'Clarinus - Liesbeeck', ['UC NORTH', 'CLARINUS']),
    ];
  store.content
    ..features = [
      for (final (id, title) in [
        ('34909', 'Libraries'),
        ('5001', 'Student Wellness Service'),
        ('50688', 'Careers Service'),
        ('82666', 'Writing Centre'),
        ('5004', 'ICTS Helpdesk'),
        ('5005', 'Residence services'),
      ])
        UctFeature.fromJson({
          'code': id,
          'desc': title,
          'menuRefCode': 'TILE',
          'action': 'https://example.test/$id',
        }),
    ]
    ..positions = {
      for (final (id, name) in [
        ('p1', 'Chancellor Oppenheimer Library'),
        ('p2', 'Computer Science Building'),
        ('p3', 'Sarah Baartman Hall'),
        ('p4', 'Snape LT1'),
        ('p5', 'Bolus Herbarium Library'),
      ])
        id: CampusPosition.fromJson(id, {
          'desc': name,
          'latitude': '-33.957',
          'longitude': '18.461',
        }),
    }
    ..maps = [
      UctMap.fromJson({
        'code': 'upper',
        'desc': 'Upper Campus',
        'locations': [
          {
            'code': 'buildings',
            'desc': 'Buildings',
            'positions': ['p1', 'p2', 'p3', 'p4', 'p5'],
          },
        ],
      }),
    ];
  return store;
}

_Briefing _briefing(CampusStore store, {bool empty = false}) {
  final briefing = _Briefing(store.studentPortal);
  if (empty) return briefing;
  return briefing
    ..calendars = ['Classes', 'Exams', 'Residence events']
    ..events = [
      _event(
        'Parallel programming',
        'CSC2002S',
        'Lecture',
        21,
        '10:00',
        '10:45',
        'Snape LT1',
      ),
      _event(
        'Parallel programming',
        'CSC2002S',
        'Practical',
        22,
        '14:00',
        '16:00',
        'Computer Science Building',
      ),
      _event(
        'Linear algebra',
        'MAM2000W',
        'Lecture',
        21,
        '12:00',
        '12:45',
        'Menzies LT10',
      ),
      _event(
        'Systems analysis',
        'INF2011S',
        'Lecture',
        23,
        '09:00',
        '09:45',
        'Leslie Social Science 2A',
      ),
      _event(
        'House committee',
        '',
        'Meeting',
        23,
        '19:00',
        '20:00',
        'Clarinus Village',
        calendar: 'Residence events',
      ),
    ];
}

/// The clock sits above the navigator, as in the app.
TransitionBuilder _clocked(CampusClock clock) =>
    (context, child) => ClockScope(clock: clock, child: child!);

void main() {
  setUpAll(loadGalleryFonts);

  late _Clock clock;
  setUp(() => clock = _Clock());
  tearDown(() => clock.dispose());

  Future<void> show(
    WidgetTester tester,
    Widget page,
    Brightness brightness, {
    Size size = phone,
    double textScale = 1,
    bool settle = true,
  }) => pumpGallery(
    tester,
    page,
    brightness: brightness,
    size: size,
    textScale: textScale,
    settle: settle,
    builder: _clocked(clock),
  );

  const savedThings = [
    'route:0',
    'route:2',
    'position:p1',
    'building:Menzies Building:Upper Campus',
    'service:5001',
  ];
  final settled = {
    'favorites': savedThings,
    'jammieStops': ['UC SOUTH'],
    'recentSearches': ['Snape LT1', 'Claremont', 'Printing'],
    'calendarReminderSettings': jsonEncode({'Classes': 10, 'Exams': 1440}),
    'biometricAsked': true,
  };

  galleryTest('You, signed in', (tester, brightness, look) async {
    final store = await _store(preferences: settled);
    final briefing = _briefing(store);
    final reminders = CalendarReminders(
      store.preferences,
      briefing,
      personal: store.personal,
    );
    await show(
      tester,
      ProfilePage(store: store, reminders: reminders),
      brightness,
    );
    await shoot(tester, 'you-profile-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await shoot(tester, 'you-profile-end-$look');
    await tester.tap(find.text('About Ridge'));
    await tester.pumpAndSettle();
    await shoot(tester, 'you-about-$look');
    reminders.dispose();
    briefing.dispose();
  });

  galleryTest('You, as a visitor', (tester, brightness, look) async {
    final store = await _store(signedIn: false);
    await show(tester, ProfilePage(store: store), brightness);
    await shoot(tester, 'you-visitor-$look');
    await show(
      tester,
      ProfilePage(store: store),
      brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'you-visitor-150-$look');
  });

  galleryTest('You, offering a widget', (tester, brightness, look) async {
    final asked = <Object?>[];
    var takes = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(HomeWidgets.channel, (call) async {
      if (call.method == 'canAdd') return true;
      asked.add(call.arguments);
      return takes;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(HomeWidgets.channel, null),
    );
    await show(
      tester,
      ProfilePage(store: await _store(preferences: settled)),
      brightness,
    );
    Future<void> choose(String title) async {
      await tester.tap(find.text('Home screen widgets'));
      await tester.pumpAndSettle();
      if (asked.isEmpty) await shoot(tester, 'you-widgets-$look');
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }

    await choose('Coursework');
    expect(asked, ['coursework']);
    expect(find.textContaining('The widget wasn’t added.'), findsOneWidget);
    // Android asks and answers by itself, so Ridge claims nothing.
    takes = true;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await choose('Up next');
    expect(asked, ['coursework', 'upNext']);
    expect(find.textContaining('The widget wasn’t added.'), findsNothing);
  });

  galleryTest('You, adding a widget on an iPhone', (
    tester,
    brightness,
    look,
  ) async {
    final asked = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(HomeWidgets.channel, (call) async {
      asked.add(call.method);
      return true;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(HomeWidgets.channel, null),
    );
    final store = await _store(preferences: settled);
    for (final (size, scale, name) in [
      (phone, 1.0, 'you-iphone-widgets'),
      (smallPhone, 1.5, 'you-iphone-widgets-150'),
    ]) {
      await show(
        tester,
        ProfilePage(key: ValueKey(name), store: store),
        brightness,
        size: size,
        textScale: scale,
      );
      await tester.ensureVisible(find.text('Home screen widgets'));
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.tap(find.text('Home screen widgets'));
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpAndSettle();
      expect(find.text('Tap Edit, then Add Widget'), findsOneWidget);
      await shoot(tester, '$name-$look');
      Navigator.of(tester.element(find.text('Tap Edit, then Add Widget')))
          .pop();
      await tester.pumpAndSettle();
    }
    // Nothing is asked of iOS, which has no question for it.
    expect(asked.toSet(), {'canAdd'});
  });

  galleryTest('You, without a session', (tester, brightness, look) async {
    // The phone's secure storage, where typed-in marks are kept: empty.
    const secure = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      secure,
      (_) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        secure,
        null,
      ),
    );
    final store = await _store(preferences: settled);
    await store.personal.saveTask(
      PersonalTask(
        id: 'book',
        title: 'Return the statistics book',
        created: DateTime.utc(2026, 10, 1),
      ),
    );
    final portal = store.studentPortal as _Portal;
    portal.lose(StudentSession.unconfirmed);
    await show(tester, ProfilePage(store: store), brightness);
    // No signal is not a sign-out, and nobody is asked to sign in for it.
    expect(
      find.text('Couldn’t load your classes, marks and mail'),
      findsOneWidget,
    );
    expect(find.textContaining('ended'), findsNothing);
    expect(find.textContaining('Sign in'), findsNothing);
    expect(find.text('Naledi'), findsOneWidget);
    expect(find.text('Student card'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(portal.asked, 1);
    await shoot(tester, 'you-offline-$look');

    portal.lose(StudentSession.ended);
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t load your classes, marks and mail'),
      findsNothing,
    );
    expect(find.text('Your UCT sign-in ended'), findsOneWidget);
    expect(find.text('Naledi'), findsOneWidget);
    expect(find.text('Visitor'), findsNothing);
    await shoot(tester, 'you-lapsed-$look');

    // The way to hide what was added has to stay.
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your tasks will be hidden'), findsOneWidget);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete and sign out'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(store.personal.isVisitor, isTrue);
    expect(await store.personal.find('TEST001'), isEmpty);
  });

  galleryTest('Saved', (tester, brightness, look) async {
    final store = await _store(
      preferences: {
        ...settled,
        'favorites': [...savedThings, 'service:gone'],
      },
    );
    await show(tester, SavedPage(store: store), brightness);
    await shoot(tester, 'saved-full-$look');
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Hiddingh')),
    );
    await gesture.moveBy(const Offset(-30, 0));
    await gesture.moveBy(const Offset(-110, 0));
    await tester.pump();
    await shoot(tester, 'saved-swipe-$look');
    await gesture.moveBy(const Offset(-160, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(store.isFavorite('route:2'), isFalse);
    await shoot(tester, 'saved-undo-$look');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.isFavorite('route:2'), isTrue);
    expect(find.text('Hiddingh'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Remove Claremont'));
    await tester.pumpAndSettle();
    expect(store.isFavorite('route:0'), isFalse);
    expect(find.text('Claremont'), findsNothing);

    await show(
      tester,
      SavedPage(key: const ValueKey('small'), store: store),
      brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'saved-150-$look');
  });

  galleryTest('Saved, with nothing in it', (tester, brightness, look) async {
    final store = await _store();
    await show(tester, SavedPage(store: store), brightness);
    await shoot(tester, 'saved-empty-$look');
  });

  Future<void> type(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle();
  }

  galleryTest('Search', (tester, brightness, look) async {
    final store = await _store(preferences: settled);
    final briefing = _briefing(store);
    await show(
      tester,
      SearchPage(store: store, briefing: briefing),
      brightness,
    );
    await shoot(tester, 'search-start-$look');
    // The Hub's services and Ridge's own pages: no name leads to two places.
    final names = [for (final page in campusDestinations(store)) page.title];
    expect(names.toSet(), hasLength(names.length));
    await type(tester, 'snape');
    expect(find.text('Places'), findsOneWidget);
    await shoot(tester, 'search-place-$look');
    await type(tester, 'csc 2002');
    expect(find.text('Courses'), findsOneWidget);
    await shoot(tester, 'search-course-$look');
    await type(tester, 'cl');
    await shoot(tester, 'search-mixed-$look');
    await type(tester, 'marks');
    expect(find.textContaining('Course results'), findsOneWidget);
    // Marks live in several places, so each says which marks it has.
    expect(find.textContaining('you still need', findRichText: true), findsOne);
    expect(find.text('Your official marks from UCT'), findsOneWidget);
    expect(find.textContaining('released marks'), findsOneWidget);
    await shoot(tester, 'search-service-$look');
    await type(tester, 'library');
    expect(find.text('Library hours', findRichText: true), findsOneWidget);
    await shoot(tester, 'search-library-$look');
    await type(tester, 'vacation');
    expect(find.text('Academic dates', findRichText: true), findsOneWidget);
    await type(tester, 'parking');
    expect(find.text('How do I'), findsOneWidget);
    expect(find.text('Park on campus', findRichText: true), findsOneWidget);
    await shoot(tester, 'search-guide-$look');
    await type(tester, 'student card');
    expect(find.text('Student card', findRichText: true), findsOneWidget);
    expect(
      find.text('Your student number', findRichText: true),
      findsOneWidget,
    );
    await type(tester, 'campus id');
    expect(find.textContaining('Student card', findRichText: true), findsOne);
    await type(tester, 'quidditch');
    expect(find.text('No match on campus'), findsOneWidget);
    await shoot(tester, 'search-none-$look');
    briefing.dispose();
  });

  galleryTest('Search finds what the student added', (
    tester,
    brightness,
    look,
  ) async {
    final store = await _store(preferences: settled);
    await store.personal.saveEntries([
      PersonalEntry(
        id: 'shift',
        title: 'Shift at the library',
        day: DateTime.utc(2026, 10, 7),
        from: 16 * 60,
        to: 19 * 60,
        kind: PersonalKind.work,
        place: 'Jagger Reading Room',
        repeat: WeeklyRepeat(
          weekdays: const [3],
          until: DateTime.utc(2026, 11, 18),
        ),
      ),
      PersonalEntry(
        id: 'tour',
        title: 'Library tour',
        day: DateTime.utc(2026, 10, 5),
      ),
    ]);
    await store.personal.saveTask(
      PersonalTask(
        id: 'book',
        title: 'Return library book',
        created: DateTime.utc(2026, 10, 1),
        dueDay: DateTime.utc(2026, 10, 20),
        courseCode: 'STA1006S',
      ),
    );
    final briefing = _briefing(store);
    addTearDown(briefing.dispose);
    await show(
      tester,
      SearchPage(store: store, briefing: briefing),
      brightness,
    );
    await type(tester, 'shift');
    expect(
      find.text(
        'Next today at 16:00 · Jagger Reading Room',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await type(tester, 'library');
    expect(
      find.text('Overdue, was due yesterday · STA1006S', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text('Was on Monday 5 October', findRichText: true),
      findsOneWidget,
    );
    await shoot(tester, 'search-own-$look');
    await tester.tap(find.text('Shift at the library', findRichText: true));
    await tester.pumpAndSettle();
    await shoot(tester, 'search-own-open-$look');
    expect(find.text('Jagger Reading Room'), findsWidgets);
  });

  galleryTest('Search, as a visitor', (tester, brightness, look) async {
    final store = await _store(signedIn: false);
    final briefing = _briefing(store, empty: true);
    await show(
      tester,
      SearchPage(store: store, briefing: briefing),
      brightness,
    );
    await shoot(tester, 'search-visitor-$look');
    await type(tester, 'mam1000w');
    expect(find.text('Looking for a course?'), findsOneWidget);
    await type(tester, 'mam1000w');
    await shoot(tester, 'search-visitor-course-$look');
    briefing.dispose();
  });

  galleryTest('Turning the phone keeps the search', (
    tester,
    brightness,
    look,
  ) async {
    final store = await _store(preferences: settled);
    final briefing = _briefing(store);
    addTearDown(briefing.dispose);
    await show(
      tester,
      SearchPage(store: store, briefing: briefing),
      brightness,
    );
    await type(tester, 'library');
    tester.view.physicalSize = tester.view.physicalSize.flipped;
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'library',
    );
    expect(find.text('Places'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Every phone and tablet.
  late _Store devices;
  late _Briefing deviceBriefing;
  late CalendarReminders deviceReminders;
  setUp(() async {
    devices = await _store(preferences: settled);
    deviceBriefing = _briefing(devices);
    deviceReminders = CalendarReminders(
      devices.preferences,
      deviceBriefing,
      personal: devices.personal,
    );
  });
  tearDown(() {
    deviceReminders.dispose();
    deviceBriefing.dispose();
  });
  Widget at(Widget page) => ClockScope(clock: clock, child: page);

  galleryDeviceTest(
    'you',
    () => at(ProfilePage(store: devices, reminders: deviceReminders)),
  );
  galleryDeviceTest('saved', () => at(SavedPage(store: devices)));
  galleryDeviceTest(
    'sign-out',
    () => at(
      Builder(
        builder: (context) => Center(
          child: RidgeButton(
            label: 'Ask',
            onPressed: () => confirmSignOut(
              context,
              account: 'student-1',
              added: [
                AddedData(
                  find: (_) async => ['calendar entries', 'tasks'],
                  delete: (_) async {},
                ),
                AddedData(
                  find: (_) async => ['typed-in marks', 'study history'],
                  delete: (_) async {},
                ),
              ],
              signOut: () async {},
            ),
          ),
        ),
      ),
    ),
    visit: (tester, device) async {
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      // The phone shows how it opens, the others what the switch changes.
      if (device == 'phone') return;
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Delete and sign out'), findsOneWidget);
    },
  );
  galleryDeviceTest(
    'search',
    () => at(SearchPage(store: devices, briefing: deviceBriefing)),
  );
  galleryDeviceTest(
    'search-results',
    () => at(SearchPage(store: devices, briefing: deviceBriefing)),
    visit: (tester, device) => type(tester, 'cl'),
  );
}
