import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/mail/compose/mail_compose.dart';

import '../mail_fixture.dart';
import 'gallery.dart';

const _original = '''<html><body><p>Hi everyone,</p>
<p>Can we meet on Thursday to divide the last part of the project? I have booked a room in the library from 14:00.</p>
<p>Please bring what you have so far, even when it is not finished.</p><p>Thandeka</p></body></html>''';

const _text =
    'Hi Thandeka,\n\nThursday at 14:00 works for me. I have finished the '
    'parser and most of the tests, so I can take the report as well.\n\n'
    'My notes are attached.\n\nAmahle';

FakeMailbox _mailbox({String? scopes = mailAll}) => FakeMailbox(scopes: scopes)
  ..add(
    'meeting',
    name: 'Thandeka Ndlovu',
    address: 'thandeka.ndlovu@example.test',
    subject: 'Project meeting on Thursday',
    body: _original,
    to: [
      mailPerson('Test Student', 'student@example.test'),
      mailPerson('Naledi Mokoena', 'naledi.mokoena@example.test'),
      mailPerson('Sipho Dube', 'sipho.dube@example.test'),
    ],
    cc: [
      mailPerson('Dr Anele van der Merwe-Hendricks', 'anele.vdm@example.test'),
    ],
  )
  ..add('b', name: 'Naledi Mokoena', address: 'naledi.mokoena@example.test')
  ..add('c', name: 'Natasha Adams', address: 'natasha.adams@example.test');

/// Somewhere to open the page from.
class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) => const Scaffold();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _open(
  WidgetTester tester,
  FakeMailbox box,
  MailIntent intent,
) async {
  await tester.runAsync(box.open);
  addTearDown(box.close);
  unawaited(
    openMailCompose(
      tester.element(find.byType(_Host)),
      client: box.client,
      intent: intent,
      onWeb: (_) {},
      loaded: [for (final id in box.messages.keys) box.message(id)],
      me: 'student@example.test',
    ),
  );
  await _settle(tester);
}

/// Covers as much as a keyboard does on such a screen.
void _keyboard(WidgetTester tester) {
  final view = tester.view;
  final height = view.physicalSize.height / view.devicePixelRatio;
  final covered = height < 480 ? height * .48 : height * .4;
  view
    ..viewInsets = FakeViewPadding(bottom: covered * view.devicePixelRatio)
    ..padding = FakeViewPadding(
      left: view.padding.left,
      top: view.padding.top,
      right: view.padding.right,
    );
}

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  ),
  matching: find.byType(TextField),
);

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(_field(label));
  await tester.enterText(_field(label), text);
  await tester.pumpAndSettle();
}

Future<void> _address(WidgetTester tester, String value) async {
  await _type(tester, 'To, recipients', value);
  await tester.testTextInput.receiveAction(TextInputAction.next);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadGalleryFonts);
  setUp(() => mailComposeReady = true);

  // A caret that blinks would never settle, and never look the same twice.
  setUp(() => EditableText.debugDeterministicCursor = true);
  tearDown(() => EditableText.debugDeterministicCursor = false);

  galleryDeviceTest(
    'mail-compose-new',
    () => const _Host(),
    visit: (tester, device) async {
      await _open(tester, _mailbox(), const MailIntent.write());
    },
  );

  galleryDeviceTest(
    'mail-compose-suggest',
    () => const _Host(),
    visit: (tester, device) async {
      await _open(tester, _mailbox(), const MailIntent.write());
      _keyboard(tester);
      await _address(tester, 'sipho.dube@example.test');
      await _type(tester, 'To, recipients', 'na');
    },
  );

  galleryDeviceTest(
    'mail-compose-answer',
    () => const _Host(),
    visit: (tester, device) async {
      final box = _mailbox();
      FilePickerPlatform.instance = FakeFilePicker([
        FakeFile('Parser notes, second draft.pdf', 482000),
      ]);
      await _open(tester, box, MailIntent.replyAll(box.message('meeting')));
      await _type(tester, 'Message', _text);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == 'Add a file',
        ),
      );
      await _settle(tester);
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, 2000),
      );
      await tester.pumpAndSettle();
    },
  );

  galleryDeviceTest(
    'mail-compose-typing',
    () => const _Host(),
    visit: (tester, device) async {
      final box = _mailbox();
      await _open(tester, box, MailIntent.reply(box.message('meeting')));
      _keyboard(tester);
      await _type(tester, 'Message', _text);
    },
  );

  galleryDeviceTest(
    'mail-compose-unsure',
    () => const _Host(),
    visit: (tester, device) async {
      final box = _mailbox();
      await _open(tester, box, MailIntent.reply(box.message('meeting')));
      await _type(tester, 'Message', 'Thursday works for me.');
      box.intercept = (r) => r.url.path.endsWith('/send')
          ? throw http.ClientException('Connection reset')
          : null;
      await tester.tap(find.text('Send'));
      await _settle(tester);
    },
  );

  galleryTest('details', (tester, brightness, look) async {
    Future<void> start(FakeMailbox box, MailIntent intent) async {
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(tester, const _Host(), brightness: brightness);
      await _open(tester, box, intent);
    }

    // The end of a long answer, with the original open.
    var box = _mailbox();
    FilePickerPlatform.instance = FakeFilePicker([
      FakeFile('Parser notes, second draft.pdf', 482000),
      FakeFile('Interview recording.m4a', 9400000),
    ]);
    await start(box, MailIntent.replyAll(box.message('meeting')));
    await _type(tester, 'Message', _text);
    await tester.tap(
      find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Add a file'),
    );
    await _settle(tester);
    await shoot(tester, 'mail-compose-too-large-$look');
    await tester.ensureVisible(find.text('Thandeka Ndlovu wrote'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thandeka Ndlovu wrote'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-compose-end-$look');

    // Somebody chosen, and an address that is not one.
    box = _mailbox();
    await start(box, MailIntent.replyAll(box.message('meeting')));
    await _type(tester, 'To, recipients', 'thando@uct');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Naledi Mokoena'));
    await tester.pumpAndSettle();
    await shoot(tester, 'mail-compose-people-$look');

    // Doubts before sending.
    box = _mailbox();
    await start(box, const MailIntent.write());
    await _address(tester, 'sipho.dube@example.test');
    await _type(tester, 'Message', 'My essay is attached.');
    await tester.tap(find.text('Send'));
    await _settle(tester);
    await shoot(tester, 'mail-compose-doubt-$look');

    // Refused, and only Outlook web helps.
    box = _mailbox();
    await start(box, MailIntent.reply(box.message('meeting')));
    await _type(tester, 'Message', 'Thursday works for me.');
    box.intercept = (r) =>
        r.url.path.endsWith('/send') ? mailJson({}, 403) : null;
    await tester.tap(find.text('Send'));
    await _settle(tester);
    await shoot(tester, 'mail-compose-refused-$look');

    // Sending only: nothing is kept.
    box = _mailbox(scopes: 'Mail.Read Mail.Send');
    await start(box, MailIntent.reply(box.message('meeting')));
    await shoot(tester, 'mail-compose-memory-$look');

    // While Outlook has it.
    box = _mailbox();
    await start(box, MailIntent.reply(box.message('meeting')));
    await _type(tester, 'Message', 'Thursday works for me.');
    final gate = Completer<http.Response?>();
    box.intercept = (_) => gate.future;
    await tester.tap(find.text('Send'));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot(tester, 'mail-compose-sending-$look');
    gate.complete(null);
    await _settle(tester);
    await shoot(tester, 'mail-compose-sent-$look');
  });

  galleryTest('sheets', (tester, brightness, look) async {
    for (final (name, scopes) in [
      ('all', 'Mail.ReadWrite Mail.Send User.Read'),
      ('read', 'Mail.Read User.Read'),
      ('silent', null),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(tester, const _Host(), brightness: brightness);
      final box = _mailbox(scopes: scopes);
      await tester.runAsync(box.open);
      addTearDown(box.close);
      unawaited(showMailAccess(tester.element(find.byType(_Host)), box.client));
      await _settle(tester);
      await shoot(tester, 'mail-access-$name-$look');
    }

    await tester.pumpWidget(const SizedBox());
    await pumpGallery(tester, const _Host(), brightness: brightness);
    final box = _mailbox();
    for (final (id, subject, at) in [
      ('x', 'Re: Project meeting on Thursday', '2026-10-14T07:58:00Z'),
      ('y', 'Tutorial swap', '2026-10-13T12:10:00Z'),
      ('z', '', '2026-10-09T09:00:00Z'),
    ]) {
      box.add(
        id,
        folder: 'sentitems',
        subject: subject,
        at: at,
        to: [mailPerson('Thandeka Ndlovu', 'thandeka.ndlovu@example.test')],
      );
    }
    await _open(tester, box, MailIntent.reply(box.message('meeting')));
    await _type(tester, 'Message', 'Thursday works for me.');
    box.intercept = (r) => r.url.path.endsWith('/send')
        ? throw http.ClientException('Connection reset')
        : null;
    await tester.tap(find.text('Send'));
    await _settle(tester);
    await tester.tap(find.text('Look in Sent Items'));
    await _settle(tester);
    await shoot(tester, 'mail-compose-sent-items-$look');
  });
}
