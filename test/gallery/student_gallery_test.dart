import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/student/alert_detail_page.dart';
import 'package:ridge/features/student/alert_notification_settings.dart';
import 'package:ridge/features/student/student_login_page.dart';
import 'package:ridge/features/student/student_service_page.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery.dart';

const _courses = {
  '2026': [
    ('CSC2042S', 'Machine learning', '78', '', ''),
    (
      'CSC2002S',
      'Parallel programming and computer architecture',
      '71',
      '',
      '',
    ),
    ('STA2004F', 'Statistical theory and inference', '66', '', ''),
    ('INF2011S', 'Systems design and development', '83', '', ''),
    ('MAM2000W', 'Mathematics 2', '', '61', ''),
    ('PHI1010S', 'Ethics', '', '', ''),
  ],
  '2025': [
    ('CSC1015F', 'Computer science 1015', '88', '', ''),
    ('CSC1016S', 'Computer science 1016', '81', '', ''),
    ('MAM1000W', 'Mathematics 1', '69', '64', ''),
    ('STA1000S', 'Introductory statistics', '74', '', ''),
    ('ECO1010F', 'Microeconomics', '58', '', ''),
    ('PHI1024F', 'Introduction to philosophy', '72', '', ''),
    ('DOH1002F', 'Language in the humanities', 'PA', '', 'Credit granted'),
  ],
  '2024': [('CSC1010H', 'Computer science extended', '75', '', '')],
};

const manyAccounts = [
  {'BUSINESS_UNIT': 'Tuition', 'EMPLID': '1234567', 'EXP6_3': '48215.50'},
  {
    'BUSINESS_UNIT': 'Residence and meals',
    'EMPLID': '1234567',
    'EXP6_3': '-1200',
  },
  {'BUSINESS_UNIT': 'Libraries', 'EMPLID': '1234567', 'EXP6_3': ''},
];

class GalleryPortal extends StudentPortal {
  GalleryPortal({bool signedIn = true, this.feeRows = _oneFee})
    : super(cookieReader: () async => '', cookieClearer: () async {}) {
    authenticated = signedIn;
    displayName = signedIn ? 'Thandi Example' : null;
    unreadAlerts = signedIn ? 2 : null;
  }

  static const _oneFee = [
    {'BUSINESS_UNIT': 'UCT01', 'EMPLID': '1234567', 'EXP6_3': '48215.5'},
  ];

  List<Map<String, String>> feeRows;
  PortalException? failure;
  Completer<void>? hold;
  List<Map<String, dynamic>> notices = _notices();

  int _ended = 0;

  @override
  int get generation => super.generation + _ended;

  /// The session when [authenticated] is false.
  StudentSession away = StudentSession.visitor;

  @override
  StudentSession get session => authenticated ? StudentSession.active : away;

  /// UCT stops knowing the session while a page is open.
  void expire() {
    authenticated = false;
    away = StudentSession.ended;
    _ended++;
    notifyListeners();
  }

  /// What UCT says when it is asked again.
  StudentSession? answer;

  Future<void> _answer() async {
    await hold?.future;
    if (failure case final failure?) throw failure;
  }

  @override
  Future<bool> restore() async {
    await hold?.future;
    if (answer case final answer?) {
      if (answer == StudentSession.active) {
        authenticated = true;
        _ended++;
      } else {
        away = answer;
      }
      notifyListeners();
    }
    return authenticated;
  }

  @override
  Future<Map<String, dynamic>> terms() async {
    await _answer();
    return {
      'terms': [
        for (final year in _courses.keys.toList().reversed)
          {'code': year, 'description': year},
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> grades(String term) async {
    await _answer();
    return {
      'grades': [
        for (final (code, title, mark, midterm, details) in _courses[term]!)
          {
            'termCode': term,
            'courseCode': code,
            'courseTitle': title,
            'gradeFinal': mark,
            'gradeMidterm': midterm,
            'additionalDetails': details,
          },
      ],
    };
  }

  @override
  Future<dynamic> fees() async {
    await _answer();
    return {
      'data': {
        'query': {'rows': feeRows},
      },
    };
  }

  @override
  Future<List<CampusAlert>> alerts() async {
    await _answer();
    return parseAlerts({'alerts': notices});
  }

  @override
  Future<void> markAlertRead(String code) async {
    for (final notice in notices) {
      if (notice['code'] == code) notice['read'] = 'Y';
    }
  }

  @override
  Future<void> deleteAlert(String code) async =>
      notices.removeWhere((notice) => notice['code'] == code);

  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    await _answer();
    StudentEvent event(
      int day,
      int hour,
      String code,
      String title,
      String venue, {
      int minutes = 45,
    }) {
      final from = start.add(Duration(days: day, hours: hour));
      return StudentEvent.fromJson({
        'description1': title,
        'courseCode': code,
        'locationDescription': venue,
        'teacherName': 'Dr Example',
        'start': from.toUtc().toIso8601String(),
        'end': from.add(Duration(minutes: minutes)).toUtc().toIso8601String(),
        'locationURL': 'https://example.test/map',
      }, calendar: 'Courses');
    }

    return CalendarFeed(
      events: [
        event(0, 8, 'STA2004F', 'Statistical theory', 'Menzies 10'),
        event(0, 10, 'CSC2042S', 'Machine learning', 'New Science LT'),
        event(1, 9, 'CSC2002S', 'Parallel programming', 'Leslie Social 2A'),
        event(
          1,
          14,
          'INF2011S',
          'Systems design and development workshop',
          'Leslie Commerce computer laboratory 3',
          minutes: 105,
        ),
        event(3, 11, 'MAM2000W', 'Mathematics 2 tutorial', ''),
      ],
      errors: const ['Couldn’t load Tests.'],
      calendars: const ['Courses', 'Tests'],
    );
  }
}

List<Map<String, dynamic>> _notices() {
  String at(int daysAgo, int hour, int minute) {
    final today = uctTime(DateTime.now());
    return DateTime.utc(
      today.year,
      today.month,
      today.day,
      hour - 2,
      minute,
    ).subtract(Duration(days: daysAgo)).toIso8601String();
  }

  return [
    {
      'code': '1',
      'title': 'Jammie service changes from Monday during the exam period',
      'message':
          '<p>Routes 1, 9 and 11 run on the weekend timetable from Monday until the end of exams.</p>'
          '\n\n<p>The last bus from Upper Campus leaves at 22:30. Allow extra time to reach your venue in the mornings.</p>'
          '\n\n<p>See the <a href="https://example.test/shuttle">exam timetable for Jammies</a> and the '
          '<a href="https://example.test/stops">list of stops</a>.</p>',
      'dt': at(0, 9, 12),
      'read': 'N',
    },
    {
      'code': '2',
      'title': 'Eduroam maintenance tonight',
      'message': 'Wi-Fi in the libraries and residences will drop for a few minutes at a time between 23:00 and 01:00.',
      'dt': at(0, 7, 45),
      'read': 'Y',
    },
    {
      'code': '3',
      'title': 'Your student card is ready for collection',
      'message': 'Collect it from the Access Control office in Meulenhof, Middle Campus. Bring proof of identity.',
      'dt': at(1, 15, 30),
      'read': 'N',
    },
    {
      'code': '4',
      'title': 'Exam venue change: STA2004F',
      'message': 'The paper on Thursday moves to Jameson Hall. Seating is posted at the entrance.',
      'dt': at(1, 11, 5),
      'read': 'Y',
    },
    {
      'code': '5',
      'title': 'Libraries stay open until midnight during exams',
      'message': 'The Jagger Reading Room opens until midnight on weekdays.',
      'dt': at(1, 8, 0),
      'read': 'Y',
    },
    {
      'code': '6',
      'title': 'Water restrictions on Upper Campus',
      'message':
          'Some bathrooms in the Leslie Social building are closed today.',
      'dt': at(6, 8, 20),
      'read': 'Y',
    },
  ];
}

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('results', (tester, brightness, look) async {
    final portal = GalleryPortal();
    await pumpGallery(
      tester,
      StudentServicePage(portal: portal, area: StudentArea.results),
      brightness: brightness,
    );
    await shoot(tester, 'results-$look');
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    await shoot(tester, 'results-past-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await shoot(tester, 'results-past-end-$look');
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });

  galleryTest('fees and timetable', (tester, brightness, look) async {
    for (final (name, area, rows) in [
      ('fees', StudentArea.fees, GalleryPortal._oneFee),
      (
        'fees-units',
        StudentArea.fees,
        [
          {
            'BUSINESS_UNIT': 'Tuition',
            'EMPLID': '1234567',
            'EXP6_3': '48215.50',
          },
          {
            'BUSINESS_UNIT': 'Residence and meals',
            'EMPLID': '1234567',
            'EXP6_3': '-1200',
          },
          {'BUSINESS_UNIT': 'Libraries', 'EMPLID': '1234567', 'EXP6_3': ''},
        ],
      ),
      ('timetable', StudentArea.timetable, GalleryPortal._oneFee),
    ]) {
      final portal = GalleryPortal(feeRows: rows);
      await pumpGallery(
        tester,
        StudentServicePage(portal: portal, area: area, onPay: () {}),
        brightness: brightness,
      );
      await shoot(tester, '$name-$look');
      if (area == StudentArea.timetable) {
        await tester.tap(find.text('Parallel programming'));
        await tester.pumpAndSettle();
        await shoot(tester, 'timetable-event-$look');
      }
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    }
  });

  galleryTest('states', (tester, brightness, look) async {
    final loading = GalleryPortal()..hold = Completer();
    for (final area in [StudentArea.results, StudentArea.timetable]) {
      await pumpGallery(
        tester,
        StudentServicePage(portal: loading, area: area),
        brightness: brightness,
        settle: false,
      );
      await shoot(tester, 'state-loading-${area.name}-$look');
      await tester.pumpWidget(const SizedBox());
    }

    final failing = GalleryPortal()
      ..failure = const PortalException.of(Trouble.noAnswer);
    await pumpGallery(
      tester,
      StudentServicePage(portal: failing, area: StudentArea.results),
      brightness: brightness,
    );
    await shoot(tester, 'state-error-$look');
    await tester.pumpWidget(const SizedBox());

    failing.failure = null;
    await pumpGallery(
      tester,
      StudentServicePage(portal: failing, area: StudentArea.results),
      brightness: brightness,
    );
    failing.failure = const PortalException.of(Trouble.offline);
    await tester.tap(find.bySemanticsLabel('Refresh course results'));
    await tester.pumpAndSettle();
    await shoot(tester, 'state-stale-$look');
    await tester.pumpWidget(const SizedBox());

    final guest = GalleryPortal(signedIn: false);
    await pumpGallery(
      tester,
      StudentServicePage(portal: guest, area: StudentArea.fees, onPay: () {}),
      brightness: brightness,
    );
    await shoot(tester, 'state-signed-out-$look');
    await tester.pumpWidget(const SizedBox());
    for (final portal in [loading, failing, guest]) {
      portal.dispose();
    }
  });

  galleryTest('sign-in and notifications', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      SignInFrame(
        host: 'login.microsoftonline.com',
        progress: 100,
        onReload: () {},
        child: const ColoredBox(color: Colors.white),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'login-$look');
    await pumpGallery(
      tester,
      SignInFrame(
        progress: 20,
        error: 'Check your connection, then try again.',
        onReload: () {},
        child: const ColoredBox(color: Colors.white),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'login-error-$look');

    final portal = GalleryPortal();
    await pumpGallery(
      tester,
      RidgePage(
        title: 'Notifications',
        children: [AlertNotificationSettings(portal: portal)],
      ),
      brightness: brightness,
    );
    await shoot(tester, 'notification-setting-$look');
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });

  group('on every screen', () {
    late GalleryPortal portal;
    setUp(() => portal = GalleryPortal());
    tearDown(() => portal.dispose());
    Widget page(StudentArea area) =>
        StudentServicePage(portal: portal, area: area, onPay: () {});

    galleryDeviceTest('results', () => page(StudentArea.results));
    galleryDeviceTest('timetable', () => page(StudentArea.timetable));
    galleryDeviceTest('fees', () => page(StudentArea.fees));
    galleryDeviceTest('signed-out', () {
      portal.authenticated = false;
      return page(StudentArea.results);
    });
    galleryDeviceTest('no-answer', () {
      portal
        ..authenticated = false
        ..away = StudentSession.unconfirmed;
      return page(StudentArea.results);
    });
    galleryDeviceTest(
      'ended',
      () => page(StudentArea.results),
      visit: (tester, _) async {
        portal.expire();
        await tester.pumpAndSettle();
        expect(find.text('Sign in again'), findsOneWidget);
      },
    );
    galleryDeviceTest('fees-units', () {
      portal.feeRows = manyAccounts;
      return page(StudentArea.fees);
    });
    galleryDeviceTest(
      'notice',
      () => AlertDetailPage(
        alert: parseAlerts({'alerts': _notices()}).first,
        portal: portal,
      ),
    );
    galleryDeviceTest(
      'login',
      () => SignInFrame(
        host: 'login.microsoftonline.com',
        progress: 100,
        onReload: () {},
        child: const _FormStandIn(),
      ),
      visit: (tester, device) async {
        final keyboard = switch (device) {
          'small' => 230.0,
          'phone-side' => 200.0,
          _ => 0.0,
        };
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
        await tester.pumpAndSettle();
      },
    );
    galleryDeviceTest(
      'login-error',
      () => SignInFrame(
        progress: 20,
        error: 'Check your connection, then try again.',
        onReload: () {},
        child: const _FormStandIn(),
      ),
    );

    testWidgets('years stand beside the chosen one on a tablet', (
      tester,
    ) async {
      await pumpGallery(
        tester,
        page(StudentArea.results),
        size: const Size(1280, 800),
      );
      await tester.tap(find.text('2025'));
      await tester.pumpAndSettle();
      expect(find.text('Microeconomics'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Microeconomics')).dx,
        greaterThan(tester.getTopRight(find.text('2025')).dx),
      );
      tester.view.physicalSize = phone * 2;
      await tester.pumpAndSettle();
      expect(find.text('Microeconomics'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugDisableShadows = true;
    });

    testWidgets('the balance stays in view beside the ledger', (tester) async {
      await pumpGallery(
        tester,
        page(StudentArea.fees),
        size: const Size(892, 412),
      );
      final balance = find.textContaining('215.50');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.getRect(balance).top, greaterThan(60));
      expect(tester.getRect(balance).bottom, lessThan(412));
      await tester.pumpWidget(const SizedBox());
      debugDisableShadows = true;
    });
  });
}

/// Roughly what a sign-in form needs, in place of the web view.
class _FormStandIn extends StatelessWidget {
  const _FormStandIn();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        for (final height in const [22.0, 40.0, 40.0])
          Container(
            height: height,
            margin: const EdgeInsets.only(bottom: 16),
            color: const Color(0xFFE6E6E6),
          ),
      ],
    ),
  );
}
