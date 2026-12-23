import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/core/paper_reader.dart';
import 'package:ridge/core/screen_privacy.dart';
import 'package:ridge/data/mail/mail_document.dart';
import 'package:ridge/features/mail/mail_attachments.dart';
import 'package:ridge/features/mail/mail_colors.dart';
import 'package:ridge/features/mail/mail_content.dart';
import 'package:ridge/features/mail/mail_glance.dart';
import 'package:ridge/features/mail/mail_sender.dart';
import 'package:ridge/features/mail/mail_when.dart';
import 'package:ridge/features/mail/mail_widgets.dart';
import 'package:ridge/features/mail/outlook_page.dart';
import 'package:ridge/features/mail/outlook_web_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_viewer.dart';

import 'gallery/mail_web_view_fake.dart';
import 'mail_fixture.dart' show mailToken;
import 'support/paper_fixtures.dart';
import 'support/spoken.dart';

http.Response _json(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// A token that names what it permits, as Microsoft's do. Not signed.
const _readOnly = 'Mail.Read User.Read';
const _everything = 'Mail.ReadWrite Mail.Send User.Read';

/// Can say that UCT has not answered, or has ended the session.
class _Portal extends StudentPortal {
  _Portal({
    super.client,
    super.cookieReader,
    super.cookieClearer,
    super.cookieWriter,
  });

  StudentSession? says;

  @override
  StudentSession get session =>
      authenticated ? super.session : says ?? super.session;

  @override
  bool get offline => session == StudentSession.unconfirmed && asked;

  bool asked = false;

  void change(StudentSession session, {bool asked = false}) {
    says = session;
    this.asked = asked;
    notifyListeners();
  }
}

/// Refuses to work once it is closed, like a real connection.
class _Transport extends MockClient {
  _Transport(super.handler);

  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => closed
      ? throw http.ClientException('Closed', request.url)
      : super.send(request);

  @override
  void close() => closed = true;
}

/// Two synthetic messages, and a count of everything that is asked for.
class _Mailbox {
  int person = 123;
  int? unread = 2;
  bool refuseWrites = false;

  /// UCT does not answer.
  bool silent = false;

  /// What the token permits. Null for a token that does not say.
  String? scopes;

  /// Messages that will not move.
  final stuck = <String>{};
  bool conversationFails = false;
  Completer<void>? holdFolders;
  Completer<void>? holdFile;

  /// The file that came with message a, and what is in it.
  Map<String, dynamic> file = {
    'name': 'Notes.docx',
    'contentType': 'application/msword',
    'size': 2048,
  };
  List<int> bytes = [1];
  Completer<void>? holdWrite;
  final requests = <http.Request>[];

  late final rows = [
    for (final (id, name, time) in [
      ('a', 'Naledi Mokoena', '09:45'),
      ('b', 'UCT Libraries', '09:40'),
    ])
      <String, dynamic>{
        'id': id,
        'from': {
          'emailAddress': {'name': name, 'address': '$id@example.test'},
        },
        'subject': 'Subject $id',
        'bodyPreview': 'Preview $id',
        'isRead': false,
        'hasAttachments': id == 'a',
        'webLink': 'https://outlook.office.com/mail/id/$id',
        'conversationId': 'talk',
        'parentFolderId': 'AAinbox',
        'toRecipients': [
          for (final to in ['student', 'thandeka'])
            {
              'emailAddress': {'address': '$to@example.test'},
            },
        ],
        'receivedDateTime': '2026-11-14T$time:00Z',
      },
  ];

  late final portal = _Portal(
    cookieReader: () async => 'synthetic=test',
    cookieClearer: () async {},
    cookieWriter: (_, _) async {},
    client: MockClient(
      (r) async => silent
          ? throw http.ClientException('No network', r.url)
          : _json(
              r.url.path.contains('/sso/state')
                  ? {
                      'personID': person,
                      'profileID': '13307',
                      'authUserInfo': {'profileGroupId': '11769'},
                    }
                  : {
                      'access_token': scopes == null
                          ? 'synthetic-token'
                          : mailToken(scopes),
                      'expires_in': 3600,
                    },
            ),
    ),
  );

  late final client = OutlookClient(portal: portal, client: transport);

  late final transport = _Transport((r) async {
    requests.add(r);
    final path = r.url.pathSegments;
    if (path.last == 'mailFolders') {
      final count = unread;
      await holdFolders?.future;
      return _json({
        'value': [
          {'id': 'AAinbox', 'displayName': 'Inbox', 'unreadItemCount': ?count},
          {'id': 'AAcourses', 'displayName': 'Courses'},
          {'id': 'AAsent', 'displayName': 'Sent Items'},
        ],
      });
    }
    if (path[path.length - 2] == 'mailFolders') {
      return _json({'id': 'AA${path.last}'});
    }
    if (path.last == 'me') return _json({'mail': 'student@example.test'});
    if (path.last == r'$value') {
      await holdFile?.future;
      return http.Response.bytes(bytes, 200);
    }
    if (path.last == 'attachments') {
      return _json({
        'value': [
          if (path.contains('a')) {'id': 'file', ...file},
        ],
      });
    }
    if (r.method == 'PATCH') {
      await holdWrite?.future;
      if (refuseWrites) return _json({}, 503);
      final row = rows.firstWhere((m) => m['id'] == path.last);
      final change = jsonDecode(r.body) as Map<String, dynamic>;
      if (change['isRead'] == true && unread != null) unread = unread! - 1;
      row.addAll(change);
      return _json(row);
    }
    if (path.last == 'move') {
      final id = path[path.length - 2];
      await holdWrite?.future;
      if (stuck.contains(id)) return _json({}, 503);
      final to = (jsonDecode(r.body) as Map)['destinationId'] as String;
      final row = rows.firstWhere((m) => m['id'] == id);
      row['parentFolderId'] = to.startsWith('AA') ? to : 'AA$to';
      return _json(row, 201);
    }
    if (path.last == 'messages') {
      final filter = r.url.queryParameters[r'$filter'] ?? '';
      final talk = filter.contains('conversationId');
      if (talk && conversationFails) return _json({}, 503);
      return _json({
        'value': [
          for (final row in rows)
            if (talk || row['parentFolderId'] == 'AAinbox')
              {
                ...row,
                if (talk)
                  'body': {
                    'contentType': 'text',
                    'content': 'Text of ${row['id']}',
                  },
              },
        ],
      });
    }
    return _json({
      ...rows.firstWhere((m) => m['id'] == path.last),
      'body': {'contentType': 'text', 'content': 'Text of ${path.last}'},
    });
  });

  int count(String method, String end) => requests
      .where((r) => r.method == method && r.url.path.endsWith(end))
      .length;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
  }
}

Future<void> _open(WidgetTester tester, _Mailbox mailbox, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() => mailbox.portal.restore());
  await tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: OutlookPage(portal: mailbox.portal, client: mailbox.client),
    ),
  );
  await _settle(tester);
}

Future<void> _close(WidgetTester tester, _Mailbox mailbox) async {
  await tester.pumpWidget(const SizedBox());
  mailbox.client.close();
  mailbox.portal.dispose();
}

const _phone = Size(400, 860);
const _tablet = Size(1200, 800);

void main() {
  // The portal looks up who was signed in here before it asks UCT.
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('Unread count for Today', () {
    testWidgets('comes from the inbox page and follows what is read', (
      tester,
    ) async {
      final mailbox = _Mailbox();
      await _open(tester, mailbox, _phone);
      final glance = MailGlance.of(mailbox.portal);
      expect(glance.value?.unread, 2);

      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(glance.value?.unread, 1);

      await tester.runAsync(() => mailbox.portal.signOut());
      expect(glance.value, isNull);
      await _close(tester, mailbox);
    });

    testWidgets('stays unknown when Outlook gives no count', (tester) async {
      final mailbox = _Mailbox()..unread = null;
      await _open(tester, mailbox, _phone);
      expect(find.text('Subject a'), findsOneWidget);
      expect(MailGlance.of(mailbox.portal).value, isNull);
      await _close(tester, mailbox);
    });

    testWidgets('ignores an answer meant for the last account', (tester) async {
      final mailbox = _Mailbox()..holdFolders = Completer();
      await _open(tester, mailbox, _phone);
      final glance = MailGlance.of(mailbox.portal);
      expect(glance.value, isNull);

      final late = mailbox.holdFolders!;
      mailbox
        ..holdFolders = null
        ..unread = 5
        ..person = 456;
      await tester.runAsync(() => mailbox.portal.restore());
      await _settle(tester);
      expect(glance.value?.unread, 5);
      late.complete();
      await _settle(tester);
      expect(glance.value?.unread, 5);
      await _close(tester, mailbox);
    });
  });

  group('A message beside the inbox', () {
    testWidgets('survives turning the tablet without a second request', (
      tester,
    ) async {
      final mailbox = _Mailbox()..holdFile = Completer();
      await _open(tester, mailbox, _tablet);
      expect(find.text('Choose a message'), findsOneWidget);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(find.text('Text of a'), findsOneWidget);
      expect(find.byType(RidgeMailRow), findsNWidgets(2));
      await tester.tap(find.text('Notes.docx'));
      await tester.pump();
      expect(find.textContaining('Downloading'), findsOneWidget);

      for (final size in [_phone, _tablet, const Size(800, 380), _phone]) {
        tester.view.physicalSize = size;
        await _settle(tester);
        expect(find.text('Text of a'), findsOneWidget, reason: '$size');
        expect(find.textContaining('Downloading'), findsOneWidget);
      }
      expect(mailbox.count('GET', '/messages/a'), 1);
      expect(mailbox.count('PATCH', '/messages/a'), 1);

      await tester.tap(find.byTooltip('Back').last);
      await _settle(tester);
      expect(find.text('Text of a'), findsNothing);
      // It can be opened again after it was closed.
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(find.text('Text of a'), findsOneWidget);
      mailbox.holdFile!.complete();
      await _settle(tester);
      await _close(tester, mailbox);
    });

    testWidgets('keeps its row in Unread until another one is opened', (
      tester,
    ) async {
      final mailbox = _Mailbox();
      await _open(tester, mailbox, _tablet);
      await tester.tap(find.text('Unread'));
      await _settle(tester);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      final row = find.widgetWithText(RidgeMailRow, 'Subject a');
      expect(row, findsOneWidget);
      await tester.tap(find.text('Subject b'));
      await _settle(tester);
      expect(row, findsNothing);
      await _close(tester, mailbox);
    });

    testWidgets('goes with the account', (tester) async {
      final mailbox = _Mailbox();
      await _open(tester, mailbox, _tablet);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      await tester.runAsync(() => mailbox.portal.signOut());
      await _settle(tester);
      expect(find.text('Text of a'), findsNothing);
      expect(find.text('Subject a'), findsNothing);
      expect(find.text('Your UCT sign-in ended'), findsNothing);
      expect(find.text('Sign in with UCT'), findsOneWidget);
      await _close(tester, mailbox);
    });
  });

  testWidgets('A flag that Outlook refuses is taken back', (tester) async {
    final mailbox = _Mailbox()
      ..refuseWrites = true
      ..holdWrite = Completer();
    await _open(tester, mailbox, _phone);
    await tester.tap(find.bySemanticsLabel('Flag for later').first);
    await tester.pump();
    expect(find.bySemanticsLabel('Remove flag'), findsOneWidget);
    mailbox.holdWrite!.complete();
    await _settle(tester);
    expect(find.bySemanticsLabel('Remove flag'), findsNothing);
    expect(find.text('That message didn’t keep that flag.'), findsOneWidget);
    await _close(tester, mailbox);
  });

  group('What the account allows', () {
    testWidgets('read only: nothing is offered that would fail', (
      tester,
    ) async {
      final mailbox = _Mailbox()..scopes = _readOnly;
      await _open(tester, mailbox, _phone);
      expect(find.bySemanticsLabel('Flag for later'), findsNothing);
      await tester.drag(find.text('Subject a'), const Offset(-300, 0));
      await _settle(tester);
      await tester.tap(find.byTooltip('Mail options'));
      await _settle(tester);
      expect(find.text('Select messages'), findsNothing);
      await tester.tap(find.text('Refresh mail'));
      await _settle(tester);

      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(find.text('Text of a'), findsOneWidget);
      expect(find.text('Reply in Outlook'), findsOneWidget);
      expect(find.byTooltip('Archive'), findsNothing);
      expect(mailbox.requests.where((r) => r.method != 'GET'), isEmpty);
      await _close(tester, mailbox);
    });

    testWidgets('an archived message can be brought back', (tester) async {
      final mailbox = _Mailbox()..scopes = _everything;
      await _open(tester, mailbox, _phone);
      final glance = MailGlance.of(mailbox.portal);
      expect(glance.value?.unread, 2);
      await tester.drag(find.text('Subject a'), const Offset(-300, 0));
      await _settle(tester);
      expect(find.text('Subject a'), findsNothing);
      expect(find.text('Archived'), findsOneWidget);
      expect(glance.value?.unread, 1);

      await tester.tap(find.text('Undo'));
      await _settle(tester);
      expect(find.text('Subject a'), findsOneWidget);
      expect(glance.value?.unread, 2);
      expect(mailbox.rows.first['parentFolderId'], 'AAinbox');
      await _close(tester, mailbox);
    });

    testWidgets('archiving the open message closes it', (tester) async {
      for (final size in [_phone, _tablet]) {
        final mailbox = _Mailbox()..scopes = _everything;
        await _open(tester, mailbox, size);
        await tester.tap(find.text('Subject a'));
        await _settle(tester);
        await tester.tap(find.byTooltip('Archive'));
        await _settle(tester);
        expect(find.text('Text of a'), findsNothing, reason: '$size');
        expect(find.text('Subject a'), findsNothing, reason: '$size');
        expect(find.text('Subject b'), findsOneWidget, reason: '$size');
        await _close(tester, mailbox);
      }
    });

    testWidgets('unread again closes the message and keeps its dot', (
      tester,
    ) async {
      final mailbox = _Mailbox()..scopes = _everything;
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(mailbox.rows.first['isRead'], isTrue);
      await tester.tap(find.byTooltip('Message options'));
      await _settle(tester);
      await tester.tap(find.text('Mark as unread'));
      await _settle(tester);
      expect(find.text('Text of a'), findsNothing);
      expect(mailbox.rows.first['isRead'], isFalse);
      expect(MailGlance.of(mailbox.portal).value?.unread, 2);
      await _close(tester, mailbox);
    });
  });

  testWidgets('Leaving Mail lets what was asked for finish', (tester) async {
    final mailbox = _Mailbox()
      ..scopes = _everything
      ..holdWrite = Completer();
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => mailbox.portal.restore());
    // Without a client of its own the page makes one, and has to close it.
    await http.runWithClient(
      () => tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: OutlookPage(portal: mailbox.portal),
        ),
      ),
      () => mailbox.transport,
    );
    await _settle(tester);
    await tester.drag(find.text('Subject a'), const Offset(300, 0));
    await _settle(tester);
    await tester.drag(find.text('Subject a'), const Offset(-300, 0));
    await _settle(tester);
    // The archive waits its turn behind the first change.
    expect(mailbox.count('PATCH', '/messages/a'), 1);
    expect(mailbox.count('POST', '/move'), 0);

    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
    expect(mailbox.transport.closed, isFalse);
    mailbox.holdWrite!.complete();
    await _settle(tester);
    expect(mailbox.rows.first['isRead'], isTrue);
    expect(mailbox.rows.first['parentFolderId'], 'AAarchive');
    expect(mailbox.transport.closed, isTrue);
    mailbox.portal.dispose();
  });

  group('Without an answer from UCT', () {
    Future<_Mailbox> start(
      WidgetTester tester,
      StudentSession session, {
      bool asked = false,
    }) async {
      final mailbox = _Mailbox()..silent = true;
      mailbox.portal
        ..says = session
        ..asked = asked;
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: OutlookPage(portal: mailbox.portal, client: mailbox.client),
        ),
      );
      await _settle(tester);
      return mailbox;
    }

    testWidgets('a start asks for no sign-in, and mail comes by itself', (
      tester,
    ) async {
      final mailbox = await start(tester, StudentSession.unconfirmed);
      expect(find.byType(MailSkeleton), findsOneWidget);
      expect(find.byType(RidgeOfflineNote), findsNothing);

      mailbox.portal.change(StudentSession.unconfirmed, asked: true);
      await _settle(tester);
      expect(find.byType(RidgeOfflineNote), findsOneWidget);
      expect(find.byType(RidgeSignIn), findsNothing);
      expect(find.byTooltip('Compose'), findsNothing);

      // Still nothing after trying again. Then another page of Ridge gets an
      // answer, and this one follows.
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.byType(RidgeOfflineNote), findsOneWidget);
      mailbox.silent = false;
      // Not awaited: it may join the one that Try again started.
      unawaited(mailbox.portal.restore());
      await _settle(tester);
      expect(find.text('Subject a'), findsOneWidget);
      expect(mailbox.count('GET', '/inbox/messages'), 1);
      await _close(tester, mailbox);
    });

    testWidgets('trying again brings the mail', (tester) async {
      final mailbox = await start(
        tester,
        StudentSession.unconfirmed,
        asked: true,
      );
      mailbox.silent = false;
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.text('Subject a'), findsOneWidget);
      expect(mailbox.count('GET', '/inbox/messages'), 1);
      await _close(tester, mailbox);
    });

    testWidgets('only a session that UCT ended is called ended', (
      tester,
    ) async {
      var mailbox = await start(tester, StudentSession.ended);
      expect(find.text('Your UCT sign-in ended'), findsOneWidget);
      expect(find.text('Sign in again'), findsOneWidget);
      await _close(tester, mailbox);

      mailbox = await start(tester, StudentSession.visitor);
      expect(find.text('Your UCT mail'), findsWidgets);
      expect(find.text('Sign in with UCT'), findsOneWidget);
      await _close(tester, mailbox);
    });
  });

  group('Several messages', () {
    testWidgets('are moved together, and back leaves selecting first', (
      tester,
    ) async {
      final mailbox = _Mailbox()..scopes = _everything;
      await _open(tester, mailbox, _phone);
      await tester.longPress(find.text('Subject a'));
      await _settle(tester);
      expect(find.text('1 selected'), findsWidgets);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('1 selected'), findsNothing);
      expect(find.text('Subject a'), findsOneWidget);

      await tester.longPress(find.text('Subject a'));
      await _settle(tester);
      await tester.tap(find.text('Subject b'));
      await _settle(tester);
      expect(find.text('2 selected'), findsWidgets);
      await tester.tap(find.text('Move'));
      await _settle(tester);
      expect(find.text('Move 2 messages'), findsOneWidget);
      expect(find.text('Sent Items'), findsNothing);
      await tester.tap(find.text('Courses'));
      await _settle(tester);
      expect(find.text('2 messages moved to Courses'), findsOneWidget);
      expect(find.byType(RidgeMailRow), findsNothing);
      expect(
        mailbox.rows.map((row) => row['parentFolderId']),
        everyElement('AAcourses'),
      );
      await _close(tester, mailbox);
    });

    testWidgets('one that will not move comes back and says so', (
      tester,
    ) async {
      final mailbox = _Mailbox()
        ..scopes = _everything
        ..stuck.add('b');
      await _open(tester, mailbox, _phone);
      await tester.longPress(find.text('Subject a'));
      await _settle(tester);
      await tester.tap(find.byTooltip('Select all shown'));
      await _settle(tester);
      await tester.tap(find.text('Delete'));
      await _settle(tester);
      expect(find.text('Subject a'), findsNothing);
      expect(find.text('Subject b'), findsOneWidget);
      expect(find.text('1 of 2 messages didn’t move.'), findsOneWidget);

      mailbox.stuck.clear();
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.text('Subject b'), findsNothing);
      await _close(tester, mailbox);
    });

    testWidgets('are let go when the account changes', (tester) async {
      final mailbox = _Mailbox()..scopes = _everything;
      await _open(tester, mailbox, _tablet);
      await tester.longPress(find.text('Subject a'));
      await _settle(tester);
      await tester.runAsync(() => mailbox.portal.signOut());
      await _settle(tester);
      expect(find.text('1 selected'), findsNothing);
      expect(find.text('Archive'), findsNothing);
      await _close(tester, mailbox);
    });
  });

  group('Writing', () {
    testWidgets('happens in Ridge when the account may send', (tester) async {
      final mailbox = _Mailbox()..scopes = _everything;
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(find.byTooltip('Reply all'), findsOneWidget);
      expect(find.byTooltip('Forward'), findsOneWidget);
      await tester.tap(find.text('Reply'));
      await _settle(tester);
      expect(find.text('Subject'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
      expect(find.byType(OutlookWebPage), findsNothing);
      await _close(tester, mailbox);
    });

    testWidgets('goes to Outlook web when it may not', (tester) async {
      FakeMailWebView.install();
      final mailbox = _Mailbox()..scopes = _readOnly;
      await _open(tester, mailbox, _phone);
      await tester.tap(find.byTooltip('Compose'));
      await _settle(tester);
      expect(find.byType(OutlookWebPage), findsOneWidget);
      expect(find.text('Send'), findsNothing);
      await _close(tester, mailbox);
    });

    testWidgets('goes on with a draft instead of reading it', (tester) async {
      final mailbox = _Mailbox()..scopes = _everything;
      mailbox.rows.first['isDraft'] = true;
      await _open(tester, mailbox, _phone);
      expect(find.textContaining('To student@example.test'), findsOneWidget);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(find.text('Send'), findsOneWidget);
      expect(find.text('Reply'), findsNothing);
      await _close(tester, mailbox);
    });
  });

  testWidgets('Only a password page is hidden from screenshots', (
    tester,
  ) async {
    FakeMailWebView.install();
    final told = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ScreenPrivacy.channel, (call) async {
      told.add(call.arguments);
      return null;
    });
    final mailbox = _Mailbox();
    await tester.runAsync(() => mailbox.portal.restore());
    Future<void> show(OutlookClient? connection) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: OutlookWebPage(
            key: ValueKey(connection),
            portal: mailbox.portal,
            connection: connection,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
    }

    await show(null);
    expect(told, isEmpty);
    FakeMailWebView.last!.visit('https://login.microsoftonline.com/common');
    await tester.pump();
    expect(told, [true]);
    FakeMailWebView.last!.visit('https://outlook.office.com/mail/');
    await tester.pump();
    expect(told, [true, false]);

    // Connecting starts at UCT's own sign-in.
    await show(mailbox.client);
    expect(told, [true, false, true]);
    await _close(tester, mailbox);
    await tester.pump();
    expect(told, [true, false, true, false]);
    messenger.setMockMethodCallHandler(ScreenPrivacy.channel, null);
  });

  group('A file that came with a message', () {
    late List<MethodCall> saved;
    setUp(() {
      final before = PaperReader.instance;
      PaperReader.instance = FakePaperReader(pages: 2);
      addTearDown(() => PaperReader.instance = before);

      saved = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('ridge/session');
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'saveMailAttachment') saved.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    _Mailbox withPdf() => _Mailbox()
      ..bytes = pdfFile()
      ..file = {
        'name': 'Test rules.pdf',
        'contentType': 'application/octet-stream',
        'size': 2048,
      };

    testWidgets('opens in Ridge, and is saved when asked for', (tester) async {
      final mailbox = withPdf();
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      final before = mailbox.requests.length;
      await tester.tap(find.text('Test rules.pdf'));
      await _settle(tester);

      expect(find.byType(RidgeViewer), findsOneWidget);
      expect(find.text('1 of 2'), findsOneWidget);
      expect(
        [
          for (final request in mailbox.requests.skip(before))
            '${request.method} ${request.url.pathSegments.last}',
        ],
        [r'GET $value'],
      );
      expect(saved, isEmpty);

      await tester.tap(find.bySemanticsLabel('Save'));
      await _settle(tester);
      expect(saved.single.arguments['name'], 'Test rules.pdf');
      expect(saved.single.arguments['bytes'], pdfFile());

      await tester.tap(find.bySemanticsLabel('Close'));
      await _settle(tester);
      expect(find.text('Text of a'), findsOneWidget);
      await _close(tester, mailbox);
    });

    testWidgets('is one stop in the list, which says what can be done', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final mailbox = _Mailbox()..rows.first['isRead'] = true;
      await _open(tester, mailbox, _phone);
      final stops = spoken(tester);
      expect(stops.where((stop) => stop.words.isEmpty), isEmpty);
      final row = stops.singleWhere((stop) => stop.words.contains('Subject a'));
      expect(row.words, startsWith('Read\nNaledi Mokoena'));
      expect((row.button, row.tap), (true, true));
      final node = tester.getSemantics(find.text('Subject a'));
      expect(
        node.getSemanticsData().customSemanticsActionIds,
        isNotEmpty,
        reason: 'The swipes, for who cannot swipe',
      );
      await _close(tester, mailbox);
      handle.dispose();
    });

    testWidgets('is a stop of its own beside the text', (tester) async {
      final handle = tester.ensureSemantics();
      final mailbox = withPdf();
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expectApart(
        tester,
        buttons: [RegExp(r'(PDF\n)?Test rules\.pdf\n2\.?0? KB')],
      );
      expectApart(tester, text: ['Text of a']);
      await _close(tester, mailbox);
      handle.dispose();
    });

    testWidgets('is saved when Ridge cannot show it', (tester) async {
      final mailbox = _Mailbox();
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      await tester.tap(find.text('Notes.docx'));
      await _settle(tester);
      expect(find.byType(RidgeViewer), findsNothing);
      expect(saved.single.arguments['name'], 'Notes.docx');
      await _close(tester, mailbox);
    });

    testWidgets('does not show once the account has changed', (tester) async {
      final mailbox = withPdf()..holdFile = Completer();
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      await tester.tap(find.text('Test rules.pdf'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RidgeViewer), findsOneWidget);

      await tester.runAsync(mailbox.portal.signOut);
      mailbox.holdFile!.complete();
      await _settle(tester);
      expect(find.text('Your Outlook sign-in ended'), findsOneWidget);
      expect(find.text('1 of 2'), findsNothing);
      await tester.tap(find.text('Go back'));
      await _settle(tester);
      expect(find.byType(RidgeViewer), findsNothing);
      await _close(tester, mailbox);
    });

    test('stays in Outlook when it is too big or kept online', () {
      MailAttachment file(int size, [String kind = 'file']) =>
          MailAttachment.fromJson({
            '@odata.type': '#microsoft.graph.${kind}Attachment',
            'id': 'file',
            'name': 'Film.pdf',
            'size': size,
          });
      expect(mailFileOpens(file(2048)), isTrue);
      expect(file(60 * 1024 * 1024).downloadable, isFalse);
      expect(mailFileOpens(file(60 * 1024 * 1024)), isFalse);
      expect(mailFileOpens(file(10, 'reference')), isFalse);
      expect(mailFileOpens(file(10, 'item')), isFalse);
    });
  });

  group('The rest of a conversation', () {
    testWidgets('is only fetched when asked for', (tester) async {
      final mailbox = _Mailbox();
      await _open(tester, mailbox, _phone);
      bool talk(http.Request r) =>
          (r.url.queryParameters[r'$filter'] ?? '').contains('conversationId');
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      expect(mailbox.requests.where(talk), isEmpty);
      await tester.tap(find.text('Rest of the conversation'));
      await _settle(tester);
      expect(mailbox.requests.where(talk), hasLength(1));
      expect(find.text('Text of b'), findsOneWidget);
      await _close(tester, mailbox);
    });

    testWidgets('says when it did not load', (tester) async {
      final mailbox = _Mailbox()..conversationFails = true;
      await _open(tester, mailbox, _phone);
      await tester.tap(find.text('Subject a'));
      await _settle(tester);
      await tester.tap(find.text('Rest of the conversation'));
      await _settle(tester);
      expect(
        find.text('The rest of the conversation didn’t load.'),
        findsOneWidget,
      );
      mailbox.conversationFails = false;
      await tester.tap(find.text('Try again'));
      await _settle(tester);
      expect(find.text('Text of b'), findsOneWidget);
      await _close(tester, mailbox);
    });
  });

  group('A sender without a name', () {
    MailMessage from(String name, String address) => MailMessage.fromJson({
      'id': 'm',
      'from': {
        'emailAddress': {'name': name, 'address': address},
      },
    });

    test('reads as the service, the mailbox or the domain', () {
      for (final (address, name) in [
        ('notifications-noreply@amathuba.uct.ac.za', 'Amathuba'),
        ('noreply@lib.uct.ac.za', 'UCT Libraries'),
        ('no-reply@cs.uct.ac.za', 'CS'),
        ('noreply@uct.ac.za', 'UCT'),
        ('noreply@mail.uct.ac.za', 'UCT'),
        ('naledi.mokoena@uct.ac.za', 'naledi.mokoena'),
        ('ABCDEF001@myuct.ac.za', 'ABCDEF001'),
        ('noreply@news.shop.example.com', 'example.com'),
        ('orders@mail.example.co.za', 'example.co.za'),
        ('someone@gmail.com', 'someone@gmail.com'),
      ]) {
        expect(mailWriter(from('', address)).label, name, reason: address);
        // Exchange repeats the address when there is no name.
        expect(mailWriter(from(address, address)).label, name);
      }
      expect(mailWriter(from('', '')).label, 'Unknown sender');
    });

    test('cannot pass for UCT', () {
      for (final address in [
        'noreply@amathuba.uct.ac.za.example.com',
        'noreply@amathuba.example.com',
        'uct.ac.za@example.com',
      ]) {
        final message = from('', address);
        expect(mailFromUct(address), isFalse, reason: address);
        expect(mailWriter(message).label, 'example.com', reason: address);
        expect(mailRowAddress(message), address, reason: address);
      }
      // Looks close, and is shown as what it is.
      final close = from('', 'noreply@amathuba-uct.ac.za');
      expect(mailWriter(close).label, 'amathuba-uct.ac.za');
      expect(mailRowAddress(close), 'noreply@amathuba-uct.ac.za');
      // A name that is somebody else's address is not a name.
      final posing = from('registrar@uct.ac.za', 'x@example.com');
      expect(mailWriter(posing).label, 'example.com');
      expect(mailRowAddress(posing), 'x@example.com');
    });

    test('shows its address only when it is not UCT’s', () {
      expect(mailRowAddress(from('', 'noreply@amathuba.uct.ac.za')), isNull);
      expect(mailRowAddress(from('Example Shop', 'x@example.com')), isNull);
      expect(mailRowAddress(from('', 'someone@gmail.com')), isNull);
      expect(mailNoReply('notifications-noreply@amathuba.uct.ac.za'), isTrue);
      expect(mailNoReply('naledi@uct.ac.za'), isFalse);
    });
  });

  group('Mail content', () {
    Future<MailContent> read(String html) async =>
        MailContent.of((await prepareMailHtml(html).render()).document);

    test('a written message keeps its meaning and drops its fonts', () async {
      final letter = await read(
        '<p style="font-family:Calibri;font-size:9pt;color:#c00000">'
        '<b>Bring</b> your card</p>',
      );
      expect(letter, isA<MailLetter>());
      final html = (letter as MailLetter).html;
      expect(html, contains('<b>Bring</b>'));
      expect(html, contains('data-color="#c00000"'));
      expect(html, isNot(contains('Calibri')));
      expect(html, isNot(contains('font-size')));
    });

    test('quoted history is folded away, a forward is not', () async {
      const quote =
          '<div id="divRplyFwdMsg"><b>From:</b> A<br><b>Sent:</b> Monday<br>'
          '<b>Subject:</b> Venue</div><p>The first question</p>';
      final reply = await read('<p>The answer</p><hr>$quote') as MailLetter;
      expect(reply.html, isNot(contains('first question')));
      expect(reply.earlier, contains('first question'));
      expect(reply.earlier, isNot(contains('<hr')));

      final forward = await read(quote) as MailLetter;
      expect(forward.earlier, isNull);
      expect(forward.html, contains('first question'));
    });

    test('the signature and the small print step aside', () async {
      const signature =
          '<div id="Signature"><p><b>Naledi Mokoena</b></p><p>Department of '
          'Computer Science, Room 303</p><p>Tel: +27 (0)21 650 2663</p></div>';
      const print =
          '<p>Disclaimer - University of Cape Town. This email is subject to '
          'UCT policies.</p>';
      final letter =
          await read('<p>The answer is yes.</p>$signature$print') as MailLetter;
      expect(letter.html, contains('The answer is yes.'));
      expect(letter.html, isNot(contains('Room 303')));
      expect(letter.foot!.title, 'Signature');
      expect(letter.foot!.summary, 'Naledi Mokoena');
      expect(letter.foot!.text, contains('href="tel:+27216502663"'));
      expect(letter.foot!.text, contains('Disclaimer'));

      final small = await read('<p>Yes.</p>$print') as MailLetter;
      expect(small.foot!.title, 'Small print');

      // Nothing else goes with them, and nothing goes when nothing would stay.
      final around =
          await read('<p>Before.</p>$print<p>After.</p>') as MailLetter;
      expect(around.html, allOf(contains('Before.'), contains('After.')));
      final alone = await read(print) as MailLetter;
      expect(alone.foot, isNull);
      expect(alone.html, contains('Disclaimer'));
    });

    test('a warning and a message to everybody are not small print', () async {
      for (final text in [
        'CAUTION: This email came from outside UCT. Do not open its links.',
        'This message is intended for all students who write the test.',
        'This email is about your exam. Bring your student card.',
      ]) {
        final letter = await read('<p>$text</p><p>Regards</p>') as MailLetter;
        expect(letter.foot, isNull, reason: text);
        expect(letter.html, contains(text), reason: text);
      }
    });

    test('dates, times and typed addresses are easy to find', () async {
      final letter = await read(
        '<p>Test on Friday 16 October at 14:00. Call 021 650 2663 or see '
        'https://www.uct.ac.za/students/forms.</p>',
      ) as MailLetter;
      expect(
        letter.html,
        contains('<span data-when="">Friday 16 October at 14:00</span>'),
      );
      expect(letter.html, contains('<a href="tel:+27216502663">021 650 2663'));
      expect(
        letter.html,
        contains(
          '<a href="https://www.uct.ac.za/students/forms">'
          'uct.ac.za/students/forms</a>.',
        ),
      );
    });

    test('a link never looks like another address than its own', () async {
      final letter = await read(
        '<p><a href="https://evil.example.test/login">https://uct.ac.za/login'
        '</a> http://evil.example.test/a javascript:alert(1)</p>',
      ) as MailLetter;
      expect(letter.html, contains('>https://uct.ac.za/login</a>'));
      expect('<a '.allMatches(letter.html), hasLength(1));
    });

    test('a timetable is not all bold', () async {
      final letter = await read(
        '<p>${[for (var h = 8; h < 23; h++) '${h.toString().padLeft(2, '0')}:00'].join(', ')}</p>',
      ) as MailLetter;
      expect(letter.html, isNot(contains('data-when')));
    });

    test('times are found, other numbers are left alone', () {
      List<String?> found(String text) => [
        for (final match in mailWhens(text)) match[0],
      ];
      expect(found('From 9am to 11:30, or 2 pm.'), ['9am to 11:30', '2 pm']);
      expect(found('By 30 Nov, 12:00'), ['30 Nov, 12:00']);
      expect(found('On Monday, 2 March 2026'), ['Monday, 2 March 2026']);
      expect(found('CSC2002S, room 3.02, ratio 1:2, id 2026-1'), isEmpty);
      expect(found('It may 5 times fail. We march 3 km.'), isEmpty);
    });

    test('a plain-text signature starts at its dashes', () {
      final (:text, :foot) = splitPlainFoot('Yes.\n\n-- \nNaledi\nRoom 303');
      expect(text, 'Yes.');
      expect(foot!.summary, 'Naledi');
      expect(splitPlainFoot('-- \nNaledi').foot, isNull);
      expect(splitPlainFoot('One\n\n- two\n- three').foot, isNull);
      expect(quotedLine('From: Naledi <n@example.test>\nSent: now'), 'Naledi');
    });

    test('a newsletter fits any width and carries no script', () async {
      final design = await read(
        '<script>alert(1)</script><table width="600" bgcolor="#003c69"><tr>'
        '<td style="width: 600px; color:#ffffff" onclick="x()">News'
        '<img src="https://tracker.example.test/a.png"></td></tr></table>',
      );
      expect(design, isA<MailDesign>());
      final page = (design as MailDesign).page(paper: Colors.white);
      expect(page, isNot(contains('width="600"')));
      expect(page, contains('max-width:600px'));
      expect(page, contains("default-src 'none'"));
      expect(page, isNot(contains('alert(1)')));
      expect(page, isNot(contains('onclick')));
      expect(page, isNot(contains('tracker.example.test')));
    });

    test('plain text splits only when something new comes first', () {
      const quote = 'From: A\nSent: Monday\nSubject: Venue\n\nQuestion';
      expect(splitPlainMail('Answer\n\n$quote').text, 'Answer');
      expect(splitPlainMail('Answer\n\n$quote').earlier, quote);
      expect(splitPlainMail(quote).earlier, isNull);
      expect(splitPlainMail('From: here to there').earlier, isNull);
    });

    test('every pair of colours stays readable at night', () {
      const night = MailNight(RidgeColors.night);
      for (final value in [
        '#000', '#333333', '#777', 'red', '#12395c', '#7a4b00', '#0000ff', //
        'green', 'navy', '#C8102E',
      ]) {
        final ink = night.text(mailColor(value)!);
        for (final paper in ['#fff', '#f2f2f2', '#eef4fa', '#fff4e0']) {
          expect(
            mailContrast(ink, night.background(mailColor(paper)!)),
            greaterThanOrEqualTo(4.5),
            reason: '$value on $paper',
          );
        }
      }
      // A brand's own light text on dark is left alone.
      expect(night.background(mailColor('#003C69')!), mailColor('#003C69'));
      expect(night.text(mailColor('#ffffff')!), mailColor('#ffffff'));
    });
  });

  testWidgets('A sender without letters gets an icon', (tester) async {
    final mailbox = _Mailbox();
    final sender = mailbox.rows.first['from'] as Map<String, dynamic>;
    (sender['emailAddress'] as Map<String, dynamic>)['name'] = '2026 / 01';
    await _open(tester, mailbox, _phone);
    expect(RidgeAvatar.initials('2026 / 01'), isEmpty);
    expect(
      find.descendant(
        of: find.byType(MailAvatar).first,
        matching: find.byType(Icon),
      ),
      findsOneWidget,
    );
    await _close(tester, mailbox);
  });
}
