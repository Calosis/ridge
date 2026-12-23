import 'dart:async';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

class PendingPortal extends StudentPortal {
  final feed = Completer<CalendarFeed>();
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
  Future<List<CampusAlert>> alerts() async {
    alertRequests++;
    return const [];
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
  test(
    'Asks for the classes once, and says in plain words why there are none',
    () async {
      final portal = PendingPortal()..authenticated = true;
      final briefing = CampusBriefing(portal);
      final pending = briefing.refresh();
      expect(portal.timetableRequests, 1);
      portal.updateBadge();
      expect(portal.timetableRequests, 1);
      expect(portal.alertRequests, 0, reason: 'the notices ask for those');
      expect(briefing.loading, isTrue);
      portal.feed.completeError(http.ClientException('offline'));
      await pending;
      expect(briefing.eventsAt, isNull);
      expect(briefing.error, Trouble.offline.words());
      expect(briefing.loading, isFalse);
      briefing.dispose();
      portal.dispose();
    },
  );
  test(
    'A delayed personal response cannot repopulate Today after sign-out',
    () async {
      final portal = PendingPortal()..authenticated = true;
      final briefing = CampusBriefing(portal);
      final pending = briefing.refresh();
      portal.feed.complete(const CalendarFeed(events: [], errors: []));
      await Future<void>.delayed(Duration.zero);
      portal.endSession();
      await pending;
      expect(briefing.events, isEmpty);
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
      portal.feed.complete(const CalendarFeed(events: [], errors: []));
      await pending;
      portal.dispose();
    },
  );
}
