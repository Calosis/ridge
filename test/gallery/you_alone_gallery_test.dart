import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/profile/reminders_page.dart';
import 'package:ridge/features/safety/safety_page.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_select.dart';
import 'package:ridge/ui/ridge_skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery.dart';

/// The pages students meet on their own, before or between everything else:
/// reminders, Campus Protection, the welcome, the lock and the pickers.

class _Clock extends CampusClock {
  _Clock(this.now);

  final DateTime now;

  @override
  DateTime get value => now;
}

final _morning = DateTime.utc(2026, 10, 21, 7, 10);
final _afternoon = DateTime.utc(2026, 10, 21, 16, 20);

class _Portal extends StudentPortal {
  _Portal({bool signedIn = true})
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

class _Briefing extends CampusBriefing {
  _Briefing(super.portal);

  @override
  Future<void> refresh() async {}
}

/// A phone that has not been asked, or has said no.
class _Silent extends Fake implements FlutterLocalNotificationsPlugin {
  @override
  T? resolvePlatformSpecificImplementation<
    T extends FlutterLocalNotificationsPlatform
  >() => null;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => null;

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => [];
}

/// Allows everything, without a phone to schedule on.
class _Reminders extends CalendarReminders {
  _Reminders(super.preferences, super.briefing, {super.personal})
    : super(plugin: _Silent());

  @override
  Future<void> setLead(String calendar, int minutes) async {
    await preferences.setString(
      'calendarReminderSettings',
      jsonEncode({...settings, calendar: minutes}),
    );
    notifyListeners();
  }
}

StudentEvent _event(
  String title,
  String code,
  int day,
  String start,
  String venue, {
  String calendar = 'Classes',
}) => StudentEvent.fromJson({
  'description1': title,
  'description2': 'Lecture',
  'courseCode': code,
  'start': '2026-10-${day}T$start:00+02:00',
  'end': '2026-10-${day}T23:00:00+02:00',
  'locationDescription': venue,
}, calendar: calendar);

final _week = [
  _event('Parallel programming', 'CSC2002S', 21, '08:00', 'Snape LT1'),
  _event('Linear algebra', 'MAM2000W', 21, '12:00', 'Menzies LT10'),
  _event(
    'House committee',
    '',
    21,
    '18:30',
    'Clarinus Village',
    calendar: 'Residence events',
  ),
  _event('Systems analysis', 'INF2011S', 22, '09:00', 'Leslie Social 2A'),
  _event(
    'Parallel programming practical',
    'CSC2002S',
    22,
    '14:00',
    'Computer Science Building',
  ),
  _event('Linear algebra', 'MAM2000W', 23, '12:00', 'Menzies LT10'),
  _event('Systems analysis', 'INF2011S', 26, '09:00', 'Leslie Social 2A'),
];

void main() {
  setUpAll(loadGalleryFonts);

  // Android's own background check for notices, on and working.
  const session = MethodChannel('ridge/session');
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          session,
          (call) async => call.method == 'alertNotificationStatus'
              ? {
                  'enabled': true,
                  'allowed': true,
                  'restricted': false,
                  'paused': false,
                  'scheduled': true,
                  'failing': false,
                  'lastSuccess': DateTime.utc(
                    2026,
                    10,
                    21,
                    5,
                    30,
                  ).millisecondsSinceEpoch,
                }
              : null,
        ),
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(session, null),
  );

  Future<void> show(
    WidgetTester tester,
    Widget page,
    Brightness brightness, {
    Size size = phone,
    double textScale = 1,
    bool settle = true,
    DateTime? now,
  }) async {
    // A new app each time, so no scroll offset carries over.
    await tester.pumpWidget(const SizedBox());
    final clock = _Clock(now ?? _morning);
    addTearDown(clock.dispose);
    return pumpGallery(
      tester,
      page,
      brightness: brightness,
      size: size,
      textScale: textScale,
      settle: settle,
      builder: (context, child) => ClockScope(clock: clock, child: child!),
    );
  }

  Future<CalendarReminders> reminders({
    Map<String, int> settings = const {},
    List<StudentEvent>? events,
    List<String> calendars = const ['Classes', 'Exams', 'Residence events'],
    bool signedIn = true,
    bool allowed = true,
  }) async {
    SharedPreferences.setMockInitialValues({
      'calendarReminderSettings': jsonEncode(settings),
    });
    final preferences = await SharedPreferences.getInstance();
    final briefing = _Briefing(_Portal(signedIn: signedIn))
      ..calendars = calendars
      ..events = events ?? _week;
    addTearDown(briefing.dispose);
    final reminders = allowed
        ? _Reminders(preferences, briefing)
        : CalendarReminders(preferences, briefing, plugin: _Silent());
    addTearDown(reminders.dispose);
    return reminders;
  }

  galleryTest('Reminders through a day', (tester, brightness, look) async {
    final plan = await reminders(
      settings: {'Classes': 10, 'Residence events': 30},
    );
    await show(tester, RemindersPage(reminders: plan), brightness);
    expect(find.text('07:50'), findsOneWidget);
    await shoot(tester, 'reminders-morning-$look');

    // A new lead time moves the hero and everything after it.
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Residence events reminders'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'reminders-calendars-$look');
    await tester.tap(find.text('10 minutes before'));
    await tester.pumpAndSettle();
    await shoot(tester, 'reminders-lead-$look');
    await tester.tap(find.text('30 minutes before').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('so 07:30 for your 08:00'), findsOneWidget);

    await show(
      tester,
      RemindersPage(key: const ValueKey('late'), reminders: plan),
      brightness,
      now: _afternoon,
    );
    expect(find.text('18:00'), findsOneWidget);
    await shoot(tester, 'reminders-evening-$look');
  });

  /// What a student might add: a weekly shift, training and a task.
  Future<PersonalCalendar> added(CalendarReminders plan) async {
    final own = PersonalCalendar(plan.preferences, plan.briefing.portal);
    addTearDown(own.dispose);
    await own.saveEntries([
      PersonalEntry(
        id: 'shift',
        title: 'Shift at the library',
        day: DateTime.utc(2026, 10, 21),
        from: 16 * 60,
        to: 19 * 60,
        kind: PersonalKind.work,
        place: 'Jagger Reading Room',
        remind: 30,
        repeat: WeeklyRepeat(
          weekdays: const [3],
          until: DateTime.utc(2026, 11, 18),
        ),
      ),
      PersonalEntry(
        id: 'gym',
        title: 'Netball training',
        day: DateTime.utc(2026, 10, 22),
        from: 17 * 60,
        to: 18 * 60,
        kind: PersonalKind.sport,
        place: 'Sports Centre',
        remind: 60,
      ),
    ]);
    await own.saveTask(
      PersonalTask(
        id: 'book',
        title: 'Return the statistics book',
        created: DateTime.utc(2026, 10, 1),
        dueDay: DateTime.utc(2026, 10, 23),
        courseCode: 'STA1006S',
        remind: 0,
      ),
    );
    return own;
  }

  galleryTest('Reminders for what the student added', (
    tester,
    brightness,
    look,
  ) async {
    final base = await reminders(settings: {'Classes': 10});
    final own = await added(base);
    final opened = <String>[];
    final plan = _Reminders(base.preferences, base.briefing, personal: own)
      ..onOpenItem = opened.add;
    addTearDown(plan.dispose);
    await show(tester, RemindersPage(reminders: plan), brightness);
    await shoot(tester, 'reminders-own-$look');
    await tester.scrollUntilVisible(
      find.text('Shift at the library').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Shift at the library').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'reminders-own-after-$look');
    await tester.tap(find.text('Shift at the library').first);
    // A class of UCT's has nothing to open here.
    await Scrollable.ensureVisible(
      tester.element(find.text('Linear algebra').first),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Linear algebra').first);
    await tester.pumpAndSettle();
    expect(opened, ['shift@2026-10-21']);
  });

  galleryTest('Reminders without a UCT session', (
    tester,
    brightness,
    look,
  ) async {
    // A visitor's own entries can buzz too.
    final visitor = await reminders(signedIn: false);
    final theirs = _Reminders(
      visitor.preferences,
      visitor.briefing,
      personal: await added(visitor),
    );
    addTearDown(theirs.dispose);
    await show(tester, RemindersPage(reminders: theirs), brightness);
    // The shift repeats every week.
    expect(find.text('15:30'), findsWidgets);
    expect(find.text('Your calendars'), findsNothing);
    await shoot(tester, 'reminders-visitor-$look');

    // Without a session it is the same student: the bells stay, and what waits
    // on the phone is counted.
    final base = await reminders(settings: {'Classes': 10});
    final own = await added(base);
    final at = DateTime.utc(2026, 10, 22, 6, 50);
    await base.preferences.setString(
      'calendarReminders.scheduled.v1',
      jsonEncode({
        'space': own.space,
        'items': [
          for (final id in [1, 2])
            {
              'id': id,
              'at': at.add(Duration(hours: id)).millisecondsSinceEpoch,
              'calendar': 'Classes',
              'exam': false,
            },
        ],
      }),
    );
    final plan = _Reminders(base.preferences, base.briefing, personal: own);
    addTearDown(plan.dispose);
    base.briefing
      ..events = []
      ..calendars = [];
    final portal = base.briefing.portal as _Portal
      ..lose(StudentSession.unconfirmed);
    await show(
      tester,
      RemindersPage(key: const ValueKey('lapsed'), reminders: plan),
      brightness,
      size: const Size(412, 1900),
    );
    expect(
      find.textContaining(
        'You’ll still get 2 reminders from your UCT calendars.',
      ),
      findsOneWidget,
    );
    expect(find.text('nothing on it this week or next'), findsNothing);
    expect(find.text('Couldn’t load your calendars'), findsOneWidget);
    expect(find.textContaining('ended'), findsNothing);
    expect(find.textContaining('Sign in'), findsNothing);
    await shoot(tester, 'reminders-offline-$look');

    portal.lose(StudentSession.ended);
    await tester.pumpAndSettle();
    expect(find.text('Your UCT sign-in ended'), findsOneWidget);
    expect(find.textContaining('2 reminders from your UCT'), findsOneWidget);
    await shoot(tester, 'reminders-lapsed-$look');
    await tester.tap(find.bySemanticsLabel('Classes reminders'));
    await tester.pumpAndSettle();
    expect(plan.settings['Classes'], -1);
    expect(find.textContaining('still arrive'), findsNothing);
  });

  galleryTest('Reminders, nothing on yet', (tester, brightness, look) async {
    final plan = await reminders();
    await show(
      tester,
      RemindersPage(reminders: plan),
      brightness,
      now: DateTime.utc(2026, 10, 21, 20, 5),
    );
    expect(find.textContaining('This would be the first'), findsOneWidget);
    await shoot(tester, 'reminders-offer-$look');
    final bell = tester.state(find.byType(ReminderBell).first);
    await tester.tap(find.text('Turn on Classes'));
    await tester.pumpAndSettle();
    expect(plan.settings['Classes'], 10);
    // The same bell, so it could ring while the plan appeared above it.
    expect(tester.state(find.byType(ReminderBell).first), same(bell));
    expect(find.text('Turn on Classes'), findsNothing);
  });

  galleryTest('Reminders the phone refuses', (tester, brightness, look) async {
    final plan = await reminders(allowed: false);
    await show(tester, RemindersPage(reminders: plan), brightness);
    await tester.scrollUntilVisible(
      find.text('Turn on Classes'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Turn on Classes'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications are off'), findsOneWidget);
    expect(plan.settings['Classes'] ?? -1, -1);
    await shoot(tester, 'reminders-refused-$look');
  });

  galleryTest('Reminders without a plan', (tester, brightness, look) async {
    final out = await reminders(signedIn: false);
    await show(tester, RemindersPage(reminders: out), brightness);
    await shoot(tester, 'reminders-signedout-$look');

    final loading = await reminders(events: [], calendars: []);
    loading.briefing.loading = true;
    await show(
      tester,
      RemindersPage(key: const ValueKey('loading'), reminders: loading),
      brightness,
      settle: false,
    );
    await shoot(tester, 'reminders-loading-$look');

    final failed = await reminders(events: [], calendars: []);
    failed.briefing.error =
        'UCT isn’t answering right now. Try again in a few minutes.';
    await show(
      tester,
      RemindersPage(key: const ValueKey('failed'), reminders: failed),
      brightness,
    );
    await shoot(tester, 'reminders-failed-$look');

    final none = await reminders(events: [], calendars: []);
    await show(
      tester,
      RemindersPage(key: const ValueKey('none'), reminders: none),
      brightness,
    );
    expect(find.text('No calendars yet'), findsOneWidget);

    final quiet = await reminders(events: [], settings: {'Classes': 10});
    await show(
      tester,
      RemindersPage(key: const ValueKey('quiet'), reminders: quiet),
      brightness,
    );
    await shoot(tester, 'reminders-quiet-$look');
  });

  galleryTest('Reminders, small and large', (tester, brightness, look) async {
    final plan = await reminders(
      settings: {'Classes': 10, 'Residence events': 30},
    );
    await show(
      tester,
      RemindersPage(reminders: plan),
      brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'reminders-150-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -470));
    await tester.pumpAndSettle();
    await shoot(tester, 'reminders-150-2-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    await shoot(tester, 'reminders-150-3-$look');
  });

  galleryTest('Campus Protection', (tester, brightness, look) async {
    await show(tester, const SafetyPage(), brightness);
    await shoot(tester, 'safety-idle-$look');
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Hold to call')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 780));
    expect(find.text('Keep holding'), findsOneWidget);
    await shoot(tester, 'safety-holding-$look');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Hold to call'), findsOneWidget);
    await tester.tap(find.text('Or tap to call'));
    await tester.pumpAndSettle();
    await shoot(tester, 'safety-confirm-$look');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await shoot(tester, 'safety-end-$look');

    await show(
      tester,
      const SafetyPage(key: ValueKey('small')),
      brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'safety-150-$look');
  });

  galleryTest('Pickers', (tester, brightness, look) async {
    const stops = [
      'Upper Campus South',
      'Upper Campus North',
      'Claremont',
      'Tugwell',
      'Hiddingh',
      'Clarinus',
      'Liesbeeck Gardens',
      'Forest Hill',
      'Obz Square',
      'Bremner',
      'Kramer',
      'Health Sciences',
      'Rochester House',
    ];
    var stop = stops.first;
    await show(
      tester,
      StatefulBuilder(
        builder: (context, setState) => RidgePage(
          title: 'Pickers',
          actions: [
            RidgeActionMenu<String>(
              label: 'More',
              options: const [
                RidgeOption('share', 'Share', icon: PhosphorIconsRegular.share),
                RidgeOption('save', 'Save'),
              ],
              onSelected: (_) {},
            ),
          ],
          children: [
            RidgeSelect<String>(
              label: 'Boarding at',
              value: stop,
              options: [for (final stop in stops) RidgeOption(stop, stop)],
              onChanged: (value) => setState(() => stop = value),
            ),
            const SizedBox(height: 24),
            RidgeSelect<int>(
              label: 'Semester',
              compact: true,
              value: 2,
              options: const [
                RidgeOption(1, 'Semester 1'),
                RidgeOption(2, 'Semester 2'),
              ],
              onChanged: (_) {},
            ),
          ],
        ),
      ),
      brightness,
    );
    await shoot(tester, 'picker-fields-$look');
    await tester.tap(find.text('Upper Campus South'));
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-search-$look');
    await tester.enterText(find.byType(TextField), 'cl');
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-filtered-$look');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semester 2'));
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-short-$look');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await shoot(tester, 'picker-menu-$look');
  });

  galleryTest('Refreshing', (tester, brightness, look) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    final done = Completer<void>();
    await show(
      tester,
      RidgePage(
        title: 'Buildings',
        onRefresh: () => done.future,
        refreshLabel: 'Checking the campus map',
        children: const [RidgeLoadingCards(count: 3)],
      ),
      brightness,
      settle: false,
    );
    final gesture = await tester.startGesture(const Offset(206, 300));
    await gesture.moveBy(const Offset(0, 30));
    await gesture.moveBy(const Offset(0, 90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await shoot(tester, 'refresh-pull-$look');
    await gesture.moveBy(const Offset(0, 160));
    await gesture.up();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shoot(tester, 'refresh-busy-$look');
    done.complete();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpWidget(const SizedBox());
  });

  // Every phone and tablet.
  late CalendarReminders devicePlan;
  setUp(() async {
    devicePlan = await reminders(
      settings: {'Classes': 10, 'Residence events': 30},
    );
  });
  Widget at(Widget page) {
    final clock = _Clock(_morning);
    addTearDown(clock.dispose);
    return ClockScope(clock: clock, child: page);
  }

  galleryDeviceTest(
    'reminders',
    () => at(RemindersPage(reminders: devicePlan)),
  );
  galleryDeviceTest(
    'safety',
    () => at(const SafetyPage()),
    visit: (tester, device) async {
      final view = tester.view.physicalSize / tester.view.devicePixelRatio;
      // The call and its alternative are both there before any scrolling.
      for (final action in ['Hold to call', 'Or tap to call']) {
        final bounds = tester.getRect(find.text(action));
        expect(bounds.bottom, lessThan(view.height), reason: action);
      }
    },
  );
}
