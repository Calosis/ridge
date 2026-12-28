import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/campus_weather.dart';
import 'package:ridge/data/personal/personal_models.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:ridge/features/exams/day/exam_day_page.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/ui/components/ridge_page.dart';
import 'package:ridge/ui/ridge_navigation.dart';

import '../gallery/campus_fixture.dart';
import 'exam_day_fixtures.dart';

/// Everything here is made up.

/// A made-up student with [exams], on a campus of three buildings and with the
/// buses of [examRoutes].
Future<CampusStore> examDayStore(
  WidgetTester tester, {
  required DateTime now,
  required List<StudentEvent> exams,
  StudentSession? session = StudentSession.active,
  String? rules = examRulesText,
  List<PersonalEntry> own = const [],
  String? stop = 'CLAREMONT',
  Duration age = const Duration(hours: 2, minutes: 5),
  Duration busAge = Duration.zero,
  bool metered = false,
  Future<http.Response> Function(http.Request request)? answer,
}) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('ridge/session'),
    (call) async => call.method == 'isMetered' ? metered : null,
  );
  final live = await examDayLive(rules: rules, answer: answer);
  final store = await campusStore(session: session, live: live);
  FlutterSecureStorage.setMockInitialValues({});
  store.routes = examRoutes(
    checkedAt: now.subtract(const Duration(hours: 3) + busAge),
  );
  if (stop != null) {
    await store.preferences.setStringList('jammieStops', [stop]);
  }
  if (session != StudentSession.visitor) {
    store.studentPortal
      ..authenticated = session == StudentSession.active
      ..personId = 'example-account'
      ..displayName = 'Lindiwe'
      ..examEvents = exams
      ..examsUpdated = now.subtract(age);
  }
  await store.personal.saveEntries(own);
  addTearDown(store.dispose);
  return store;
}

/// It would go on with the time of the computer.
class _StillClock extends CampusClock {
  @override
  void tick() {}
}

Widget _at(DateTime now, Widget child) {
  final clock = _StillClock()..value = now;
  addTearDown(clock.dispose);
  return ClockScope(clock: clock, child: child);
}

/// [ExamDayPage] at [now], which is campus time.
Widget examDayPage(CampusStore store, DateTime now, {DateTime? day}) => _at(
  now,
  ExamDayPage(
    store: store,
    day: day ?? DateTime.utc(now.year, now.month, now.day),
  ),
);

class _Briefing extends CampusBriefing {
  _Briefing(super.portal);
}

/// Home at [now], with nothing else in the day than [events].
Widget examDayHome(
  CampusStore store,
  DateTime now, {
  List<StudentEvent> events = const [],
}) {
  final weather = CampusWeatherController(
    client: MockClient((_) async => http.Response('', 503)),
  );
  final briefing = _Briefing(store.studentPortal)
    ..events = events
    ..eventsAt = now.subtract(const Duration(hours: 2))
    ..eventsUntil = now.add(const Duration(days: 12))
    ..updatedAt = DateTime.now();
  final scroll = ScrollController();
  addTearDown(() {
    weather.dispose();
    briefing.dispose();
    scroll.dispose();
  });
  return _at(
    now,
    RidgeSkyScope(
      weather: null,
      campusLight: true,
      child: Scaffold(
        body: RidgeDockLayout(
          index: 0,
          onSelect: (_) {},
          onSearch: () {},
          child: TodayPage(
            store: store,
            briefing: briefing,
            weather: weather,
            scrollController: scroll,
            onNavigate: (_) {},
            onProfile: () {},
            onSafety: () {},
            onSignIn: () {},
            onShuttle: () {},
          ),
        ),
      ),
    ),
  );
}
