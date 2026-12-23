import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/data/mail/mail_writing.dart';
import 'package:ridge/features/mail/compose/mail_compose.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'mail_fixture.dart';

void main() {
  late FakeMailbox box;
  late FakeFilePicker picker;

  /// Where compose was left, and what Outlook web was asked to open.
  late List<MailComposed?> results;
  late List<String?> web;

  setUp(() {
    picker = FakeFilePicker();
    FilePickerPlatform.instance = picker;
    mailComposeReady = true;
    results = [];
    web = [];
  });

  /// Answers travel through real asynchronous code.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> open(
    WidgetTester tester,
    MailIntent Function(FakeMailbox box) intent, {
    String? scopes = mailAll,
    void Function(FakeMailbox box)? before,
  }) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    box = FakeMailbox(scopes: scopes)..add('a', attachments: false);
    before?.call(box);
    await tester.runAsync(box.open);
    addTearDown(box.close);
    final loaded = [for (final id in box.messages.keys) box.message(id)];
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: GestureDetector(
                onTap: () async => results.add(
                  await openMailCompose(
                    context,
                    client: box.client,
                    intent: intent(box),
                    onWeb: web.add,
                    loaded: loaded,
                    me: 'student@example.test',
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await settle(tester);
  }

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == label,
    ),
    matching: find.byType(TextField),
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(
      find
          .byWidgetPredicate((w) => w is Tooltip && w.message == label)
          .hitTestable(),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).hitTestable().last);
    await settle(tester);
  }

  Future<void> address(WidgetTester tester, String value) async {
    await type(tester, 'To, recipients', value);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
  }

  Map<String, dynamic> sent() => box.inFolder('sentitems').single;

  testWidgets('A new message is saved while it is written, and sent once', (
    tester,
  ) async {
    await open(tester, (_) => const MailIntent.write());
    expect(find.text('New message'), findsWidgets);
    expect(box.requests, isEmpty);

    await address(tester, 'thandeka@example.test');
    await type(tester, 'Subject', 'Project meeting');
    await type(tester, 'Message', 'Shall we meet at 14:00?\n\nThanks');
    expect(box.requests, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(box.writes, ['POST /messages']);
    expect(find.text('Saved in Drafts'), findsOneWidget);

    await type(tester, 'Message', 'Shall we meet at 15:00?');
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    final draft = box.inFolder('drafts').single['id'];
    expect(box.writes.last, 'PATCH /messages/$draft');

    await tap(tester, 'Send');
    expect(box.writes.where((w) => w.endsWith('/send')), hasLength(1));
    expect(box.writes, hasLength(3));
    expect(sent()['subject'], 'Project meeting');
    expect(sent()['toRecipients'], [
      {
        'emailAddress': {'address': 'thandeka@example.test'},
      },
    ]);
    expect(sent()['body']['content'], mailBody('Shall we meet at 15:00?'));
    expect(results, [MailComposed.sent]);
    expect(find.text('Sent'), findsOneWidget);
  });

  testWidgets('An answer keeps the original exactly as Outlook quotes it', (
    tester,
  ) async {
    await open(tester, (box) => MailIntent.reply(box.message('a')));
    expect(find.text('Naledi Mokoena'), findsOneWidget);
    expect(find.text('Naledi Mokoena wrote'), findsOneWidget);
    await tap(tester, 'Naledi Mokoena wrote');
    expect(find.text('See you at 14:00.'), findsOneWidget);

    await type(tester, 'Message', 'See you there');
    await tap(tester, 'Send');
    final id = box.writes[0] == 'POST /messages/a/createReply'
        ? box.writes[1].split('/').last
        : '';
    expect(box.writes, [
      'POST /messages/a/createReply',
      'PATCH /messages/$id',
      'POST /messages/$id/send',
    ]);
    final body = sent()['body']['content'] as String;
    expect(
      body.replaceFirst(mailTextToHtml('See you there'), ''),
      '<html><head><meta charset="utf-8"></head><body dir="ltr"><hr>'
      '<div id="divRplyFwdMsg">From: Naledi Mokoena</div>'
      '<blockquote>Practical test venue, as Outlook  quotes it</blockquote>'
      '</body></html>',
    );
    expect(sent()['subject'], 'Re: Practical test venue');
    expect(results, [MailComposed.sent]);
  });

  testWidgets('Reply to all leaves the student out', (tester) async {
    await open(
      tester,
      (box) => MailIntent.replyAll(box.message('a')),
      before: (box) => box.add(
        'a',
        to: [
          mailPerson('Test Student', 'student@example.test'),
          mailPerson('Thandeka Ndlovu', 'thandeka@example.test'),
        ],
        cc: [mailPerson('Sipho Dube', 'sipho@example.test')],
      ),
    );
    expect(find.text('Thandeka Ndlovu'), findsOneWidget);
    expect(find.text('Sipho Dube'), findsOneWidget);
    expect(find.text('Test Student'), findsNothing);
    await type(tester, 'Message', 'Fine by me');
    await tap(tester, 'Send');
    expect(box.writes.first, 'POST /messages/a/createReplyAll');
    expect(sent()['ccRecipients'], hasLength(1));
  });

  testWidgets('A forwarded message brings its files, minus one', (
    tester,
  ) async {
    Map<String, dynamic> file(String id, String name, {bool inline = false}) =>
        {
          'id': id,
          'name': name,
          'contentType': 'application/pdf',
          'size': 2048,
          'isInline': inline,
        };
    await open(
      tester,
      (box) => MailIntent.forward(box.message('a')),
      before: (box) {
        box.add('a', attachments: true);
        box.files['a'] = [
          file('1', 'brief.pdf'),
          file('2', 'marks.pdf'),
          file('3', 'logo.png', inline: true),
        ];
      },
    );
    expect(find.text('brief.pdf'), findsOneWidget);
    expect(find.text('logo.png'), findsNothing);
    expect(box.writes, isEmpty);

    await press(tester, 'Remove marks.pdf');
    expect(find.text('marks.pdf'), findsNothing);
    final draft = box.inFolder('drafts').single['id'];
    expect(box.writes, [
      'POST /messages/a/createForward',
      'DELETE /messages/$draft/attachments/copy-2',
    ]);
    await address(tester, 'thandeka@example.test');
    await tap(tester, 'Send');
    // Nothing written is normal for a forward, so nobody asks.
    expect(results, [MailComposed.sent]);
  });

  group('Who it goes to', () {
    testWidgets('is suggested, pasted, checked and removed', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await type(tester, 'To, recipients', 'nal');
      await tap(tester, 'naledi@example.test');
      expect(find.text('Naledi Mokoena'), findsOneWidget);

      await type(
        tester,
        'To, recipients',
        'Sipho <sipho@example.test>, b@example.test;',
      );
      expect(find.text('Sipho'), findsOneWidget);
      expect(find.text('b@example.test'), findsOneWidget);

      await address(tester, 'not an address');
      expect(find.textContaining('isn’t a complete email'), findsOneWidget);
      await tap(tester, 'Send');
      expect(box.writes, isEmpty);

      await type(tester, 'To, recipients', '');
      expect(find.textContaining('isn’t a complete email'), findsNothing);
      await tap(tester, 'Sipho');
      expect(find.text('sipho@example.test'), findsOneWidget);
      await press(tester, 'Remove Sipho');
      expect(find.text('sipho@example.test'), findsNothing);

      // Backspace points first, then removes.
      await tester.tap(field('To, recipients'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(find.text('b@example.test'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(find.text('b@example.test'), findsNothing);
      expect(find.text('Naledi Mokoena'), findsOneWidget);
    });

    testWidgets('can be a student number', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await type(tester, 'To, recipients', 'NDLTHA004');
      await tap(tester, 'ndltha004@myuct.ac.za');
      expect(find.text('ndltha004@myuct.ac.za'), findsOneWidget);
    });

    testWidgets('has to be somebody', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await type(tester, 'Message', 'Hello');
      await tap(tester, 'Send');
      expect(find.textContaining('Add at least one person'), findsOneWidget);
      expect(box.writes.where((w) => w.endsWith('/send')), isEmpty);
    });

    testWidgets('can be Cc and Bcc', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await press2(tester, 'Cc, Bcc');
      await type(tester, 'Bcc, copies', 'c@example.test,');
      await type(tester, 'Subject', 'Hello');
      await type(tester, 'Message', 'Hello');
      await tap(tester, 'Send');
      expect(sent()['bccRecipients'], hasLength(1));
      expect(sent()['toRecipients'], isEmpty);
    });
  });

  testWidgets('Asks about a missing subject and a missing file', (
    tester,
  ) async {
    await open(tester, (_) => const MailIntent.write());
    await address(tester, 'thandeka@example.test');
    await type(tester, 'Message', 'My essay is attached.');
    await tap(tester, 'Send');
    expect(find.text('Send it like this?'), findsOneWidget);
    expect(
      find.textContaining('no subject. You mention an attachment'),
      findsOneWidget,
    );
    await tap(tester, 'Keep writing');
    expect(box.writes.where((w) => w.endsWith('/send')), isEmpty);

    await type(tester, 'Subject', 'Essay');
    await tap(tester, 'Send');
    expect(find.text('Send without a file?'), findsOneWidget);
    await tap(tester, 'Send anyway');
    expect(results, [MailComposed.sent]);
  });

  group('Files', () {
    testWidgets('go straight into the draft, unless they are too large', (
      tester,
    ) async {
      await open(tester, (_) => const MailIntent.write());
      final film = FakeFile('film.mp4', MailLimits.file);
      picker.files = [FakeFile('essay.pdf', 1200), film, FakeFile('empty', 0)];
      await press(tester, 'Add a file');
      expect(find.text('essay.pdf'), findsOneWidget);
      expect(find.text('film.mp4'), findsNothing);
      expect(film.read, isFalse);
      expect(find.textContaining('film.mp4 is too big.'), findsOneWidget);
      expect(find.textContaining('empty is empty'), findsOneWidget);
      expect(picker.cleared, 1);

      final draft = box.inFolder('drafts').single['id'];
      expect(box.writes, [
        'POST /messages',
        'POST /messages/$draft/attachments',
      ]);
      await press(tester, 'Remove essay.pdf');
      expect(box.writes.last, startsWith('DELETE /messages/$draft'));
      expect(box.files[draft], isEmpty);
    });

    testWidgets('that did not arrive hold back sending until resolved', (
      tester,
    ) async {
      await open(tester, (_) => const MailIntent.write());
      box.intercept = (r) =>
          r.url.path.endsWith('/attachments') ? mailJson({}, 500) : null;
      picker.files = [FakeFile('essay.pdf', 1200)];
      await press(tester, 'Add a file');
      expect(
        find.text('Not saved. Outlook didn’t accept that change.'),
        findsOneWidget,
      );

      await address(tester, 'thandeka@example.test');
      await type(tester, 'Subject', 'Essay');
      await tap(tester, 'Send');
      expect(find.textContaining('essay.pdf isn’t ready'), findsOneWidget);
      expect(box.writes.where((w) => w.endsWith('/send')), isEmpty);

      box.intercept = null;
      await press(tester, 'Try essay.pdf again');
      await tap(tester, 'Send');
      expect(results, [MailComposed.sent]);
    });
  });

  group('Leaving', () {
    testWidgets('untouched leaves nothing behind', (tester) async {
      await open(tester, (box) => MailIntent.reply(box.message('a')));
      await press(tester, 'Close');
      expect(results, [null]);
      expect(box.requests, isEmpty);
    });

    testWidgets('saves a draft, which can be discarded', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await type(tester, 'Message', 'Later');
      await press(tester, 'Close');
      expect(results, [MailComposed.saved]);
      expect(box.inFolder('drafts'), hasLength(1));
      await tap(tester, 'Discard');
      expect(box.inFolder('drafts'), isEmpty);
      expect(box.inFolder('deleteditems'), hasLength(1));
    });

    testWidgets('with the back gesture does the same', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await type(tester, 'Message', 'Later');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(results, [MailComposed.saved]);
    });

    testWidgets('warns when the draft could not be saved', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      box.intercept = (_) => mailJson({}, 500);
      await type(tester, 'Message', 'Later');
      await press(tester, 'Close');
      expect(find.text('Leave without saving?'), findsOneWidget);
      await tap(tester, 'Keep writing');
      expect(find.text('Your last changes aren’t saved'), findsOneWidget);
      box.intercept = null;
      await tap(tester, 'Try again');
      expect(find.text('Your last changes aren’t saved'), findsNothing);
      expect(box.inFolder('drafts'), hasLength(1));
    });

    testWidgets('the app saves at once', (tester) async {
      await open(tester, (_) => const MailIntent.write());
      await type(tester, 'Message', 'Later');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      expect(box.writes, ['POST /messages']);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
    });
  });

  group('Without an answer to sending', () {
    Future<void> unsure(WidgetTester tester, {String? scopes = mailAll}) async {
      await open(tester, (_) => const MailIntent.write(), scopes: scopes);
      await address(tester, 'thandeka@example.test');
      await type(tester, 'Subject', 'Essay');
      await type(tester, 'Message', 'Here it is');
      box.intercept = (r) => r.url.path.contains(RegExp('/(send|sendMail)\$'))
          ? throw http.ClientException('Connection reset')
          : null;
      await tap(tester, 'Send');
      expect(find.text('This may have been sent'), findsOneWidget);
      expect(find.text('Send'), findsNothing);
    }

    testWidgets('nothing is sent again by itself', (tester) async {
      await unsure(tester);
      await tester.pump(const Duration(minutes: 10));
      expect(box.writes.where((w) => w.endsWith('/send')), hasLength(1));

      box.intercept = null;
      await tap(tester, 'Look in Sent Items');
      expect(box.calls.last, 'GET /mailFolders/sentitems/messages');
      expect(find.text('Nothing sent yet'), findsOneWidget);
      await press(tester, 'Close');
      await press(tester, 'Close');
      expect(results, [MailComposed.unsure]);
      expect(box.writes.where((w) => w.endsWith('/send')), hasLength(1));
    });

    testWidgets('sending again is asked first, and only while it is a draft', (
      tester,
    ) async {
      await unsure(tester);
      box.intercept = null;
      await tap(tester, 'Send again');
      expect(find.text('Send it again?'), findsOneWidget);
      await tap(tester, 'Send again');
      expect(box.writes.where((w) => w.endsWith('/send')), hasLength(2));
      expect(results, [MailComposed.sent]);
      expect(box.inFolder('sentitems'), hasLength(1));
    });

    testWidgets('a draft that has left is not sent twice', (tester) async {
      await unsure(tester);
      // Outlook had sent it after all.
      box.intercept = null;
      box.handle(
        http.Request(
          'POST',
          Uri.parse(
            'https://graph.microsoft.com/v1.0/me/messages/'
            '${box.inFolder('drafts').single['id']}/send',
          ),
        ),
      );
      final before = box.writes.length;
      await tap(tester, 'Send again');
      await tap(tester, 'Send again');
      expect(box.writes, hasLength(before));
      expect(find.text('It has most likely been sent'), findsOneWidget);
      expect(find.text('Send again'), findsNothing);
      expect(box.inFolder('sentitems'), hasLength(1));
    });

    testWidgets('it is the same without drafts', (tester) async {
      await unsure(tester, scopes: 'Mail.Read Mail.Send');
      expect(box.writes, ['POST /sendMail']);
    });
  });

  group('What the mailbox allows', () {
    testWidgets('decides who writes: Ridge or Outlook web', (tester) async {
      for (final scopes in ['Mail.Read', 'Mail.ReadWrite', null]) {
        await open(
          tester,
          (box) => MailIntent.reply(box.message('a')),
          scopes: scopes,
        );
        expect(web.last, 'https://outlook.office.com/mail/id/a');
        expect(find.text('Reply'), findsNothing);
      }
      await open(
        tester,
        (_) => const MailIntent.write(
          to: [MailPerson(address: 'thandeka@example.test')],
        ),
        scopes: 'Mail.Read',
      );
      expect(
        web.last,
        'https://outlook.office.com/mail/deeplink/compose?to=thandeka%40example.test',
      );
      expect(results, everyElement(isNull));
      expect(box.requests, isEmpty);
    });

    testWidgets('sending only: nothing is saved, and it says so', (
      tester,
    ) async {
      await open(
        tester,
        (_) => const MailIntent.write(),
        scopes: 'Mail.Read Mail.Send',
      );
      expect(
        find.text('Ridge can’t save drafts in this mailbox'),
        findsOneWidget,
      );
      await address(tester, 'thandeka@example.test');
      await type(tester, 'Subject', 'Essay');
      await type(tester, 'Message', 'My essay is attached.');
      picker.files = [FakeFile('essay.pdf', 3)];
      await press(tester, 'Add a file');
      await tester.pump(const Duration(seconds: 30));
      expect(box.requests, isEmpty);

      await press(tester, 'Close');
      expect(find.text('Leave without sending?'), findsOneWidget);
      await tap(tester, 'Keep writing');
      await tap(tester, 'Send');
      expect(box.writes, ['POST /sendMail']);
      final message = FakeMailbox.body(box.requests.single)['message'];
      expect(message['attachments'], [
        {
          '@odata.type': '#microsoft.graph.fileAttachment',
          'name': 'essay.pdf',
          'contentType': 'application/pdf',
          'contentBytes': base64Encode([0, 0, 0]),
        },
      ]);
      expect(message['body']['content'], mailBody('My essay is attached.'));
    });

    testWidgets('sending only: an answer quotes the original itself', (
      tester,
    ) async {
      await open(
        tester,
        (box) => MailIntent.reply(box.message('a')),
        scopes: 'Mail.Read Mail.Send',
      );
      await type(tester, 'Message', 'See you there');
      await press(tester, 'Add a file');
      expect(
        find.textContaining('You can’t add files to a reply here.'),
        findsOneWidget,
      );
      await tap(tester, 'Send');
      expect(box.writes, ['POST /messages/a/reply']);
      final body =
          FakeMailbox.body(box.requests.single)['message']['body']['content']
              as String;
      expect(body.indexOf('See you there'), lessThan(body.indexOf('From:')));
      expect(body, contains('<p>See you at <b>14:00</b>.</p>'));
    });

    testWidgets('a refusal at the last moment moves it to Outlook web', (
      tester,
    ) async {
      await open(tester, (box) => MailIntent.reply(box.message('a')));
      await type(tester, 'Message', 'See you there');
      box.intercept = (r) =>
          r.url.path.endsWith('/send') ? mailJson({}, 403) : null;
      await tap(tester, 'Send');
      expect(find.textContaining('doesn’t let Ridge send'), findsOneWidget);
      final draft = box.inFolder('drafts').single;
      expect(draft['body']['content'], contains('See you there'));
      await tap(tester, 'Open in Outlook');
      expect(web, [draft['webLink']]);
      expect(results, [MailComposed.saved]);
      expect(box.client.access.value.send, isFalse);
    });

    testWidgets('a refusal without drafts carries the words along', (
      tester,
    ) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(
        tester,
        (box) => MailIntent.reply(box.message('a')),
        scopes: 'Mail.Read Mail.Send',
      );
      await type(tester, 'Message', 'See you there');
      box.intercept = (_) => mailJson({}, 403);
      await tap(tester, 'Send');
      await tap(tester, 'Open in Outlook');
      expect(copied, ['See you there']);
      expect(web, ['https://outlook.office.com/mail/id/a']);
    });

    testWidgets('drafts that are refused after all go on in memory', (
      tester,
    ) async {
      await open(tester, (_) => const MailIntent.write());
      box.intercept = (r) =>
          r.url.path.endsWith('/messages') ? mailJson({}, 403) : null;
      picker.files = [FakeFile('essay.pdf', 3)];
      await press(tester, 'Add a file');
      expect(
        find.text('Ridge can’t save drafts in this mailbox'),
        findsOneWidget,
      );
      await address(tester, 'thandeka@example.test');
      await type(tester, 'Subject', 'Essay');
      await tap(tester, 'Send');
      expect(box.writes, ['POST /messages', 'POST /sendMail']);
      expect(
        FakeMailbox.body(box.requests.last)['message']['attachments'],
        hasLength(1),
      );
    });
  });

  group('A draft', () {
    testWidgets('goes on where it was left', (tester) async {
      await open(
        tester,
        (box) => MailIntent.draft(box.message('d')),
        before: (box) => box.messages['d'] = {
          ...box.add('d', subject: 'Essay', body: mailBody('First line\nmore')),
          'isDraft': true,
        },
      );
      expect(find.text('First line\nmore'), findsOneWidget);
      await type(tester, 'Message', 'Second try');
      await tap(tester, 'Send');
      expect(box.writes, ['PATCH /messages/d', 'POST /messages/d/send']);
      expect(sent()['body']['content'], mailBody('Second try'));
    });

    testWidgets('with formatting goes to Outlook web', (tester) async {
      await open(
        tester,
        (box) => MailIntent.draft(box.message('d')),
        before: (box) => box.messages['d'] = {
          ...box.add('d', body: '<p>Some <b>bold</b> words</p>'),
          'isDraft': true,
        },
      );
      expect(web, ['https://outlook.office.com/mail/id/d']);
      expect(results, [null]);
      expect(box.writes, isEmpty);
    });
  });

  testWidgets('An account change takes the page and the words away', (
    tester,
  ) async {
    await open(tester, (_) => const MailIntent.write());
    await address(tester, 'thandeka@example.test');
    await type(tester, 'Message', 'Private');
    final gate = Completer<http.Response?>();
    box.intercept = (_) => gate.future;
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(box.portal.signOut);
    await settle(tester);
    expect(find.text('Private'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
    expect(results, [null]);
    gate.complete(null);
    await settle(tester);
    expect(box.writes, ['POST /messages']);
  });

  testWidgets('An account change while sending does not send for the next', (
    tester,
  ) async {
    await open(tester, (_) => const MailIntent.write());
    await address(tester, 'thandeka@example.test');
    await type(tester, 'Subject', 'Essay');
    await type(tester, 'Message', 'Private');
    final gate = Completer<http.Response?>();
    box.intercept = (r) => r.method == 'POST' ? gate.future : null;
    await tester.tap(find.text('Send'));
    await tester.pump();
    await tester.runAsync(box.portal.signOut);
    gate.complete(null);
    await settle(tester);
    expect(box.writes, ['POST /messages']);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('Every control can be reached, named and read', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, (box) => MailIntent.replyAll(box.message('a')));
    picker.files = [FakeFile('essay.pdf', 1200)];
    await press(tester, 'Add a file');
    await type(tester, 'Message', 'Fine by me');
    // 44 px, which is what Ridge's own round buttons have.
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(find.bySemanticsLabel('Add someone to To'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Naledi Mokoena, naledi@example.test'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  /// Like [settle], for when dots on the screen keep moving.
  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('Leaving while a file is on its way asks first', (tester) async {
    await open(tester, (_) => const MailIntent.write());
    final gate = Completer<http.Response?>();
    box.intercept = (r) =>
        r.url.path.endsWith('/attachments') ? gate.future : null;
    picker.files = [FakeFile('essay.pdf', 1200)];
    await tester.tap(find.byTooltip('Add a file'));
    await wait(tester);
    expect(find.textContaining('Adding'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await wait(tester);
    expect(find.text('Leave before it is added?'), findsOneWidget);
    await tester.tap(find.text('Wait'));
    await wait(tester);
    gate.complete(null);
    await settle(tester);
    await press(tester, 'Close');
    expect(results, [MailComposed.saved]);
    expect(box.files.values.single, hasLength(1));
  });

  testWidgets('Nobody leaves while it is being sent, and it is sent once', (
    tester,
  ) async {
    await open(tester, (_) => const MailIntent.write());
    await address(tester, 'thandeka@example.test');
    await type(tester, 'Subject', 'Essay');
    await type(tester, 'Message', 'Here it is');
    final gate = Completer<http.Response?>();
    box.intercept = (r) => r.url.path.endsWith('/send') ? gate.future : null;
    await tester.tap(find.text('Send'));
    await wait(tester);
    int sends() => box.writes.where((w) => w.endsWith('/send')).length;
    expect(sends(), 1);

    await tester.tap(find.byTooltip('Close'));
    await wait(tester);
    // The page underneath shows the toast too, out of sight.
    expect(find.textContaining('Still sending'), findsWidgets);
    await tester.binding.handlePopRoute();
    await wait(tester);
    expect(find.text('Sending'), findsOneWidget);
    expect(find.text('Here it is'), findsOneWidget);
    expect(results, isEmpty);
    expect(sends(), 1);

    gate.complete(null);
    await settle(tester);
    expect(results, [MailComposed.sent]);
    expect(find.text('Sent'), findsOneWidget);
    expect(sends(), 1);
    expect(box.inFolder('sentitems'), hasLength(1));
  });

  testWidgets('Moving to Outlook web waits until the draft is complete', (
    tester,
  ) async {
    await open(tester, (_) => const MailIntent.write());
    await type(tester, 'Message', 'First');
    picker.files = [
      FakeFile('essay.pdf', 1200),
      FakeFile('film.mp4', MailLimits.file),
    ];
    await press(tester, 'Add a file');
    await type(tester, 'Message', 'First and second');
    box.intercept = (r) => r.method == 'PATCH' ? mailJson({}, 500) : null;
    await tap(tester, 'Open in Outlook');
    expect(web, isEmpty);
    expect(find.text('First and second'), findsOneWidget);

    box.intercept = null;
    await tap(tester, 'Open in Outlook');
    final draft = box.inFolder('drafts').single;
    expect(draft['body']['content'], mailBody('First and second'));
    expect(web, [draft['webLink']]);
    expect(results, [MailComposed.saved]);
  });

  testWidgets('An earlier answer does not pass for the one just sent', (
    tester,
  ) async {
    await open(tester, (box) => MailIntent.reply(box.message('a')));
    await type(tester, 'Message', 'See you there');
    box.intercept = (r) => r.url.path.endsWith('/send')
        ? throw http.ClientException('Connection reset')
        : null;
    await tap(tester, 'Send');
    box
      ..intercept = null
      ..add(
        'old',
        folder: 'sentitems',
        subject: 'Re: Practical test venue',
        at: DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
      );
    await tap(tester, 'Look in Sent Items');
    final mark = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'This is your message',
    );
    expect(mark, findsNothing);
    box.add(
      'new',
      folder: 'sentitems',
      subject: 'Re: Practical test venue',
      at: DateTime.now().toUtc().toIso8601String(),
    );
    await tap(tester, 'Look again');
    expect(mark, findsOneWidget);
  });

  testWidgets('Switched off, everything goes to Outlook web', (tester) async {
    mailComposeReady = false;
    await open(tester, (box) => MailIntent.reply(box.message('a')));
    expect(web, ['https://outlook.office.com/mail/id/a']);
    expect(results, [null]);
    expect(box.requests, isEmpty);
  });

  testWidgets('The access sheet says what is allowed, never the token', (
    tester,
  ) async {
    final box = FakeMailbox(scopes: 'Mail.Read User.Read');
    await tester.runAsync(box.open);
    addTearDown(box.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () => showMailAccess(context, box.client),
            child: const Text('Access'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Access'));
    await tester.pumpAndSettle();
    expect(
      find.text('Use Outlook to archive, move, delete or flag.'),
      findsOneWidget,
    );
    // The names of permissions mean nothing to a student.
    expect(find.textContaining('Mail.Read'), findsNothing);
    expect(find.text('Ridge opens Outlook when you write.'), findsOneWidget);
    expect(find.textContaining('synthetic'), findsNothing);
    expect(find.textContaining('eyJ'), findsNothing);
  });
}

/// A control that is only words.
Future<void> press2(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}
