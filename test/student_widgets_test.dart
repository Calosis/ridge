import 'dart:convert';

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/student/student_service_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
      home: StudentServicePage(portal: portal, area: area),
    ),
  );
  await tester.pumpAndSettle();
  return portal;
}

void main() {
  testWidgets('Results render course records and term selection on a phone', (
    tester,
  ) async {
    final portal = await open(tester, StudentArea.results);
    expect(find.text('Example course'), findsOneWidget);
    expect(find.text('Final grade: 75'), findsOneWidget);
    expect(find.text('Academic term'), findsOneWidget);
    await tester.tap(find.text('Academic term'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('Previous course'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });
  testWidgets(
    'Missing fee records remain an empty state rather than zero balance',
    (tester) async {
      final portal = await open(tester, StudentArea.fees);
      expect(find.text('No fee information returned'), findsOneWidget);
      expect(find.text('R 0'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    },
  );
  testWidgets(
    'Timetable renders a configured event with week controls and SAST',
    (tester) async {
      final portal = await open(tester, StudentArea.timetable);
      expect(find.text('Example lecture'), findsOneWidget);
      expect(find.textContaining('09:00 – 10:00'), findsOneWidget);
      expect(find.byTooltip('Next week'), findsOneWidget);
      expect(find.textContaining('Africa/Johannesburg'), findsOneWidget);
      await tester.tap(find.byTooltip('Next week'));
      await tester.pumpAndSettle();
      expect(find.text('Example lecture'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      portal.dispose();
    },
  );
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
