import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:ridge/api/transport/reading.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/portal/portal_exception.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/notices/notices_feed.dart';
import 'package:ridge/features/notices/ridge_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/notices_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  RidgeNotice find(NoticesDesk desk, String id) => desk.feed.find(id)!;

  group('what counts as a notice', () {
    List<RidgeNotice> overdue(List<Map<String, dynamic>> work) =>
        overdueNotices(
          work.map(AmathubaActivity.fromJson),
          now: noticesNow,
          seen: (_) => false,
        );

    test('only open work from the last week is past due', () {
      expect(overdue(activitiesFixture).map((notice) => notice.key), ['late']);
      expect(overdue(activitiesFixture).single.urgent, isTrue);
    });

    test('a timetable note appears once for all its routes, until it ends', () {
      List<RidgeNotice> at(DateTime now) =>
          jammieNotices(routesFixture, now: now, seen: (_) => null);

      final notice = at(noticesNow).single;
      expect(notice.title, 'Exam timetable: 19 October - 20 November 2026');
      expect(notice.excerpt, 'Routes 1, 9A and 9B · Until 20 November');
      expect(notice.unread, isFalse);
      expect(at(DateTime.utc(2026, 11, 20, 12)), hasLength(1));
      expect(at(DateTime.utc(2026, 11, 21, 12)), isEmpty);
    });

    test('with saved routes only news about those is new', () {
      bool unread(Set<String> saved) => jammieNotices(
        routesFixture,
        now: noticesNow,
        saved: saved,
        seen: (_) => (first: noticesNow, read: false),
      ).single.unread;

      expect(unread({}), isTrue);
      expect(unread({'route:9A'}), isTrue);
      expect(unread({'route:4'}), isFalse);
    });
  });

  group('order', () {
    test('past due first, then by day with unread before read', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      final days = noticeDays(desk.feed.all, uctTime(noticesNow));

      expect(days.map((day) => day.title), [
        'Overdue',
        'Today',
        'Yesterday',
        'Wednesday 14 October',
        'Jammie timetables',
      ]);
      expect(days[1].notices.map((notice) => notice.id), [
        'official:1',
        'announcement:a1',
        'official:2',
      ]);
    });

    test('what was read a moment ago keeps its place', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      final fresh = {
        for (final notice in desk.feed.all)
          if (notice.unread) notice.id,
      };
      List<String> order() => [
        for (final day in noticeDays(
          desk.feed.all,
          uctTime(noticesNow),
          fresh: (notice) => fresh.contains(notice.id),
        ))
          for (final notice in day.notices) notice.id,
      ];

      final before = order();
      await desk.feed.markAllRead(desk.feed.all);
      expect(desk.feed.summary.unread, 0);
      expect(order(), before);
    });

    test('days are campus days', () {
      // 23:30 on Monday in Cape Town is still Monday, and 00:30 is Tuesday.
      final now = uctTime(noticesNow);
      expect(noticeDay(DateTime.utc(2026, 10, 19, 21, 30), now), 'Yesterday');
      expect(noticeDay(DateTime.utc(2026, 10, 19, 22, 30), now), 'Today');
      expect(noticeDay(null, now), 'No date');
    });
  });

  group('the summary', () {
    test('counts per source and leads with what cannot wait', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      final summary = desk.feed.summary;

      expect(summary.unread, 5);
      expect(summary.bySource, {NoticeSource.uct: 2, NoticeSource.amathuba: 3});
      expect(summary.lead?.id, 'overdue:late');
      expect(summary.urgent, isTrue);
      expect(summary.spoken, 'Notices, 5 new');
    });

    test('silence is never "nothing new"', () async {
      final desk = await NoticesDesk.open(
        before: (portal, amathuba) {
          portal.failing = true;
          amathuba
            ..updatesFail = true
            ..workFails = true;
        },
      );
      await desk.feed.refresh();

      expect(desk.feed.stateOf(NoticeSource.uct), NoticeSourceState.silent);
      expect(
        desk.feed.stateOf(NoticeSource.amathuba),
        NoticeSourceState.silent,
      );
      expect(
        desk.feed.summary.spoken,
        'Notices, those from UCT and Amathuba didn’t load',
      );
    });

    test('one answer from Amathuba shows although the other failed', () async {
      final desk = await NoticesDesk.open(
        before: (_, amathuba) => amathuba.updatesFail = true,
      );
      await desk.feed.refresh();

      expect(desk.feed.find('overdue:late'), isNotNull);
      expect(desk.feed.summary.silent, {NoticeSource.amathuba});
    });

    test('a failed refresh keeps what was read before', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      desk.portal.failing = true;
      await desk.feed.refresh(force: true);

      expect(desk.feed.find('official:1'), isNotNull);
      expect(desk.feed.checkedAt(NoticeSource.uct), noticesNow);
      expect(desk.feed.summary.silent, {NoticeSource.uct});
      expect(desk.feed.trouble(NoticeSource.uct), desk.portal.failure);
    });

    test('an answer that something else has replaced is no failure', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      desk.portal
        ..failing = true
        ..failure = const PortalException.of(Trouble.superseded);
      await desk.feed.refresh(force: true);

      expect(desk.feed.summary.silent, isEmpty);
      expect(desk.feed.trouble(NoticeSource.uct), isNull);
      expect(desk.feed.refreshing, isFalse);
    });

    test('who was silent is asked again once there is a connection', () async {
      Future<void> read(Future<void> Function() read) =>
          readAgain(read, stopped: () => false).catchError((_) {});
      Future<void> fails() async => throw ClientException('No way through');

      final desk = await NoticesDesk.open(connected: false);
      desk.portal.failing = true;
      await desk.feed.refresh(force: true);
      await read(fails);
      addTearDown(() => read(() async {}));

      desk.portal.failing = false;
      final before = desk.portal.reads;
      await read(() async {});
      await pumpEventQueue();
      expect(desk.portal.reads, before + 1);
      expect(desk.feed.summary.silent, isEmpty);

      // With everything there, a new connection is no reason to ask.
      await read(fails);
      await read(() async {});
      await pumpEventQueue();
      expect(desk.portal.reads, before + 1);
    });
  });

  group('read state', () {
    test('UCT keeps its own, the phone keeps the rest', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      for (final id in ['official:1', 'announcement:a1', 'overdue:late']) {
        await desk.feed.markRead(find(desk, id));
        expect(find(desk, id).unread, isFalse, reason: id);
      }

      expect(desk.portal.inbox.first['read'], 'Y');
      final saved = await SharedPreferences.getInstance();
      expect(saved.getString('notices.overdueSeen.v2.77'), contains('late'));
      expect(saved.getString('amathuba.updatesSeen.v2.77'), contains('a1'));
    });

    test('marking all counts what UCT refused', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      desk.portal.refused.add('3');

      expect(await desk.feed.markAllRead(desk.feed.all), 1);
      expect(desk.feed.all.where((notice) => notice.unread).map((n) => n.id), [
        'official:3',
      ]);
    });

    test('a notice UCT did not record stays unread', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      desk.portal.refused.add('1');

      await expectLater(
        desk.feed.markRead(find(desk, 'official:1')),
        throwsException,
      );
      expect(find(desk, 'official:1').unread, isTrue);
    });

    test('a timetable is news only when its words change', () async {
      final desk = await NoticesDesk.open(connected: false, inbox: []);
      await desk.feed.refresh();
      expect(desk.feed.summary.unread, 0);

      desk.store.routes = [routeFixture('1', 'Claremont', 'NO SERVICE TODAY')];
      await desk.feed.refresh();
      final notice = desk.feed.all.single;
      expect(notice.unread, isTrue);
      expect(notice.date, noticesNow);

      await desk.feed.markRead(notice);
      expect(desk.feed.summary.unread, 0);
    });
  });

  test('an older answer does not undo a newer one', () async {
    final desk = await NoticesDesk.open(connected: false);
    await desk.feed.refresh();
    final hold = desk.portal.hold = Completer<void>();
    final older = desk.feed.refresh(force: true);
    desk.portal.hold = null;
    await desk.feed.markRead(find(desk, 'official:1'));
    expect(find(desk, 'official:1').unread, isFalse);

    hold.complete();
    await older;
    expect(find(desk, 'official:1').unread, isFalse);
  });

  group('accounts', () {
    test('nothing outlives the session it came from', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      desk.portal.sessionEnds();

      expect(desk.feed.find('official:1'), isNull);
      expect(desk.feed.stateOf(NoticeSource.uct), NoticeSourceState.ended);
    });

    test('an answer for the previous student is dropped', () async {
      final desk = await NoticesDesk.open(connected: false);
      await desk.feed.refresh();
      final hold = desk.portal.hold = Completer<void>();
      unawaited(desk.feed.refresh(force: true));
      desk.portal.signsIn(
        inbox: [alertFixture('b', 'For somebody else', '20T06:00:00')],
      );
      hold.complete();
      await desk.feed.refresh(force: true);

      expect(desk.feed.find('official:1'), isNull);
      expect(desk.feed.find('official:b'), isNotNull);
    });

    test('a new session is asked for while the last one still is', () async {
      final desk = await NoticesDesk.open(connected: false);
      final hold = desk.portal.hold = Completer<void>();
      unawaited(desk.feed.refresh(force: true));
      desk.portal
        ..hold = null
        ..signsIn(inbox: [alertFixture('b', 'Somebody else', '20T06:00:00')]);
      await pumpEventQueue();
      expect(desk.feed.find('official:b'), isNotNull);
      expect(desk.feed.stateOf(NoticeSource.uct), NoticeSourceState.ready);

      hold.complete();
      await pumpEventQueue();
      expect(desk.feed.find('official:1'), isNull);
      expect(desk.feed.refreshing, isFalse);
    });

    test('Amathuba connected again meanwhile is asked by itself', () async {
      final desk = await NoticesDesk.open(settled: false);
      final hold = desk.amathuba.hold = Completer<void>();
      final first = desk.feed.refresh(force: true);
      await pumpEventQueue();
      expect(desk.amathuba.requests, greaterThan(0));

      final client = desk.feed.amathuba;
      await client.disconnect();
      FlutterSecureStorage.setMockInitialValues({
        'amathuba.mobile.oauth.v1': jsonEncode({
          'access': 'next-access',
          'refresh': 'next-refresh',
          'expires': '2099-01-01T00:00:00Z',
        }),
      });
      await client.restore();
      expect(client.connected, isTrue);
      desk.amathuba.hold = null;
      hold.complete();
      await first;
      await pumpEventQueue();

      expect(desk.feed.refreshing, isFalse);
      expect(desk.feed.stateOf(NoticeSource.amathuba), NoticeSourceState.ready);
      expect(desk.feed.find('announcement:a1'), isNotNull);
    });

    test('signing out empties everything before it waits', () async {
      final desk = await NoticesDesk.open();
      await desk.feed.refresh();
      desk.calls.clear();
      final done = desk.feed.signedOut();

      expect(desk.feed.all.map((notice) => notice.source).toSet(), {
        NoticeSource.jammie,
      });
      expect(desk.calls.single.method, 'setAlertNotifications');
      expect((desk.calls.single.arguments as Map)['enabled'], isFalse);

      await done;
      final saved = await SharedPreferences.getInstance();
      expect(saved.getKeys().where((key) => key.contains('Seen.v2')), isEmpty);
    });

    test('no signal at the start is not an ended session', () async {
      final desk = await NoticesDesk.open(
        signedIn: false,
        connected: false,
        before: (portal, _) => portal.unconfirmed = true,
      );
      expect(desk.feed.stateOf(NoticeSource.uct), NoticeSourceState.silent);
      expect(desk.feed.summary.spoken, 'Notices, those from UCT didn’t load');

      // Asking again asks UCT about the session first.
      final before = desk.portal.restores;
      await desk.feed.refresh(force: true);
      expect(desk.portal.restores, greaterThan(before));
      expect(desk.portal.reads, 0);

      desk.portal.signsIn();
      await desk.feed.refresh();
      expect(desk.feed.find('official:1'), isNotNull);
      expect(desk.feed.summary.silent, isEmpty);
    });

    test('a visitor sees only what is public', () async {
      final desk = await NoticesDesk.open(signedIn: false, connected: false);
      await desk.feed.refresh();

      expect(desk.portal.reads, 0);
      expect(desk.amathuba.requests, 0);
      expect(desk.feed.all.single.source, NoticeSource.jammie);
      expect(desk.feed.stateOf(NoticeSource.uct), NoticeSourceState.signedOut);
    });
  });

  test('the background check hears what the app has read', () async {
    final desk = await NoticesDesk.open(connected: false);
    await desk.feed.refresh();

    final call = desk.calls.lastWhere((c) => c.method == 'alertInboxRead');
    expect(call.arguments, {
      'owner': '1234567',
      'codes': ['1', '2', '3', '4', '5'],
    });
  });

  test('Amathuba is not asked every minute', () async {
    final desk = await NoticesDesk.open();
    await desk.feed.refresh();
    final before = desk.amathuba.requests;
    await desk.feed.refresh();
    expect(desk.amathuba.requests, before);
    await desk.feed.refresh(force: true);
    expect(desk.amathuba.requests, greaterThan(before));
  });
}
