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
import 'package:ridge/features/mail/mail_html_view.dart';
import 'package:ridge/features/mail/mail_widgets.dart';
import 'package:ridge/features/mail/outlook_page.dart';
import 'package:ridge/features/mail/outlook_web_page.dart';

import '../mail_fixture.dart' show mailToken;
import 'gallery.dart';
import 'mail_web_view_fake.dart';

http.Response _json(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const _letter = '''<html><head><style>p.MsoNormal{margin:0cm;font-family:Calibri}</style></head><body><div class="WordSection1">
<p class="MsoNormal"><span style="font-size:11pt;color:black">Dear Class,</span></p><p class="MsoNormal">&nbsp;</p>
<p class="MsoNormal">The practical test moves to the <b>Scilab D</b> on Friday at <span style="color:#C00000">14:00</span>. Please bring your student card, and arrive ten minutes early so that everyone can sign in.</p><p class="MsoNormal">&nbsp;</p><p class="MsoNormal">&nbsp;</p>
<p class="MsoNormal">The test covers:</p>
<ul><li>Threads, locks and the Java memory model</li><li>Fork/Join, including the assignment</li><li>Amdahl’s law, <i>without</i> a calculator</li></ul>
<table border="1"><tr><th>Group</th><th>Venue</th><th>Time</th></tr><tr><td>Surnames A to K</td><td>Scilab D</td><td>14:00</td></tr><tr><td>Surnames L to Z</td><td>Scilab A</td><td>14:00</td></tr></table>
<p class="MsoNormal">&nbsp;</p><p class="MsoNormal">If you signed up for the early slot, confirm on <a href="https://amathuba.uct.ac.za/d2l/home">Amathuba</a> before Thursday 22 October, 12:00. Questions? Phone 021 650 2663 or write to csc2002s@example.test.</p><p class="MsoNormal">&nbsp;</p><p class="MsoNormal">Kind regards,<br>Naledi</p>
<div id="Signature"><p><b>Naledi Mokoena</b></p><p>Senior course coordinator<br>Department of Computer Science, Room 303, Computer Science Building<br>18 University Avenue, Upper Campus</p><p>Tel: +27 (0)21 650 2663</p></div>
<p>Disclaimer - University of Cape Town. This email is subject to UCT policies and email disclaimer published on our website at http://www.uct.ac.za/main/email-disclaimer or obtainable from +27 21 650 9111. If this email is not related to the business of UCT, it is sent by the sender in an individual capacity.</p>
<hr><div id="divRplyFwdMsg"><b>From:</b> Thandeka Ndlovu<br><b>Sent:</b> Monday, 09:12<br><b>To:</b> CSC2002S<br><b>Subject:</b> Practical test venue</div><div><p>Hi Naledi, is the test still in the Senate Lab? The notice on Amathuba and the timetable do not agree.</p><p>Thandeka</p></div>
</div></body></html>''';

const _newsletter =
    '''<html><head><style>@media only screen{.w{width:100%}}</style></head><body bgcolor="#f2f2f2"><table width="100%"><tr><td align="center"><table width="600" bgcolor="#ffffff"><tr><td style="background:#003C69;color:#fff;padding:24px"><h1>This week at UCT</h1></td></tr><tr><td style="padding:24px;color:#333">Plaza Day returns on Thursday.</td></tr></table></td></tr></table></body></html>''';

/// A token that names what it permits, as Microsoft's do. Not signed.
/// Signed in here before, and UCT does not answer.
class _Unreachable extends StudentPortal {
  _Unreachable()
    : super(
        cookieReader: () async => '',
        cookieClearer: () async {},
        cookieWriter: (_, _) async {},
      );

  @override
  StudentSession get session => StudentSession.unconfirmed;

  @override
  bool get offline => true;

  @override
  Future<bool> restore() async => false;
}

class _Mailbox {
  _Mailbox({this.long = false});

  /// Enough mail for the list to have another page.
  final bool long;
  bool fail = false;
  bool expired = false;
  bool foldersFail = false;
  bool nothing = false;

  /// What the token permits. Null for a token that does not say.
  String? scopes = 'Mail.ReadWrite Mail.Send User.Read';
  Completer<void>? hold;
  Completer<void>? holdFile;
  Completer<void>? holdMessage;

  static final _today = () {
    final now = DateTime.now().toUtc().add(const Duration(hours: 2));
    return DateTime.utc(now.year, now.month, now.day);
  }();

  Map<String, dynamic> row(
    String id,
    String name,
    String address,
    String subject,
    String preview, {
    required int day,
    String at = '09:42',
    bool read = false,
    bool flagged = false,
    bool files = false,
    String? talk,
    List<(String, String)> to = const [
      ('Student', 'student@example.test'),
      ('CSC2002S class', 'csc2002s@example.test'),
    ],
  }) {
    final time = at.split(':').map(int.parse).toList();
    return {
      'id': id,
      'from': {
        'emailAddress': {'name': name, 'address': address},
      },
      'subject': subject,
      'bodyPreview': preview,
      'isRead': read,
      'hasAttachments': files,
      if (flagged) 'flag': {'flagStatus': 'flagged'},
      'webLink': 'https://outlook.office.com/mail/id/$id',
      'conversationId': talk ?? id,
      'parentFolderId': 'AAinbox',
      'toRecipients': [
        for (final (name, address) in to)
          {
            'emailAddress': {'name': name, 'address': address},
          },
      ],
      'receivedDateTime': _today
          .subtract(Duration(days: day))
          .add(Duration(hours: time[0] - 2, minutes: time[1]))
          .toIso8601String(),
    };
  }

  late final rows = <Map<String, dynamic>>[
    row(
      'test',
      'Naledi Mokoena',
      'naledi.mokoena@example.test',
      'CSC2002S practical test moves to Scilab D',
      'Dear Class, the practical test moves to the Scilab D on Friday at 14:00. Please bring your student card, and arrive ten minutes early.',
      day: 0,
      at: '08:15',
      files: true,
    ),
    row(
      'council',
      'Science Student Council',
      'ssc@example.test',
      'Survey on support services',
      'Help us make student support work better for you. It takes four minutes and closes on Friday.',
      day: 0,
      at: '07:30',
    ),
    row(
      'news',
      'UCT Newsroom',
      'newsroom@example.test',
      'This week at UCT',
      'Plaza Day returns on Thursday, the Baxter has student rush tickets, and the Jagger opens late.',
      day: 0,
      at: '06:00',
      read: true,
    ),
    row(
      'feedback',
      'Prof Anele van der Merwe-Hendricks',
      'anele.vdm@example.test',
      'Re: MAM2000W concession and the tutorial group for the second half of the semester',
      'Thank you for the certificate. I have moved you to the Wednesday group in Leslie Social 2B.',
      day: 1,
      at: '16:10',
      flagged: true,
      files: true,
      talk: 'concession',
    ),
    row(
      'library',
      'UCT Libraries',
      'libraries@example.test',
      'Two books are due on Friday',
      'Introduction to Algorithms and one other item are due back. Renew them online or at any branch.',
      day: 1,
      at: '09:00',
      read: true,
    ),
    row(
      'residence',
      'Student Housing',
      'housing@example.test',
      'Residence re-admission for next year',
      'Applications for re-admission close on 30 September. Late applications go to the waiting list.',
      day: 9,
      read: true,
      flagged: true,
    ),
    row(
      'careers',
      'Careers Service',
      'careers@example.test',
      'Graduate employers on campus',
      'Meet the companies visiting the Sports Centre next week. No booking needed.',
      day: 12,
      read: true,
    ),
    row(
      'sport',
      'Jacobs, Amina (Ms)',
      'amina.jacobs@example.test',
      'Mountain club: Skeleton Gorge on Saturday',
      'We meet at 07:00 at the Kirstenbosch gate. Bring two litres of water and a jacket.',
      day: 40,
      read: true,
    ),
    row(
      'fees',
      'Fees Office',
      'fees@example.test',
      'Your statement is ready',
      'Your statement of account for the month is available. You do not need to reply to this message.',
      day: 41,
      read: true,
      files: true,
    ),
  ];

  late final sentRows = [
    row(
      'question',
      'Student',
      'student@example.test',
      'Tutorial swap',
      'Hi Naledi, could I join the Thursday group from next week? I have a clash with my MAM lecture.',
      day: 0,
      at: '08:40',
      read: true,
      to: const [('Naledi Mokoena', 'naledi.mokoena@example.test')],
    ),
    row(
      'project',
      'Student',
      'student@example.test',
      'Group project: first draft',
      'Hi all, the first draft is attached. Please add your sections before Sunday.',
      day: 1,
      read: true,
      files: true,
      to: const [
        ('Thandeka Ndlovu', 'thandeka@example.test'),
        ('Jacobs, Amina (Ms)', 'amina.jacobs@example.test'),
      ],
    ),
  ];

  late final portal = StudentPortal(
    cookieReader: () async => 'synthetic=test',
    cookieClearer: () async {},
    cookieWriter: (_, _) async {},
    client: MockClient(
      (request) async => _json(
        request.url.path.contains('/sso/state')
            ? {
                'personID': 123,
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

  late final client = OutlookClient(
    portal: portal,
    client: MockClient((request) async {
      final path = request.url.pathSegments;
      if (path.last == 'mailFolders') {
        if (foldersFail) return _json({}, 503);
        return _json({
          'value': [
            {
              'id': 'AAinbox',
              'displayName': 'Inbox',
              'unreadItemCount': nothing
                  ? 0
                  : rows.where((m) => m['isRead'] == false).length,
            },
            {'id': 'AAsent', 'displayName': 'Sent Items'},
            {'id': 'AAdrafts', 'displayName': 'Drafts'},
            {'id': 'AAarchive', 'displayName': 'Archive'},
            {'id': 'AAjunk', 'displayName': 'Junk Email', 'unreadItemCount': 2},
            {'id': 'AAdeleted', 'displayName': 'Deleted Items'},
            {
              'id': 'AAhonours',
              'displayName': 'Honours applications',
              'childFolderCount': 1,
            },
          ],
        });
      }
      if (path[path.length - 2] == 'mailFolders') {
        return _json({'id': 'AA${path.last}'});
      }
      if (path.last == 'childFolders') {
        return _json({
          'value': [
            {'id': 'AAreferees', 'displayName': 'Referees'},
          ],
        });
      }
      if (path.last == 'move') {
        final id = path[path.length - 2];
        final to = (jsonDecode(request.body) as Map)['destinationId'] as String;
        final moved = rows.firstWhere((m) => m['id'] == id);
        moved['parentFolderId'] = to.startsWith('AA') ? to : 'AA$to';
        return _json(moved, 201);
      }
      if (path.last == 'me') return _json({'mail': 'student@example.test'});
      if (path.last == r'$value') {
        await holdFile?.future;
        return http.Response.bytes([1, 2, 3], 200);
      }
      if (path.last == 'attachments') {
        final id = path[path.length - 2];
        return _json({
          'value': [
            if (id == 'test') ...[
              {
                'id': 'a1',
                'name': 'CSC2002S practical test guidelines.pdf',
                'contentType': 'application/pdf',
                'size': 2516582,
              },
              {
                'id': 'a2',
                'name': 'Seating plan.xlsx',
                'contentType': 'application/vnd.ms-excel',
                'size': 48128,
              },
              {
                'id': 'a3',
                'name': 'logo.png',
                'contentType': 'image/png',
                'size': 900,
                'isInline': true,
              },
            ],
          ],
        });
      }
      if (request.method == 'PATCH') {
        final row = rows.firstWhere((m) => m['id'] == path.last);
        row.addAll(jsonDecode(request.body) as Map<String, dynamic>);
        return _json(row);
      }
      if (path.last != 'messages') {
        await holdMessage?.future;
        if (fail) return _json({}, 503);
        final row = rows.firstWhere((m) => m['id'] == path.last);
        return _json({
          ...row,
          'body': switch (path.last) {
            'test' => {'contentType': 'html', 'content': _letter},
            'news' => {'contentType': 'html', 'content': _newsletter},
            _ => {
              'contentType': 'text',
              'content':
                  '${row['bodyPreview']}\n\nPlease bring:\n- your student card\n- the signed form from https://www.uct.ac.za/students/forms\n\nLet me know before 16 October if the time does not suit you, on 021 650 3191.\n\nBest wishes\nAnele\n\n-- \nProf Anele van der Merwe-Hendricks\nDepartment of Mathematics and Applied Mathematics\n\nFrom: Student\nSent: Monday\nTo: Staff\nSubject: Concession\n\nHere is the certificate you asked for.',
            },
          },
        });
      }
      await hold?.future;
      if (expired) return _json({}, 403);
      if (fail) return _json({}, 503);
      final filter = request.url.queryParameters[r'$filter'] ?? '';
      final search = request.url.queryParameters[r'$search'] ?? '';
      if (filter.contains('conversationId')) {
        return _json({
          'value': [
            for (final (id, name, text, day) in [
              (
                'asked',
                'Student',
                'Dear Prof van der Merwe-Hendricks\n\nI was in hospital during the second class test. Here is the certificate you asked for.',
                3,
              ),
              (
                'answered',
                'Prof Anele van der Merwe-Hendricks',
                'Thank you. I will look at it today and let you know.',
                2,
              ),
            ])
              {
                ...row(id, name, '$id@example.test', '', text, day: day),
                'body': {'contentType': 'text', 'content': text},
              },
          ],
        });
      }
      final inside = path.contains('mailFolders')
          ? path[path.indexOf('mailFolders') + 1]
          : null;
      if (inside == 'AAsent') return _json({'value': sentRows});
      return _json({
        'value': [
          if (!nothing)
            for (final m in rows)
              if ((inside == null ||
                      m['parentFolderId'] ==
                          (inside == 'inbox' ? 'AAinbox' : inside)) &&
                  (!filter.contains('isRead') || m['isRead'] == false) &&
                  (!filter.contains('flagStatus') || m['flag'] != null) &&
                  (search.isEmpty ||
                      '${m['subject']}${m['bodyPreview']}'
                          .toLowerCase()
                          .contains(search.replaceAll('"', '').toLowerCase())))
                m,
        ],
        if (long)
          '@odata.nextLink':
              r'https://graph.microsoft.com/v1.0/me/messages?$skiptoken=2',
      });
    }),
  );

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    client.close();
    portal.dispose();
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _open(
  WidgetTester tester,
  _Mailbox mailbox,
  Brightness brightness, {
  Size size = phone,
  double textScale = 1,
  bool signedIn = true,
  bool settle = true,
}) async {
  if (signedIn) await tester.runAsync(() => mailbox.portal.restore());
  await pumpGallery(
    tester,
    OutlookPage(portal: mailbox.portal, client: mailbox.client),
    brightness: brightness,
    size: size,
    textScale: textScale,
    settle: false,
  );
  if (settle) await _settle(tester);
}

Future<void> _message(WidgetTester tester, String subject) async {
  await tester.tap(find.text(subject));
  await _settle(tester);
}

void main() {
  setUpAll(() async {
    await loadGalleryFonts();
    FakeMailWebView.install();
  });
  // The portal looks up who was signed in here before it asks UCT.
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  galleryTest('inbox', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    await _open(tester, mailbox, brightness);
    await shoot(tester, 'mail-inbox-$look');

    // Half a swipe, then a full one.
    final row = find.byType(RidgeMailRow).at(1);
    var finger = await tester.startGesture(tester.getCenter(row));
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(-22, 0));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, 'mail-swipe-started-$look');
    await finger.moveBy(const Offset(-70, 0));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, 'mail-swipe-armed-$look');
    await finger.up();
    await _settle(tester);
    await shoot(tester, 'mail-flagged-toast-$look');
    finger = await tester.startGesture(tester.getCenter(row));
    for (var i = 0; i < 8; i++) {
      await finger.moveBy(const Offset(22, 0));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, 'mail-swipe-read-$look');
    await finger.cancel();
    await tester.pumpAndSettle(const Duration(seconds: 1));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -420));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-inbox-scrolled-$look');
    await mailbox.close(tester);
  });

  galleryTest('inbox filters and folders', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    await _open(tester, mailbox, brightness);
    await tester.tap(find.text('Unread'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    await shoot(tester, 'mail-filtering-$look');
    await _settle(tester);
    await shoot(tester, 'mail-unread-$look');
    await tester.tap(find.bySemanticsLabel('Inbox, change folder').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-folders-$look');
    await mailbox.close(tester);
  });

  galleryTest('inbox search', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    await _open(tester, mailbox, brightness);
    await tester.tap(find.byTooltip('Search mail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    await shoot(tester, 'mail-search-opening-$look');
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-search-open-$look');
    await tester.enterText(find.byType(EditableText), 'friday');
    await _settle(tester);
    await shoot(tester, 'mail-search-typing-$look');
    await tester.enterText(find.byType(EditableText), 'parking');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    await shoot(tester, 'mail-search-none-$look');
    await mailbox.close(tester);
  });

  galleryTest('inbox states', (tester, brightness, look) async {
    var mailbox = _Mailbox()..hold = Completer();
    await _open(tester, mailbox, brightness, settle: false);
    await shoot(tester, 'mail-loading-$look');
    mailbox.hold!.complete();
    mailbox.hold = null;
    await _settle(tester);
    mailbox.fail = true;
    await tester.tap(find.byTooltip('Mail options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refresh mail'));
    await _settle(tester);
    await shoot(tester, 'mail-stale-$look');
    await mailbox.close(tester);

    mailbox = _Mailbox()..fail = true;
    await _open(tester, mailbox, brightness);
    await shoot(tester, 'mail-failed-$look');
    await mailbox.close(tester);

    mailbox = _Mailbox()..expired = true;
    await _open(tester, mailbox, brightness);
    await shoot(tester, 'mail-reconnect-$look');
    await mailbox.close(tester);

    mailbox = _Mailbox()..nothing = true;
    await _open(tester, mailbox, brightness);
    await shoot(tester, 'mail-empty-$look');
    await mailbox.close(tester);

    mailbox = _Mailbox();
    await _open(tester, mailbox, brightness, signedIn: false);
    await tester.runAsync(() => mailbox.portal.signOut());
    await _settle(tester);
    await shoot(tester, 'mail-signed-out-$look');
    await mailbox.close(tester);

    final portal = _Unreachable();
    await pumpGallery(
      tester,
      OutlookPage(portal: portal),
      brightness: brightness,
      settle: false,
    );
    await _settle(tester);
    expect(find.text('Couldn’t load your mail'), findsOneWidget);
    await shoot(tester, 'mail-offline-$look');
    await tester.pumpWidget(const SizedBox());
    portal.dispose();
  });

  galleryTest('message', (tester, brightness, look) async {
    final mailbox = _Mailbox()..holdMessage = Completer();
    await _open(tester, mailbox, brightness);
    await tester.tap(find.text('CSC2002S practical test moves to Scilab D'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 170));
    await shoot(tester, 'mail-opening-$look');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await shoot(tester, 'mail-message-loading-$look');
    mailbox.holdMessage!.complete();
    mailbox.holdMessage = null;
    await _settle(tester);
    await shoot(tester, 'mail-message-$look');

    await tester.tap(find.byTooltip('Message options'));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-message-options-$look');
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();
    mailbox.holdFile = Completer();
    await tester.tap(find.text('Seating plan.xlsx'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await shoot(tester, 'mail-message-downloading-$look');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('ridge/session'),
          (_) async => true,
        );
    mailbox.holdFile!.complete();
    await _settle(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-message-end-$look');
    await tester.tap(find.text('Earlier messages'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-message-earlier-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Naledi Mokoena').first);
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-sender-$look');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('ridge/session'), null);
    await mailbox.close(tester);
  });

  galleryTest('other messages', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    await _open(tester, mailbox, brightness);
    await _message(tester, 'This week at UCT');
    await shoot(tester, 'mail-design-$look');
    FakeMailWebView.last!.scroll(40);
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-design-folded-$look');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _message(
      tester,
      'Re: MAM2000W concession and the tutorial group for the second half of the semester',
    );
    await shoot(tester, 'mail-plain-$look');
    await tester.pageBack();
    await tester.pumpAndSettle();
    mailbox.fail = true;
    await _message(tester, 'Survey on support services');
    await shoot(tester, 'mail-message-failed-$look');
    await tester.runAsync(() => mailbox.portal.signOut());
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-message-closed-$look');
    await mailbox.close(tester);
  });

  galleryTest('organise', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    await _open(tester, mailbox, brightness);
    await tester.longPress(find.text('Survey on support services'));
    await _settle(tester);
    await tester.tap(find.text('CSC2002S practical test moves to Scilab D'));
    await _settle(tester);
    await shoot(tester, 'mail-selecting-$look');
    await tester.tap(find.text('Move'));
    await _settle(tester);
    await shoot(tester, 'mail-move-$look');
    await tester.tap(find.text('Honours applications'));
    await _settle(tester);
    await shoot(tester, 'mail-moved-$look');
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mail options'));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-options-$look');
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Inbox, change folder').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sent Items'));
    await _settle(tester);
    await shoot(tester, 'mail-sent-$look');
    await mailbox.close(tester);
  });

  galleryTest('senders without a name', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    mailbox.rows
      ..removeRange(0, 2)
      ..insertAll(0, [
        for (final (id, address, subject) in [
          (
            'amathuba',
            'notifications-noreply@amathuba.uct.ac.za',
            'New grade in CSC2002S',
          ),
          (
            'shop',
            'noreply@email.shop.example.com',
            'Your order is on its way',
          ),
          ('person', 'thandeka.ndlovu@uct.ac.za', 'Notes from Tuesday'),
        ])
          mailbox.row(id, '', address, subject, 'Open to read more.', day: 0),
      ]);
    await _open(tester, mailbox, brightness);
    await shoot(tester, 'mail-nameless-$look');
    await _message(tester, 'Your order is on its way');
    await shoot(tester, 'mail-nameless-message-$look');
    await tester.tap(find.text('example.com').last);
    await _settle(tester);
    await shoot(tester, 'mail-nameless-sheet-$look');
    await mailbox.close(tester);
  });

  galleryTest('conversation', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    // Another message from the same conversation is in the inbox.
    mailbox.rows.insert(
      5,
      mailbox.row(
        'earlier',
        'Prof Anele van der Merwe-Hendricks',
        'anele.vdm@example.test',
        'MAM2000W concession',
        'Thank you. I will look at it today and let you know.',
        day: 2,
        read: true,
        talk: 'concession',
      ),
    );
    await _open(tester, mailbox, brightness);
    await _message(
      tester,
      'Re: MAM2000W concession and the tutorial group for the second half of the semester',
    );
    await tester.tap(find.text('Rest of the conversation'));
    await _settle(tester);
    await tester.tap(find.text('Student').last);
    await _settle(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-conversation-$look');
    await mailbox.close(tester);
  });

  galleryTest('read only', (tester, brightness, look) async {
    final mailbox = _Mailbox()..scopes = 'Mail.Read User.Read';
    await _open(tester, mailbox, brightness);
    await shoot(tester, 'mail-readonly-inbox-$look');
    await _message(tester, 'CSC2002S practical test moves to Scilab D');
    await shoot(tester, 'mail-readonly-message-$look');
    await tester.pageBack();
    await _settle(tester);
    await tester.tap(find.byTooltip('Mail options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('What Ridge can do here'));
    await _settle(tester);
    await shoot(tester, 'mail-access-$look');
    await mailbox.close(tester);
  });

  galleryTest('outlook web', (tester, brightness, look) async {
    final mailbox = _Mailbox();
    await tester.runAsync(() => mailbox.portal.restore());
    await pumpGallery(
      tester,
      OutlookWebPage(portal: mailbox.portal, connection: mailbox.client),
      brightness: brightness,
      settle: false,
    );
    await shoot(tester, 'mail-connect-$look');
    await mailbox.close(tester);
  });

  galleryTest('small and large', (tester, brightness, look) async {
    var mailbox = _Mailbox(long: true);
    await _open(tester, mailbox, brightness, size: smallPhone, textScale: 1.5);
    await shoot(tester, 'mail-small-inbox-$look');
    await tester.tap(find.byTooltip('Search mail'));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-small-search-$look');
    await tester.tap(find.byTooltip('Close mail search'));
    await tester.pumpAndSettle();
    await _message(tester, 'CSC2002S practical test moves to Scilab D');
    await shoot(tester, 'mail-small-message-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-small-message-body-$look');
    await mailbox.close(tester);

    mailbox = _Mailbox();
    await _open(tester, mailbox, brightness, size: tablet);
    await shoot(tester, 'mail-tablet-inbox-$look');
    await mailbox.close(tester);
  });

  // The pages are built before the visit, so the session is restored inside it.
  late _Mailbox devices;
  Widget inbox() {
    devices = _Mailbox(long: true);
    return OutlookPage(portal: devices.portal, client: devices.client);
  }

  Future<void> signIn(WidgetTester tester) async {
    await _settle(tester);
    await _settle(tester);
    expect(find.byType(RidgeMailRow), findsWidgets);
  }

  galleryDeviceTest(
    'mail-inbox',
    inbox,
    visit: (tester, device) => signIn(tester),
  );
  galleryDeviceTest(
    'mail-reading',
    inbox,
    visit: (tester, device) async {
      await signIn(tester);
      await tester.tap(find.byType(RidgeMailRow).first);
      await _settle(tester);
      expect(find.text('Naledi Mokoena'), findsWidgets);
    },
  );
  galleryDeviceTest(
    'mail-newsletter',
    inbox,
    visit: (tester, device) async {
      await signIn(tester);
      await tester.scrollUntilVisible(
        find.text('This week at UCT'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      // Found is not yet on screen: the list builds a little ahead.
      await tester.ensureVisible(find.text('This week at UCT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This week at UCT'));
      await _settle(tester);
      expect(find.byType(MailHtmlView), findsOneWidget);
    },
  );
  galleryDeviceTest(
    'mail-selecting',
    inbox,
    visit: (tester, device) async {
      await signIn(tester);
      await tester.longPress(find.byType(RidgeMailRow).first);
      await _settle(tester);
      expect(find.text('1 selected'), findsWidgets);
    },
  );
}
