import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/updates_seen.dart';
import 'package:ridge/features/notices/notices_feed.dart';
import 'package:ridge/features/student/alert_watch.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'amathuba_fixtures.dart';

/// Tuesday 20 October 2026, 10:18 on campus. Everything here is made up.
final noticesNow = DateTime.utc(2026, 10, 20, 8, 18);

Map<String, dynamic> alertFixture(
  String code,
  String title,
  String at, {
  String message = '',
  bool read = false,
}) => {
  'code': code,
  'title': title,
  'message': message,
  'dt': '2026-10-${at}Z',
  'read': read ? 'Y' : 'N',
};

List<Map<String, dynamic>> inboxFixture() => [
  alertFixture(
    '1',
    'Water interruption on Upper Campus on Thursday',
    '20T06:12:00',
    message:
        '<p>Maintenance teams will close the main supply between 07:00 and 11:00. Residences on Lower Campus are not affected.</p>'
        '\n\n<p>See <a href="https://example.test/water">which buildings close</a>.</p>',
  ),
  alertFixture(
    '2',
    'Eduroam maintenance tonight',
    '20T05:45:00',
    message: 'Wi-Fi in the libraries and residences will drop for a few minutes at a time.',
    read: true,
  ),
  alertFixture(
    '3',
    'Your student card is ready for collection',
    '19T13:30:00',
    message: 'Collect it from the Access Control office in Meulenhof, Middle Campus. Bring proof of identity.',
  ),
  alertFixture(
    '4',
    'Exam venue change: STA2004F',
    '19T09:05:00',
    message:
        'The paper on Thursday moves to Jameson Hall. Seating is at the door.',
    read: true,
  ),
  alertFixture(
    '5',
    'Libraries stay open until midnight during exams',
    '14T06:00:00',
    message: 'The Jagger Reading Room opens until midnight on weekdays.',
    read: true,
  ),
];

/// As long and as uneven as UCT's own, in the markup its editor leaves.
final longNotice = alertFixture(
  'long',
  'Fee clearance and pre-registration for 2027',
  '20T07:20:00',
  message:
      '<div><p>Fee clearance and pre-registration for 2027</p>'
      '<p>Dear students</p><p>&nbsp;</p>'
      '<p>Returning students can pre-register from Monday 26 October. Your '
      'account must show no debt from 2026 before you can choose your courses '
      '(see <a href="https://www.uct.ac.za/students/fees-example">how to read '
      'your fee statement</a>).</p>'
      '<p><strong>When and where</strong></p>'
      '<p>Date: Monday 26 October to Friday 6 November<br>'
      'Time: 08:30 to 16:00<br>Venue: Kramer Law Building, Level 3, Middle '
      'Campus<br>Phone: 021 650 0000</p>'
      '<p><strong>What to bring</strong></p>'
      '<ul><li>Your student card</li><li>Proof of payment, if you paid in the '
      'last five working days</li><li>Your curriculum advice form, signed by '
      'your faculty</li></ul>'
      '<p><strong>If you owe fees</strong></p>'
      '<ol><li>Log in to PeopleSoft and check the amount.</li>'
      '<li>Pay with your student number as the reference.</li>'
      '<li>Send the proof to fees@example.ac.za or call 021 650 0001.</li></ol>'
      '<p>Late registration costs R2 250 and closes on 13 November.</p>'
      '<p><a href="https://www.uct.ac.za/files/advice-form-2027.pdf">Curriculum '
      'advice form</a></p>'
      '<p>Kind regards<br>Student Fees Office</p></div>',
);

class NoticesPortal extends StudentPortal {
  NoticesPortal({bool signedIn = true, List<Map<String, dynamic>>? inbox})
    : inbox = inbox ?? inboxFixture(),
      super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
        cookieClearer: () async {},
      ) {
    if (signedIn) _signIn();
  }

  List<Map<String, dynamic>> inbox;
  bool failing = false;
  PortalException failure = const PortalException.of(Trouble.noAnswer);
  int reads = 0;
  int restores = 0;

  /// Codes UCT refuses to change.
  final refused = <String>{};
  Completer<void>? hold;
  int _sessions = 0;

  /// Signed in here before, and UCT has not answered since Ridge started.
  bool unconfirmed = false;
  bool _ended = false;

  @override
  StudentSession get session => authenticated
      ? StudentSession.active
      : _ended
      ? StudentSession.ended
      : unconfirmed
      ? StudentSession.unconfirmed
      : StudentSession.visitor;

  @override
  bool get offline => session == StudentSession.unconfirmed;

  void _signIn() {
    unconfirmed = _ended = false;
    authenticated = true;
    personId = '1234567';
    displayName = 'Thandi Example';
  }

  @override
  int get generation => super.generation + _sessions;

  void sessionEnds() {
    authenticated = false;
    personId = null;
    _ended = true;
    _sessions++;
    notifyListeners();
  }

  void signsIn({List<Map<String, dynamic>>? inbox}) {
    this.inbox = inbox ?? this.inbox;
    _signIn();
    _sessions++;
    notifyListeners();
  }

  @override
  Future<bool> restore() async {
    restores++;
    return authenticated;
  }

  @override
  Future<List<CampusAlert>> alerts() async {
    reads++;
    // As UCT had it when it was asked.
    final answer = parseAlerts({'alerts': inbox});
    await hold?.future;
    if (failing) throw failure;
    return answer;
  }

  @override
  Future<void> markAlertRead(String code) async {
    if (refused.contains(code)) throw const PortalException('Refused.');
    for (final alert in inbox) {
      if (alert['code'] == code) alert['read'] = 'Y';
    }
  }

  @override
  Future<void> deleteAlert(String code) async {
    if (refused.contains(code)) throw const PortalException('Refused.');
    inbox = [
      for (final alert in inbox)
        if (alert['code'] != code) alert,
    ];
  }
}

final _csc = {
  'id': graphId(1),
  'name': 'CSC2002S 2026 | Computer Science 2002',
};
final _sta = {'id': graphId(2), 'name': 'STA2004F 2026 | Statistical Theory'};

final updatesFixture = [
  {
    'id': 'a1',
    'message': 'Practical test moves to the Scilab on Friday at 14:00',
    'date': '2026-10-20T06:40:00Z',
    'organization': _csc,
    'announcementId': 'a1',
  },
  {
    'id': 'g1',
    'message': 'Class test 2',
    'date': '2026-10-19T12:10:00Z',
    'organization': _sta,
    'gradeId': 'g1',
  },
  {
    'id': 'c1',
    'message': 'New content: Lagrange multipliers',
    'date': '2026-10-19T11:00:00Z',
    'organization': _sta,
  },
  {
    'id': 'a2',
    'message': 'Tutorial groups for the second half of the semester',
    'date': '2026-10-14T08:00:00Z',
    'organization': _sta,
    'announcementId': 'a2',
  },
];

Map<String, dynamic> workFixture(
  String id,
  String title,
  String due, {
  bool done = false,
}) => {
  'id': id,
  'completed': done,
  'dueDate': due,
  'source': {
    'name': title,
    'url': 'https://amathuba.uct.ac.za/d2l/activity/$id',
    'organization': _sta,
  },
};

final activitiesFixture = [
  workFixture('late', 'Tutorial 6 write-up', '2026-10-19T21:59:00Z'),
  workFixture(
    'done',
    'Tutorial 5 write-up',
    '2026-10-18T21:59:00Z',
    done: true,
  ),
  workFixture('old', 'Tutorial 2 write-up', '2026-10-09T21:59:00Z'),
  workFixture('next', 'Practical 5', '2026-10-23T21:59:00Z'),
];

/// Which of Amathuba's two answers fail.
class AmathubaScript {
  bool updatesFail = false;
  bool workFails = false;
  int requests = 0;
  Completer<void>? hold;
}

Future<AmathubaClient> amathubaFixture(AmathubaScript script) =>
    learningClient((request) async {
      if (request.url.path.endsWith('/users/whoami')) {
        return learningResponse({'Identifier': '77'});
      }
      if (request.url.path != '/graphql') return learningResponse([]);
      script.requests++;
      await script.hold?.future;
      final operation = (jsonDecode(request.body) as Map)['operationName'];
      switch (operation) {
        case 'UpdateAlertsPage' when script.updatesFail:
        case 'ActivitiesSnapshot' when script.workFails:
          return http.Response('', 503);
      }
      return learningResponse({
        'data': switch (operation) {
          'UpdateAlertsPage' => {
            'updateAlertsPage': {'alerts': updatesFixture, 'next': null},
          },
          'ActivitiesSnapshot' => {
            'previous': <Object>[],
            'recent': activitiesFixture.take(3).toList(),
            'upcoming': activitiesFixture.skip(3).toList(),
          },
          'Announcement' => {
            'announcement': {
              'title': updatesFixture.first['message'],
              'bodyHtml': '<p>Please be seated by 13:50.</p>',
            },
          },
          _ => <String, dynamic>{},
        },
      });
    });

ShuttleRoute routeFixture(String number, String name, String notice) =>
    ShuttleRoute(
      id: number,
      number: number,
      name: name,
      notice: notice,
      sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
      checkedAt: DateTime.utc(2026, 10, 20, 7),
      tabs: [
        Timetable(
          label: 'Mon - Fri',
          gid: '0',
          rows: [
            ['UC SOUTH', 'CLAREMONT'],
            ['07:30', '07:45'],
          ],
        ),
      ],
    );

final routesFixture = [
  routeFixture('1', 'Claremont', _exams),
  routeFixture('9A', 'Obs Square', _exams),
  routeFixture('9B', 'Clarinus', _exams),
  routeFixture('4', 'Forest Hill', ''),
];
const _exams = 'EXAM TIMETABLE: 19 OCTOBER - 20 NOVEMBER 2026';

/// Every service behind the inbox, and the inbox itself.
class NoticesDesk {
  NoticesDesk._(this.store, this.portal, this.amathuba, this.calls, this.clock);

  final CampusStore store;
  final NoticesPortal portal;
  final AmathubaScript amathuba;
  final CampusClock clock;

  /// What the app told the background check.
  final List<MethodCall> calls;

  NoticesFeed get feed => store.notices;

  static Future<NoticesDesk> open({
    bool signedIn = true,
    bool connected = true,
    bool jammie = true,
    bool settled = true,
    List<Map<String, dynamic>>? inbox,
    Map<String, Object>? watch,
    Map<String, Object> saved = const {},
    void Function(NoticesPortal portal, AmathubaScript amathuba)? before,
  }) async {
    SharedPreferences.setMockInitialValues({
      // The last visit was on Sunday.
      'amathuba.updatesSeen.v2.77': jsonEncode({
        'since': '2026-10-18T10:00:00Z',
        'opened': <String>[],
      }),
      ...saved,
    });
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AlertWatch.channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'alertNotificationStatus' => watch,
            'setAlertNotifications' => true,
            _ => null,
          };
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AlertWatch.channel, null),
    );

    final script = AmathubaScript();
    final portal = NoticesPortal(signedIn: signedIn, inbox: inbox);
    before?.call(portal, script);
    final client = await amathubaFixture(script);
    if (!connected) await client.disconnect();
    script.requests = 0;
    final preferences = await SharedPreferences.getInstance();
    final work = CourseworkFeed();
    final account = AmathubaAccount();
    final seen = UpdatesSeen(account: account);
    CampusStore? opened;
    final feed = NoticesFeed(
      portal: portal,
      preferences: preferences,
      amathuba: client,
      coursework: work,
      account: account,
      updatesSeen: seen,
      routes: () => opened?.routes ?? const [],
      savedRoutes: () => opened?.favorites ?? const {},
      now: () => noticesNow,
    );
    final store = opened = CampusStore(
      preferences,
      client: MockClient((_) async => http.Response('', 503)),
      portal: portal,
      secondarySignOut: () async {},
      notices: feed,
    )..routes = jammie ? routesFixture : [];
    final clock = CampusClock()..value = uctTime(noticesNow);
    addTearDown(() {
      store.dispose();
      clock.dispose();
    });
    // The first look, which the feed takes by itself.
    if (settled) await feed.refresh();
    return NoticesDesk._(store, portal, script, calls, clock);
  }
}
