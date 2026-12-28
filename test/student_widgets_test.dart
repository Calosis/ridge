import 'dart:convert';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/student/alert_detail_page.dart';
import 'package:ridge/features/student/fees_view.dart';
import 'package:ridge/features/student/student_service_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'gallery/student_gallery_test.dart' show GalleryPortal;

StudentPortal fakePortal() => StudentPortal(
  cookieReader: () async => 'session=test',
  cookieClearer: () async {},
  client: MockClient((r) async {
    dynamic value;
    switch (r.url.path) {
      case '/campusm/sso/state':
        value = {
          'personID': 123,
          'profileID': '13307',
          'authUserInfo': {'profileGroupId': '11769'},
        };
      case '/cmrest/productIntegration/283/grades/getTerms':
        value = {
          'terms': [
            {'code': '2025', 'description': '2025'},
            {'code': '2026', 'description': '2026'},
          ],
        };
      case '/cmrest/productIntegration/283/grades/getGrades':
        final previous = r.url.queryParameters['termId'] == '2025';
        value = {
          'grades': [
            {
              'termCode': previous ? '2025' : '2026',
              'courseCode': 'TST1000F',
              'courseTitle': previous ? 'Previous course' : 'Example course',
              'gradeFinal': '75',
              'additionalDetails': 'Published',
            },
          ],
        };
      case '/campusm/startupmep/13307':
        value = {
          'aekToolbars': [
            {
              'code': 'AEK71132',
              'items': [
                {'webUIMDCode': 'fee'},
              ],
            },
          ],
          'webUIComponents': [
            {'menuRefCode': 'fee', 'path': '/c/fee'},
          ],
        };
      case '/c/fee':
        if (r.method == 'GET') {
          return http.Response('<body data-location="/c/fee"></body>', 200);
        }
        value = null;
      case '/campusm/sso/calendars/CAL':
        value = {
          'calendars': [
            {'calType': 'courses', 'desc': 'Courses'},
          ],
        };
      case '/campusm/sso/cal2/courses':
        final start = DateTime.parse(r.url.queryParameters['start']!)
            .add(const Duration(hours: 9));
        value = {
          'events': [
            {
              'description1': 'Example lecture',
              'start': start.toIso8601String(),
              'end': start.add(const Duration(hours: 1)).toIso8601String(),
              'locationDescription': 'Example venue',
            },
          ],
        };
      case '/campusm/alerts/13307':
        value = {
          'alerts': [
            {
              'code': 'a1',
              'note': 'Example alert',
              'dt': '2026-11-11T11:27:00+02:00',
              'message': 'Example private message',
              'read': 'Y',
            },
          ],
        };
      default:
        return http.Response('', 200);
    }
    return http.Response(
      jsonEncode(value),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

Future<StudentPortal> restorePortal(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final portal = fakePortal();
      await portal.restore();
      return portal;
    }))!;

Future<StudentPortal> open(WidgetTester tester, StudentArea area) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  final portal = await restorePortal(tester);
  await tester.pumpWidget(
    MaterialApp(
      home: StudentServicePage(portal: portal, area: area, onPay: () {}),
    ),
  );
  await tester.pumpAndSettle();
  return portal;
}

/// The word beside the big number over the mountains.
Finder _average() => find.textContaining('Average', findRichText: true);

void main() {
  test('Fee amounts keep what UCT sent and never invent a zero', () {
    expect(feeAmount('48215.5'), 'R\u00a048\u00a0215.50');
    expect(feeAmount('1,234,567.89'), 'R\u00a01\u00a0234\u00a0567.89');
    expect(feeAmount('-1200'), '−R\u00a01\u00a0200.00');
    expect(feeAmount('0'), 'R\u00a00.00');
    expect(feeAmount('  '), isNull);
    expect(feeAmount('see office'), 'R\u00a0see office');
  });
  testWidgets(
    'A signed-out reader is asked to sign in, not shown an empty page',
    (tester) async {
      final portal = await open(tester, StudentArea.results);
      expect(find.text('Example course'), findsOneWidget);
      await tester.runAsync(portal.signOut);
      await tester.pumpAndSettle();
      expect(find.text('Example course'), findsNothing);
      // The student did this, so nothing says that UCT ended it.
      expect(find.text('Sign in with UCT'), findsOneWidget);
      expect(find.text('Your UCT sign-in ended'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    },
  );
  for (final (id, label) in [
    ('1234567', 'PeopleSoft ID'),
    ('XMPTHA001', 'Student number'),
    ('12345678', 'PeopleSoft ID'),
    ('A-17', 'Account number'),
  ]) {
    testWidgets('Fees call $id a ${label.toLowerCase()}', (tester) async {
      final portal = GalleryPortal(
        feeRows: [
          {'BUSINESS_UNIT': 'UCT01', 'EMPLID': id, 'EXP6_3': '10'},
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: StudentServicePage(
            portal: portal,
            area: StudentArea.fees,
            onPay: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(id), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    });
  }
  testWidgets('A session that UCT ends takes the results off the screen', (
    tester,
  ) async {
    final portal = GalleryPortal();
    await tester.pumpWidget(
      MaterialApp(
        home: StudentServicePage(portal: portal, area: StudentArea.results),
      ),
    );
    await tester.pumpAndSettle();
    expect(_average(), findsOneWidget);
    // One notification, unlike signing out.
    portal.expire();
    await tester.pumpAndSettle();
    expect(_average(), findsNothing);
    expect(find.text('Your UCT sign-in ended'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
  for (final answer in [StudentSession.active, StudentSession.ended]) {
    testWidgets('No signal at the start, then UCT says ${answer.name}', (
      tester,
    ) async {
      final portal = GalleryPortal(signedIn: false)
        ..away = StudentSession.unconfirmed;
      await tester.pumpWidget(
        MaterialApp(
          home: StudentServicePage(portal: portal, area: StudentArea.results),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t load your course results'), findsOneWidget);
      expect(find.textContaining('Sign in'), findsNothing);

      portal.answer = answer;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t load your course results'), findsNothing);
      final active = answer == StudentSession.active;
      expect(_average(), active ? findsOneWidget : findsNothing);
      expect(
        find.text('Your UCT sign-in ended'),
        active ? findsNothing : findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    });
  }
  testWidgets('No signal keeps the results and never asks to sign in', (
    tester,
  ) async {
    final portal = GalleryPortal();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: StudentServicePage(portal: portal, area: StudentArea.results),
      ),
    );
    await tester.pumpAndSettle();
    portal.failure = const PortalException.of(Trouble.offline);
    await tester.tap(find.bySemanticsLabel('Refresh course results'));
    await tester.pumpAndSettle();
    expect(_average(), findsOneWidget);
    expect(
      find.text('Not updated. Ridge can’t reach UCT right now.'),
      findsOneWidget,
    );
    expect(find.text('Your UCT sign-in ended'), findsNothing);
    expect(find.text('Sign in again'), findsNothing);
    await tester.scrollUntilVisible(
      find.textContaining('Updated '),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
  testWidgets('Results render course records and term selection on a phone', (
    tester,
  ) async {
    final portal = await open(tester, StudentArea.results);
    expect(find.text('Example course'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Example course.*Final grade: 75')),
      findsOneWidget,
    );
    // An average is labelled as one, and its class is never a verdict.
    expect(_average(), findsOneWidget);
    expect(find.text('First-class range'), findsOneWidget);
    expect(find.text('Previous course'), findsNothing);
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('Previous course'), findsOneWidget);
    expect(find.text('Example course'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
  testWidgets(
    'Missing fee records remain an empty state rather than zero balance',
    (tester) async {
      final portal = await open(tester, StudentArea.fees);
      expect(find.text('No fee account to show'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^R\s*0')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    },
  );
  testWidgets('Timetable renders a configured event with week controls', (
    tester,
  ) async {
    final portal = await open(tester, StudentArea.timetable);
    expect(find.text('Example lecture'), findsOneWidget);
    // The whole text: "Updated 10:00" says a time as well.
    expect(find.text('09:00\n10:00'), findsOneWidget);
    expect(find.byTooltip('Next week'), findsOneWidget);
    await tester.tap(find.byTooltip('Next week'));
    await tester.pumpAndSettle();
    expect(find.text('Example lecture'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
  testWidgets(
    'An alert from a prior session stays hidden after reauthentication',
    (tester) async {
      final portal = await restorePortal(tester);
      final alert = CampusAlert.fromJson({
        'code': 'a1',
        'title': 'Example alert',
        'message': 'Example private message',
        'read': 'Y',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: AlertDetailPage(alert: alert, portal: portal),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Example private message'), findsOneWidget);
      await tester.runAsync(portal.signOut);
      await tester.pumpAndSettle();
      expect(find.text('Example private message'), findsNothing);
      await tester.runAsync(portal.restore);
      await tester.pumpAndSettle();
      expect(find.text('Example private message'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    },
  );
}
