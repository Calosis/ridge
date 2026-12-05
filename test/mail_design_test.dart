import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/features/mail/mail_widgets.dart';
import 'package:ridge/features/mail/outlook_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_skeleton.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json'},
);

class MailFixture {
  final requests = <http.Request>[];
  final rows = <Map<String, dynamic>>[
    {
      'id': '1',
      'from': {
        'emailAddress': {
          'name': 'Science Student Council',
          'address': 'science@example.test',
        },
      },
      'subject': 'Survey on support services at UCT',
      'bodyPreview': 'Help us make student support work better for you.',
      'isRead': false,
      'receivedDateTime': '2026-11-14T09:42:00Z',
    },
    {
      'id': '2',
      'from': {
        'emailAddress': {
          'name': 'Dr Amina Jacobs',
          'address': 'amina@example.test',
        },
      },
      'subject': 'CSC2042S · Assignment feedback',
      'bodyPreview': 'Your feedback is ready. Find the rubric on Amathuba.',
      'isRead': false,
      'hasAttachments': true,
      'flag': {'flagStatus': 'flagged'},
      'receivedDateTime': '2026-11-14T08:30:00Z',
    },
    {
      'id': '3',
      'from': {
        'emailAddress': {
          'name': 'UCT Libraries',
          'address': 'libraries@example.test',
        },
      },
      'subject': 'A little reminder about your loans',
      'bodyPreview': 'Two books are due back this Friday. Renew online.',
      'isRead': true,
      'receivedDateTime': '2026-11-13T09:00:00Z',
    },
    {
      'id': '4',
      'from': {
        'emailAddress': {
          'name': 'Careers Service',
          'address': 'careers@example.test',
        },
      },
      'subject': 'Your next opportunity is closer than you think',
      'bodyPreview': 'Meet the graduate employers visiting campus this week.',
      'isRead': true,
      'flag': {'flagStatus': 'flagged'},
      'receivedDateTime': '2026-11-12T09:00:00Z',
    },
    {
      'id': '5',
      'from': {
        'emailAddress': {
          'name': 'Information Systems',
          'address': 'is@example.test',
        },
      },
      'subject': 'Tutorial venues for next week',
      'bodyPreview': 'Please check your updated tutorial allocation.',
      'isRead': true,
      'hasAttachments': true,
      'receivedDateTime': '2026-11-11T09:00:00Z',
    },
    {
      'id': '6',
      'from': {
        'emailAddress': {'name': 'UCT Sport', 'address': 'sport@example.test'},
      },
      'subject': 'Make room for a little movement',
      'bodyPreview': 'Find a club, join a team, or try something new.',
      'isRead': true,
      'receivedDateTime': '2026-11-10T09:00:00Z',
    },
  ];
  late final portal = StudentPortal(
    cookieReader: () async => 'synthetic=test',
    cookieClearer: () async {},
    cookieWriter: (_, _) async {},
    client: MockClient(
      (r) async => json(
        r.url.path.contains('/sso/state')
            ? {
                'personID': 123,
                'profileID': '13307',
                'authUserInfo': {'profileGroupId': '11769'},
              }
            : {'access_token': 'synthetic-token', 'expires_in': 3600},
      ),
    ),
  );
  Completer<http.Response>? pending;
  Completer<http.Response>? pendingIdentity;
  bool fail = false;
  late final client = OutlookClient(
    portal: portal,
    client: MockClient((r) async {
      requests.add(r);
      if (r.method == 'PATCH') {
        final row = rows.firstWhere((m) => m['id'] == r.url.pathSegments.last);
        row.addAll(jsonDecode(r.body) as Map<String, dynamic>);
        return json(row);
      }
      if (r.url.path.endsWith('/mailFolders')) {
        return json({
          'value': [
            {'id': 'archive', 'displayName': 'Archive', 'unreadItemCount': 3},
          ],
        });
      }
      if (r.url.path.endsWith('/me')) {
        if (pendingIdentity case final identity?) return identity.future;
        return json({
          'displayName': 'Test Student',
          'mail': 'student@myuct.ac.za',
        });
      }
      if (fail) return http.Response('{}', 503);
      if (pending != null) return pending!.future;
      final filter = r.url.queryParameters[r'$filter'] ?? '';
      final list = rows.where((m) {
        if (filter.contains('isRead')) return m['isRead'] == false;
        if (filter.contains('flagStatus')) {
          return (m['flag'] as Map?)?['flagStatus'] == 'flagged';
        }
        return true;
      }).toList();
      return json({'value': list});
    }),
  );

  Future<void> dispose() async {
    client.close();
    portal.dispose();
  }
}

Future<void> settleIO(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;

  await tester.runAsync(() async {
    final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/ridge-inbox-$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;
    for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
      final loader = FontLoader(font)
        ..addFont(rootBundle.load('assets/fonts/$font.ttf'));
      await loader.load();
    }
    for (final style in ['Regular', 'Fill', 'Duotone']) {
      final loader = FontLoader('packages/phosphor_icons/Phosphor$style')
        ..addFont(
          rootBundle.load(
            'packages/phosphor_icons/lib/fonts/${style == 'Regular' ? 'Phosphor' : 'Phosphor-$style'}.ttf',
          ),
        );
      await loader.load();
    }
  });
  testWidgets(
    'Inbox matches the reference layout, filters real mail and saves flags',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = MailFixture();
      await tester.runAsync(() => fixture.portal.restore());
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: OutlookPage(portal: fixture.portal, client: fixture.client),
        ),
      );
      await settleIO(tester);
      expect(find.text('student@myuct.ac.za'), findsOneWidget);
      expect(find.byType(RidgeMailRow), findsWidgets);
      expect(find.byType(DropdownButton<String>), findsNothing);
      await capture(tester, 'day');
      await tester.tap(find.text('Unread'));
      await settleIO(tester);
      expect(
        fixture.requests
            .lastWhere((r) => r.url.path.endsWith('messages'))
            .url
            .queryParameters[r'$filter'],
        contains('isRead eq false'),
      );
      expect(find.text('A little reminder about your loans'), findsNothing);
      await tester.tap(find.text('Flagged'));
      await settleIO(tester);
      expect(find.text('CSC2042S · Assignment feedback'), findsOneWidget);
      expect(find.text('Survey on support services at UCT'), findsNothing);
      final row = find.byType(RidgeMailRow).first;
      await tester.drag(row, const Offset(-240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unflag'));
      await settleIO(tester);
      expect(
        fixture.requests.where((r) => r.method == 'PATCH').single.body,
        contains('notFlagged'),
      );
      expect(find.text('CSC2042S · Assignment feedback'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await fixture.dispose();
    },
  );
  testWidgets('Fresh mail fades in as one list after loading completes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = MailFixture();
    await tester.runAsync(() => fixture.portal.restore());
    fixture.pending = Completer<http.Response>();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: OutlookPage(portal: fixture.portal, client: fixture.client),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(() async {
      fixture.pending!.complete(json({'value': fixture.rows}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    fixture.pending = null;
    await tester.pump();
    double shown() => tester
        .widget<SliverFadeTransition>(find.byType(SliverFadeTransition))
        .opacity
        .value;
    expect(shown(), 0);
    await capture(tester, 'entrance-000');
    var elapsed = 0;
    for (final step in [35, 35, 50, 80, 200, 200]) {
      await tester.pump(Duration(milliseconds: step));
      elapsed += step;
      if (elapsed == 35) expect(shown(), inExclusiveRange(0, 1));
      await capture(tester, 'entrance-${elapsed.toString().padLeft(3, '0')}');
    }
    expect(shown(), 1);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await fixture.dispose();
  });
  testWidgets(
    'Initial skeleton shimmers and failed refresh preserves readable mail',
    (tester) async {
      final fixture = MailFixture();
      await tester.runAsync(() => fixture.portal.restore());
      fixture.pending = Completer<http.Response>();
      fixture.pendingIdentity = Completer<http.Response>();
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: OutlookPage(portal: fixture.portal, client: fixture.client),
        ),
      );
      await tester.pump(const Duration(milliseconds: 320));
      expect(find.byType(RidgeSkeleton), findsOneWidget);
      await capture(tester, 'loading');
      expect(find.text('Your UCT inbox'), findsOneWidget);
      await tester.runAsync(() async {
        fixture.pendingIdentity!.complete(
          json({'mail': 'student@myuct.ac.za'}),
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
      expect(find.text('student@myuct.ac.za'), findsOneWidget);
      expect(find.text('Your UCT inbox'), findsOneWidget);
      await tester.runAsync(() async {
        fixture.pending!.complete(json({'value': fixture.rows}));
      });
      fixture.pending = null;
      await settleIO(tester);
      expect(find.byType(RidgeSkeleton), findsNothing);
      final reveal = find.byType(SliverFadeTransition);
      final opacity = tester.widget<SliverFadeTransition>(reveal).opacity;
      expect(opacity.value, 1);
      await tester.fling(
        find.byType(CustomScrollView).first,
        const Offset(0, -450),
        3500,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SliverFadeTransition>(reveal).opacity,
        same(opacity),
      );
      expect(opacity.value, 1);
      await tester.fling(
        find.byType(CustomScrollView).first,
        const Offset(0, 450),
        3500,
      );
      await tester.pumpAndSettle();
      fixture.fail = true;
      await tester.tap(find.byTooltip('Mail options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Refresh mail'));
      await settleIO(tester);
      expect(find.text('Survey on support services at UCT'), findsOneWidget);
      expect(find.byType(MailSyncNote), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await fixture.dispose();
    },
  );
  testWidgets('Inbox supports night mode and large text on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = MailFixture();
    await tester.runAsync(() => fixture.portal.restore());
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.dark),
        home: OutlookPage(portal: fixture.portal, client: fixture.client),
      ),
    );
    await settleIO(tester);
    await capture(tester, 'night');
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: OutlookPage(portal: fixture.portal, client: fixture.client),
      ),
    );
    await settleIO(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Search mail'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'library');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settleIO(tester);
    expect(
      fixture.requests
          .lastWhere((r) => r.url.path.endsWith('messages'))
          .url
          .queryParameters[r'$search'],
      contains('library'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await fixture.dispose();
  });
}
