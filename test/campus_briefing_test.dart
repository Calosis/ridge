import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:flutter_test/flutter_test.dart';

class PendingPortal extends StudentPortal {
  final feed = Completer<CalendarFeed>();
  final notices = Completer<List<CampusAlert>>();
  int version = 0;
  int timetableRequests = 0;
  int alertRequests = 0;

  @override
  int get generation => version;

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) {
    timetableRequests++;
    return feed.future;
  }

  @override
  Future<List<CampusAlert>> alerts() {
    alertRequests++;
    return notices.future;
  }

  void endSession() {
    authenticated = false;
    version++;
    notifyListeners();
  }

  void updateBadge() {
    unreadAlerts = 1;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Timetable and notices start together and notices survive timetable failure', () async {
    final portal = PendingPortal()..authenticated = true;
    final briefing = CampusBriefing(portal);
    final pending = briefing.refresh();
    expect(portal.timetableRequests, 1);
    expect(portal.alertRequests, 1);
    portal.updateBadge();
    expect(portal.timetableRequests, 1);
    expect(portal.alertRequests, 1);
    portal.notices.complete([
      CampusAlert.fromJson({'code': 'notice', 'title': 'Campus notice'}),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(briefing.alerts, hasLength(1));
    expect(briefing.loading, isTrue);
    portal.feed.completeError(Exception('offline'));
    await pending;
    expect(briefing.alerts, hasLength(1));
    expect(briefing.error, contains('Your day couldn’t sync'));
    expect(briefing.loading, isFalse);
    briefing.dispose();
    portal.dispose();
  });
  test(
    'A delayed personal response cannot repopulate Today after sign-out',
    () async {
      final portal = PendingPortal()..authenticated = true;
      final briefing = CampusBriefing(portal);
      final pending = briefing.refresh();
      portal.feed.complete(const CalendarFeed(events: [], errors: []));
      await Future<void>.delayed(Duration.zero);
      portal.endSession();
      portal.notices.complete([
        CampusAlert.fromJson({'code': 'old', 'title': 'Private notice'}),
      ]);
      await pending;
      expect(briefing.events, isEmpty);
      expect(briefing.alerts, isEmpty);
      expect(briefing.updatedAt, isNull);
      briefing.dispose();
      portal.dispose();
    },
  );
  test(
    'Disposing while a timetable is pending does not notify a dead page',
    () async {
      final portal = PendingPortal()..authenticated = true;
      final briefing = CampusBriefing(portal);
      final pending = briefing.refresh();
      briefing.dispose();
      portal.notices.complete([]);
      portal.feed.complete(const CalendarFeed(events: [], errors: []));
      await pending;
      portal.dispose();
    },
  );
}
