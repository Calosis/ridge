import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/data/mail/mail_actions.dart';

import 'mail_fixture.dart';

/// A page with one list, wired up the way the inbox is.
class _Page {
  _Page(this.box) {
    actions = MailActions(
      box.client,
      sync: (id, {read, flagged}) {
        for (final message in list.where((m) => m.id == id)) {
          message
            ..isRead = read ?? message.isRead
            ..isFlagged = flagged ?? message.isFlagged;
        }
      },
      onInboxUnread: (by) => unread += by,
    );
  }

  final FakeMailbox box;
  late final MailActions actions;
  List<MailMessage> list = const [];

  /// The number Today shows.
  int unread = 0;

  Future<void> load([String folder = 'inbox']) async {
    list = (await box.client.messages(folder: folder == '*' ? null : folder))
        .messages;
    actions.settle(list);
  }

  MailMessage operator [](String id) => list.singleWhere((m) => m.id == id);

  List<String> shown([String folder = 'inbox']) => [
    for (final message in list)
      if (actions.shows(message, folder)) message.id,
  ];

  ({int unread, int total}) count(String folder) {
    final found = actions.folders.singleWhere(
      (f) => f.id == FakeMailbox.folderId(folder),
    );
    return (unread: found.unread, total: found.total);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMailbox box;
  late _Page page;
  late MailActions actions;

  setUp(() async {
    box = FakeMailbox()
      ..add('a')
      ..add('b', read: true)
      ..add('c', flagged: true);
    await box.open();
    page = _Page(box);
    actions = page.actions;
    await actions.loadFolders();
    await page.load();
    box.requests.clear();
  });
  tearDown(() {
    actions.dispose();
    box.close();
  });

  /// Holds every change until the returned function lets it through.
  void Function([http.Response? answer]) hold() {
    final gate = Completer<http.Response?>();
    box.intercept = (r) => r.method == 'GET' ? null : gate.future;
    return ([answer]) {
      box.intercept = null;
      gate.complete(answer);
    };
  }

  test('Archiving shows at once, everywhere, before Outlook answers', () async {
    final release = hold();
    final change = actions.archive([page['a']], from: 'inbox');
    expect(change.label, 'Archived');
    expect(page.shown(), ['b', 'c']);
    expect(page.shown('*'), ['a', 'b', 'c']);
    expect(page.count('inbox'), (unread: 1, total: 2));
    expect(page.count('archive'), (unread: 1, total: 1));
    // Today counts what Outlook has accepted.
    expect(page.unread, 0);

    release();
    expect((await change.done).ok, isTrue);
    expect(page.unread, -1);
    expect(box.inFolder('archive'), hasLength(1));
    expect(page.count('inbox'), (unread: 1, total: 2));

    // Counting again on the server gives the same numbers.
    await actions.loadFolders();
    expect(page.count('inbox'), (unread: 1, total: 2));
    expect(page.count('archive'), (unread: 1, total: 1));
  });

  test('Undo brings it back to the same place, and in Outlook too', () async {
    final change = actions.archive([page['b']], from: 'inbox');
    await change.done;
    expect(page.shown(), ['a', 'c']);

    final undone = change.undo();
    expect(page.shown(), ['a', 'b', 'c']);
    expect((await undone.done).ok, isTrue);
    expect(box.inFolder('inbox'), hasLength(3));
    expect(box.inFolder('archive'), isEmpty);
    expect(page.count('inbox'), (unread: 2, total: 3));
    expect(page.unread, 0);
  });

  test('Undo while it is on its way waits its turn', () async {
    final release = hold();
    final change = actions.delete([page['a']], from: 'inbox');
    final undone = change.undo();
    expect(page.shown(), ['a', 'b', 'c']);
    await pumpEventQueue();
    expect(box.writes, hasLength(1));

    release();
    expect((await undone.done).ok, isTrue);
    expect(box.requests.map(FakeMailbox.body), [
      {'destinationId': 'deleteditems'},
      {'destinationId': 'folder-inbox'},
    ]);
    expect(box.inFolder('inbox'), hasLength(3));
  });

  test('A refusal puts everything back, and says so once', () async {
    final release = hold();
    final change = actions.archive([page['a']], from: 'inbox');
    await pumpEventQueue();
    release(mailJson({}, 500));
    final outcome = await change.done;
    expect(outcome.ok, isFalse);
    expect(outcome.failed.map((m) => m.id), ['a']);
    expect(outcome.message, 'That message didn’t move.');
    expect(page.shown(), ['a', 'b', 'c']);
    expect(page.count('inbox'), (unread: 2, total: 3));
    expect(page.unread, 0);

    // Undo after that asks Outlook for nothing.
    box.requests.clear();
    expect((await change.undo().done).ok, isTrue);
    expect(box.requests, isEmpty);

    expect((await outcome.retry!().done).ok, isTrue);
    expect(page.shown(), ['b', 'c']);
  });

  test('Read and flag roll back to what they were', () async {
    final release = hold();
    final read = actions.setRead([page['a'], page['b']], true, from: 'inbox');
    final flag = actions.setFlagged([page['a']], true, from: 'inbox');
    // One of the two was read already.
    expect(read.count, 1);
    expect(read.label, 'Marked as read');
    expect(page['a'].isRead, isTrue);
    expect(page['a'].isFlagged, isTrue);
    expect(page.count('inbox').unread, 1);

    await pumpEventQueue();
    release(mailJson({}, 500));
    final outcomes = [await read.done, await flag.done];
    expect(outcomes.first.message, 'That message didn’t change.');
    expect(page['a'].isRead, isFalse);
    expect(page.count('inbox').unread, 2);
    // The flag came after the gate opened, so it was accepted.
    expect(outcomes.last.ok, isTrue);
    expect(page['a'].isFlagged, isTrue);
  });

  test('Marking as unread counts up again', () async {
    await actions.setRead([page['b']], false, from: 'inbox').done;
    expect(FakeMailbox.body(box.requests.single), {'isRead': false});
    expect(page.unread, 1);
    expect(page.count('inbox').unread, 3);
  });

  test('Without the permission there is no retry', () async {
    box.intercept = (_) => mailJson({}, 403);
    final outcome = await actions.archive([page['a']], from: 'inbox').done;
    expect(outcome.notAllowed, isTrue);
    expect(outcome.retry, isNull);
    expect(outcome.message, contains('You can do it in Outlook'));
    expect(page.shown(), ['a', 'b', 'c']);
    expect(box.client.access.value.organise, isFalse);
  });

  test('Several at once: what worked stays, what did not returns', () async {
    var left = 1;
    box.intercept = (r) => r.url.path.contains('/messages/b/') && left-- > 0
        ? mailJson({}, 500)
        : null;
    final change = actions.move(
      page.list,
      const MailFolder(id: 'folder-courses', name: 'Courses'),
      from: 'inbox',
    );
    expect(change.label, '3 messages moved to Courses');
    expect(page.shown(), isEmpty);
    final outcome = await change.done;
    expect(outcome.message, '1 of 3 messages didn’t move.');
    expect(page.shown(), ['b']);
    expect(page.count('courses'), (unread: 2, total: 2));

    // Undo only touches the two that moved.
    box.requests.clear();
    await change.undo().done;
    expect(box.writes, hasLength(2));
    expect(page.shown(), ['a', 'b', 'c']);
  });

  test('A list that was loaded before the change does not undo it', () async {
    final release = hold();
    final flag = actions.setFlagged([page['a']], true, from: 'inbox');
    final move = actions.archive([page['b']], from: 'inbox');
    await page.load();
    expect(page['a'].isFlagged, isTrue);
    expect(page.shown(), ['a', 'c']);
    release();
    await Future.wait([flag.done, move.done]);
    expect(page.shown(), ['a', 'c']);
    await page.load();
    expect(page.shown(), ['a', 'c']);
  });

  test('It shows in the folder it moved to, still under its own id', () async {
    await actions.archive([page['a']], from: 'inbox').done;
    await page.load('archive');
    expect(page.shown('archive'), ['a']);

    await actions
        .move(
          [page['a']],
          const MailFolder(id: 'folder-inbox', name: 'Inbox'),
          from: 'folder-archive',
        )
        .done;
    expect(page.shown('archive'), isEmpty);
    await page.load();
    expect(page.shown(), contains('a'));
  });

  test(
    'All mail hides what was deleted, and keeps what was archived',
    () async {
      await page.load('*');
      await actions.archive([page['a']], from: '*').done;
      await actions.delete([page['b']], from: '*').done;
      expect(page.shown('*'), ['a', 'c']);
    },
  );

  test('Folder roles are found in a mailbox in another language', () async {
    box.folders
      ..['archive'] = 'Argief'
      ..['deleteditems'] = 'Verwyderde items';
    final other = _Page(box);
    addTearDown(other.actions.dispose);
    await other.actions.loadFolders();
    await pumpEventQueue();
    final kinds = {for (final f in other.actions.folders) f.name: f.kind};
    expect(kinds['Argief'], MailFolderKind.archive);
    expect(kinds['Verwyderde items'], MailFolderKind.deleted);
    expect(kinds['Inbox'], MailFolderKind.inbox);
    expect(kinds['Courses'], MailFolderKind.other);
  });

  test('An account change ends it without a word', () async {
    final release = hold();
    final change = actions.archive([page['a'], page['b']], from: 'inbox');
    await pumpEventQueue();
    await box.portal.signOut();
    release();
    final outcome = await change.done;
    expect(outcome.message, isEmpty);
    expect(outcome.retry, isNull);
    expect(actions.folders, isEmpty);
    expect(page.unread, 0);
    // Undo from a toast that is still there reaches nobody else's mail.
    box.requests.clear();
    await change.undo().done;
    expect(box.requests, isEmpty);
  });

  test('Trying again does not reach the next account', () async {
    box.intercept = (r) => r.method == 'GET' ? null : mailJson({}, 500);
    final outcome = await actions.archive([page['a']], from: 'inbox').done;
    expect(outcome.retry, isNotNull);

    box
      ..intercept = null
      ..person = 456;
    await box.portal.restore();
    await actions.loadFolders();
    await pumpEventQueue();
    final before = page.count('inbox');
    box.requests.clear();
    final again = outcome.retry!();
    expect(page.count('inbox'), before);
    await again.done;
    expect(box.requests, isEmpty);
    expect(page.unread, 0);
  });

  test('The next account does not wait for the last one', () async {
    final release = hold();
    final last = actions.archive([page['a']], from: 'inbox');
    await pumpEventQueue();
    var idle = false;
    unawaited(actions.idle.then((_) => idle = true));
    box.person = 456;
    await box.portal.restore();
    await pumpEventQueue();
    expect(idle, isTrue);
    release();
    await last.done;

    // And its own changes are still waited for.
    final again = hold();
    await page.load();
    unawaited(actions.setRead([page['c']], true, from: 'inbox').done);
    idle = false;
    unawaited(actions.idle.then((_) => idle = true));
    await pumpEventQueue();
    expect(idle, isFalse);
    again();
    await actions.idle;
  });

  test('Nothing is asked when nothing would change', () async {
    final change = actions.setRead([page['b']], true, from: 'inbox');
    expect(change.count, 0);
    expect((await change.done).ok, isTrue);
    expect(box.requests, isEmpty);
  });

  test('The page can wait for the last change before it closes', () async {
    final release = hold();
    unawaited(actions.archive([page['a']], from: 'inbox').done);
    var idle = false;
    unawaited(actions.idle.then((_) => idle = true));
    await pumpEventQueue();
    expect(idle, isFalse);
    release();
    await actions.idle;
    expect(box.inFolder('archive'), hasLength(1));
  });
}
