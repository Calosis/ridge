import 'dart:async';
import 'dart:convert';

import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/features/mail/outlook_page.dart';
import 'package:ridge/features/mail/outlook_web_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(Object? value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

const state = {
  'personID': 123,
  'profileID': '13307',
  'authUserInfo': {'profileGroupId': '11769'},
  'firstname': 'Test',
};
const item = {
  'id': 'mail-1',
  'subject': 'Example subject',
  'from': {
    'emailAddress': {
      'name': 'Example sender',
      'address': 'sender@example.test',
    },
  },
  'receivedDateTime': '2026-11-14T09:00:00Z',
  'isRead': false,
  'bodyPreview': 'Example preview',
  'body': {'contentType': 'text', 'content': 'A < B\n\nSecond paragraph'},
  'webLink': 'https://outlook.office.com/mail/id/example',
};

StudentPortal makePortal({
  Future<http.Response> Function(http.Request)? token,
}) => StudentPortal(
  client: MockClient((r) async {
    expect(r.url.host, 'uct.ombiel.co.uk');
    expect(r.headers['Cookie'], 'uct=test');
    if (r.url.path == '/campusm/sso/state') return json(state);
    if (r.url.path == '/cmauth/oauth/token') {
      expect(r.url.queryParameters['integrationProfileId'], '1301');
      return token != null
          ? token(r)
          : json({'access_token': 'synthetic-token', 'expires_in': 3600});
    }
    return json({});
  }),
  cookieReader: () async => 'uct=test',
  cookieClearer: () async {},
  cookieWriter: (_, _) async {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Embedded message links stay on Outlook destinations', () {
    expect(
      mailboxWebUri('https://example.test/mail/id/a').host,
      'outlook.office.com',
    );
    expect(
      mailboxWebUri('http://outlook.office.com/mail/id/a').scheme,
      'https',
    );
    expect(
      mailboxWebUri('https://outlook.cloud.microsoft/mail/id/a').path,
      '/mail/id/a',
    );
  });
  test('Secondary mail login failure preserves primary UCT session', () async {
    final portal = makePortal(token: (_) async => json({}, status: 401));
    await portal.restore();
    await expectLater(
      portal.outlookAuthorization(),
      throwsA(isA<MailConnectionRequired>()),
    );
    expect(portal.authenticated, isTrue);
    portal.dispose();
  });
  test(
    'Native inbox uses a delegated Graph token and never UCT cookies',
    () async {
      final portal = makePortal();
      await portal.restore();
      final client = OutlookClient(
        portal: portal,
        client: MockClient((r) async {
          expect(r.url.host, 'graph.microsoft.com');
          expect(r.url.path, '/v1.0/me/mailFolders/inbox/messages');
          expect(r.method, 'GET');
          expect(r.headers['Authorization'], 'Bearer synthetic-token');
          expect(r.headers.containsKey('Cookie'), isFalse);
          expect(r.followRedirects, isFalse);
          expect(r.url.queryParameters[r'$top'], '25');
          expect(r.headers['Prefer'], 'outlook.body-content-type="text"');
          return json({
            'value': [item],
          });
        }),
      );
      final page = await client.messages();
      expect(page.messages.single.sender, 'Example sender');
      expect(page.messages.single.isRead, isFalse);
      client.close();
      portal.dispose();
    },
  );
  test('Pagination preserves the complete opaque Graph nextLink', () async {
    final portal = makePortal();
    await portal.restore();
    const next =
        'https://graph.microsoft.com/v1.0/me/messages?%24skiptoken=a%2Bb%2F%3D&%24top=25';
    var count = 0;
    final client = OutlookClient(
      portal: portal,
      client: MockClient((r) async {
        count++;
        if (count == 1) {
          return json({
            'value': [item],
            '@odata.nextLink': next,
          });
        }
        expect(r.url.toString(), next);
        return json({'value': []});
      }),
    );
    final page = await client.messages();
    await client.messages(nextLink: page.nextLink);
    expect(count, 2);
    client.close();
    portal.dispose();
  });
  test('An external nextLink never receives the mail token', () async {
    final portal = makePortal();
    await portal.restore();
    var calls = 0;
    final client = OutlookClient(
      portal: portal,
      client: MockClient((r) async {
        calls++;
        return json({
          'value': [],
          '@odata.nextLink': 'https://example.test/v1.0/me/messages',
        });
      }),
    );
    await expectLater(client.messages(), throwsA(isA<PortalException>()));
    await expectLater(
      client.messages(nextLink: 'https://example.test/v1.0/me/messages'),
      throwsA(isA<PortalException>()),
    );
    expect(calls, 1);
    for (final link in [
      'http://graph.microsoft.com/v1.0/me/messages',
      'https://graph.microsoft.com:444/v1.0/me/messages',
      'https://graph.microsoft.com/v1.0/users/other/messages',
    ]) {
      expect(
        () => OutlookClient.checkedLink(link),
        throwsA(isA<PortalException>()),
      );
    }
    client.close();
    portal.dispose();
  });
  test(
    'Search is scoped to the selected folder and omits incompatible orderby',
    () async {
      final portal = makePortal();
      await portal.restore();
      final client = OutlookClient(
        portal: portal,
        client: MockClient((r) async {
          expect(r.url.pathSegments, [
            'v1.0',
            'me',
            'mailFolders',
            'folder/opaque',
            'messages',
          ]);
          expect(r.url.queryParameters[r'$search'], '"exam \\"2026\\""');
          expect(r.url.queryParameters.containsKey(r'$orderby'), isFalse);
          return json({'value': []});
        }),
      );
      await client.messages(folder: 'folder/opaque', search: 'exam "2026"');
      client.close();
      portal.dispose();
    },
  );
  test(
    'Opening mail preserves text and PATCH sends only isRead true',
    () async {
      final portal = makePortal();
      await portal.restore();
      final methods = <String>[];
      final client = OutlookClient(
        portal: portal,
        client: MockClient((r) async {
          methods.add(r.method);
          expect(r.url.path, '/v1.0/me/messages/mail-1');
          if (r.method == 'PATCH') {
            expect(jsonDecode(r.body), {'isRead': true});
            expect(r.headers['content-type'], 'application/json');
          }
          return json(item);
        }),
      );
      expect(
        (await client.message('mail-1')).body,
        'A < B\n\nSecond paragraph',
      );
      await client.setRead('mail-1', true);
      expect(methods, ['GET', 'PATCH']);
      client.close();
      portal.dispose();
    },
  );
  test('401 refreshes the delegated token once; forbidden mail offers reconnection', () async {
    var tokens = 0, calls = 0;
    final portal = makePortal(
      token: (_) async =>
          json({'access_token': 'token-${++tokens}', 'expires_in': 3600}),
    );
    await portal.restore();
    final client = OutlookClient(
      portal: portal,
      client: MockClient((r) async {
        calls++;
        return calls == 1 ? json({}, status: 401) : json({'value': []});
      }),
    );
    await client.messages();
    expect(tokens, 2);
    expect(calls, 2);
    client.close();
    final denied = OutlookClient(
      portal: portal,
      client: MockClient((r) async => json({}, status: 403)),
    );
    await expectLater(
      denied.messages(),
      throwsA(isA<MailConnectionRequired>()),
    );
    expect(portal.authenticated, isTrue);
    denied.close();
    portal.dispose();
  });
  test('Late mail responses cannot cross a UCT sign-out', () async {
    final portal = makePortal();
    await portal.restore();
    final pending = Completer<http.Response>(), sent = Completer<void>();
    final client = OutlookClient(
      portal: portal,
      client: MockClient((r) {
        sent.complete();
        return pending.future;
      }),
    );
    final result = client.messages();
    final assertion = expectLater(result, throwsA(isA<PortalException>()));
    await sent.future;
    await portal.signOut();
    pending.complete(
      json({
        'value': [item],
      }),
    );
    await assertion;
    await expectLater(client.messages(), throwsA(isA<PortalException>()));
    client.close();
    portal.dispose();
  });

  test('A late 401 reuses the token refreshed by another request', () async {
    var authorizations = 0;
    final portal = makePortal(
      token: (_) async => json({
        'access_token': 'token-${++authorizations}',
        'expires_in': 3600,
      }),
    );
    addTearDown(portal.dispose);
    await portal.restore();

    final firstTokenReceived = Completer<void>();
    final firstResponse = Completer<http.Response>();
    final graphTokens = <String?>[];
    final client = OutlookClient(
      portal: portal,
      client: MockClient((request) async {
        final token = request.headers['Authorization'];
        graphTokens.add(token);
        if (token == 'Bearer token-1') {
          if (!firstTokenReceived.isCompleted) {
            firstTokenReceived.complete();
            return firstResponse.future;
          }
          return json({}, status: 401);
        }
        return json({'value': []});
      }),
    );
    addTearDown(client.close);

    final delayed = client.messages();
    await firstTokenReceived.future;
    await client.folders();
    firstResponse.complete(json({}, status: 401));
    await delayed;

    expect(authorizations, 2);
    expect(graphTokens, [
      'Bearer token-1',
      'Bearer token-1',
      'Bearer token-2',
      'Bearer token-2',
    ]);
  });

  testWidgets('Native inbox opens mail, marks read and updates row on return', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final portal = (await tester.runAsync(() async {
      final portal = makePortal();
      await portal.restore();
      return portal;
    }))!;
    var patches = 0;
    final client = OutlookClient(
      portal: portal,
      client: MockClient((r) async {
        if (r.method == 'PATCH') {
          patches++;
          return json({...item, 'isRead': true});
        }
        if (r.url.path.endsWith('/mailFolders')) return json({'value': []});
        if (r.url.path == '/v1.0/me') {
          return json({'mail': 'student@example.test'});
        }
        if (r.url.path.endsWith('/mail-1')) return json(item);
        return json({
          'value': [item],
        });
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: OutlookPage(portal: portal, client: client),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Example subject'), findsOneWidget);
    expect(patches, 0);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Unread',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Example subject'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.text('A < B'), findsOneWidget);
    expect(find.text('Second paragraph'), findsOneWidget);
    expect(patches, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Read',
      ),
      findsOneWidget,
    );
    expect(find.text('Example subject'), findsOneWidget);
    await tester.runAsync(() => portal.signOut());
    await tester.pumpAndSettle();
    expect(find.text('Example subject'), findsNothing);
    expect(find.text('Sign in with UCT'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    client.close();
    portal.dispose();
  });
}
