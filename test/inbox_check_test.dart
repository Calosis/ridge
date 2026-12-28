import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/features/mail/inbox_check.dart';
import 'package:ridge/features/mail/mail_glance.dart';

import 'mail_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMailbox box;
  late DateTime now;
  late InboxCheck check;

  int? unread() => MailGlance.of(box.portal).value?.unread;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    now = DateTime.utc(2026, 10, 14, 8);
    box = FakeMailbox()
      ..add('a')
      ..add('b')
      ..add('read', read: true)
      ..add('elsewhere', folder: 'courses');
    check = InboxCheck(box.portal, client: box.client, now: () => now);
  });
  tearDown(() {
    check.dispose();
    box.close();
  });

  test('knows the number without anybody opening Mail', () async {
    await box.portal.restore();
    await check.refresh();

    expect(unread(), 2);
    expect(box.calls, ['GET /mailFolders/inbox']);
    // Two numbers would do, one is enough. Nothing of a message is asked for.
    expect(box.requests.single.url.queryParameters, {
      r'$select': 'unreadItemCount',
    });
  });

  test('leaves Outlook alone without a UCT session', () async {
    await check.refresh(asked: true);
    expect(box.requests, isEmpty);
    expect(unread(), isNull);
  });

  test('asks again after two minutes, or when the student does', () async {
    await box.portal.restore();
    await Future.wait([check.refresh(), check.refresh()]);
    now = now.add(const Duration(seconds: 90));
    await check.refresh();
    expect(box.requests, hasLength(1));

    box.add('c');
    await check.refresh(asked: true);
    expect(box.requests, hasLength(2));
    expect(unread(), 3);

    box.add('d');
    now = now.add(const Duration(minutes: 3));
    await check.refresh();
    expect(unread(), 4);
  });

  test('does not keep asking a mailbox it may not see', () async {
    box.intercept = (_) => mailJson({}, 403);
    await box.portal.restore();
    await check.refresh();
    now = now.add(const Duration(hours: 1));
    await check.refresh();
    expect(box.requests, hasLength(1));
    expect(unread(), isNull);

    // Connected since then.
    box.intercept = null;
    await check.refresh(asked: true);
    expect(unread(), 2);
  });

  test('a failure keeps the last number and is tried again', () async {
    await box.portal.restore();
    await check.refresh();
    box
      ..add('c')
      ..intercept = (_) => throw http.ClientException('No network');
    now = now.add(const Duration(minutes: 3));
    await check.refresh();
    expect(unread(), 2);

    box.intercept = null;
    await check.refresh();
    expect(unread(), 3);
  });

  test('a number that Outlook leaves out is not zero', () async {
    box.intercept = (_) => mailJson({'id': 'folder-inbox'});
    await box.portal.restore();
    await check.refresh();
    expect(unread(), isNull);
  });

  test('an answer for the student before is thrown away', () async {
    final late = Completer<void>();
    box.intercept = (request) async {
      final answer = box.handle(request);
      await late.future;
      return answer;
    };
    await box.portal.restore();
    final first = check.refresh();
    await pumpEventQueue();
    expect(box.requests, hasLength(1));

    box
      ..intercept = null
      ..person = 456
      ..messages.clear()
      ..add('x');
    await box.portal.restore();
    await check.refresh();
    expect(unread(), 1);

    late.complete();
    await first;
    expect(unread(), 1);
  });

  group('While Mail is open', () {
    test('it counts for itself', () async {
      await box.portal.restore();
      final glance = MailGlance.writer(box.portal)..opened();
      await check.refresh(asked: true);
      expect(box.requests, isEmpty);

      glance.closed();
      await check.refresh();
      expect(unread(), 2);
    });

    test('an answer from before knows less than Mail', () async {
      final late = Completer<void>();
      box.intercept = (request) async {
        final answer = box.handle(request);
        await late.future;
        return answer;
      };
      await box.portal.restore();
      final running = check.refresh();
      await pumpEventQueue();

      // Opened, read and closed again before the first answer came.
      final generation = box.portal.generation;
      final glance = MailGlance.writer(box.portal)
        ..opened()
        ..counted(2, generation: generation)
        ..changed(-1, generation: generation)
        ..closed();
      late.complete();
      await running;
      expect(glance.value?.unread, 1);
    });
  });
}
