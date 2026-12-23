import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/api/mail/outlook_client.dart';
import 'package:ridge/data/mail/mail_writing.dart';
import 'package:ridge/data/portal/portal_exception.dart';

import 'mail_fixture.dart';

/// How package:http reports that no connection could be made.
class _NoConnection extends http.ClientException implements SocketException {
  _NoConnection(super.message);

  @override
  InternetAddress? get address => null;

  @override
  OSError? get osError => null;

  @override
  int? get port => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMailbox box;
  late OutlookClient client;

  Future<void> open({String? scopes = mailAll}) async {
    box = FakeMailbox(scopes: scopes)..add('a');
    client = await box.open();
    addTearDown(box.close);
  }

  group('What the token allows', () {
    test('is unknown before there is one, and never everything', () {
      expect(MailAccess.unknown.organise, isFalse);
      expect(MailAccess.unknown.send, isFalse);
      expect(MailAccess.unknown.mark, isTrue);
      for (final token in [
        '',
        'opaque',
        'a.b.c',
        'a.!!.c',
        mailToken(null),
        mailToken('  '),
      ]) {
        expect(MailAccess.ofToken(token), MailAccess.unknown, reason: token);
      }
    });

    test('comes from its scp claim', () {
      final read = MailAccess.ofToken(mailToken('Mail.Read User.Read'));
      expect(read.known, isTrue);
      expect([read.mark, read.organise, read.send], [false, false, false]);

      final write = MailAccess.ofToken(mailToken('mail.readwrite'));
      expect([write.mark, write.organise, write.send], [true, true, false]);

      final send = MailAccess.ofToken(mailToken('Mail.Read Mail.Send'));
      expect([send.mark, send.organise, send.send], [false, false, true]);

      // A shared mailbox permission says nothing about one's own.
      final shared = MailAccess.ofToken(mailToken('Mail.ReadWrite.Shared'));
      expect(shared.organise, isFalse);
    });

    test('follows the token, and is forgotten on sign-out', () async {
      await open();
      expect(client.access.value.organise, isTrue);
      expect(client.access.value.send, isTrue);

      await box.portal.signOut();
      expect(client.access.value, MailAccess.unknown);
    });

    test('ends where Outlook refuses, until reconnected', () async {
      await open();
      box.intercept = (r) => r.method == 'GET' ? null : mailJson({}, 403);
      await expectLater(
        client.move('a', 'archive'),
        throwsA(
          isA<MailNotAllowed>().having(
            (e) => e.permission,
            'permission',
            MailPermission.readWrite,
          ),
        ),
      );
      expect(client.access.value.organise, isFalse);
      expect(client.access.value.mark, isFalse);
      expect(client.access.value.send, isTrue);

      await expectLater(client.sendDraft('a'), throwsA(isA<MailNotAllowed>()));
      expect(client.access.value.send, isFalse);
      expect(box.writes, hasLength(2));

      // A fresh token for the same connection does not change the answer.
      var expired = false;
      box.intercept = (r) {
        if (expired) return null;
        expired = true;
        return mailJson({}, 401);
      };
      await client.identity();
      expect(client.access.value.send, isFalse);

      client.useAuthorization({
        'access_token': mailToken(mailAll),
        'expires_in': 3600,
      });
      expect(client.access.value.send, isTrue);
    });
  });

  group('Requests', () {
    void safe(http.Request request) {
      expect(request.url.scheme, 'https');
      expect(request.url.host, 'graph.microsoft.com');
      expect(request.url.path, startsWith('/v1.0/me'));
      expect(request.followRedirects, isFalse);
      expect(request.headers.containsKey('Cookie'), isFalse);
      expect(request.headers['Authorization'], startsWith('Bearer '));
    }

    test('mark, flag and move say exactly that and nothing more', () async {
      await open();
      await client.setRead('a', false);
      await client.setRead('a', true);
      await client.setFlagged('a', true);
      await client.setFlagged('a', false);
      expect(box.calls, List.filled(4, 'PATCH /messages/a'));
      expect(box.requests.map(FakeMailbox.body), [
        {'isRead': false},
        {'isRead': true},
        {
          'flag': {'flagStatus': 'flagged'},
        },
        {
          'flag': {'flagStatus': 'notFlagged'},
        },
      ]);

      box.requests.clear();
      expect(await client.move('a', 'archive'), 'folder-archive');
      expect(await client.delete('a'), 'folder-deleteditems');
      expect(await client.move('a', 'folder-inbox'), 'folder-inbox');
      expect(box.requests.map(FakeMailbox.body), [
        {'destinationId': 'archive'},
        {'destinationId': 'deleteditems'},
        {'destinationId': 'folder-inbox'},
      ]);
      expect(box.requests.map((r) => r.method).toSet(), {'POST'});
      expect(box.requests.map((r) => r.url.path.split('/').last).toSet(), {
        'move',
      });
      box.requests.forEach(safe);
    });

    test('nothing the client can do removes a message for good', () async {
      final source = await File('lib/api/mail/outlook_client.dart')
          .readAsString();
      expect(source, isNot(contains('permanentDelete')));
      // The one DELETE takes a file off a draft.
      expect("'DELETE'".allMatches(source), hasLength(1));
    });

    test('keep one id for a message through every move', () async {
      await open();
      await client.move('a', 'archive');
      final now = box.messages.keys.single;
      expect(now, isNot('a'));

      await client.setRead('a', true);
      expect(box.calls.last, 'PATCH /messages/$now');
      expect((await client.message('a')).id, 'a');
      expect(
        (await client.messages(folder: 'archive')).messages.single.id,
        'a',
      );

      await client.move('a', 'inbox');
      expect(box.calls.last, 'POST /messages/$now/move');
      expect((await client.messages()).messages.single.id, 'a');
    });

    test('write a draft, its files, and send it', () async {
      await open();
      final draft = await client.createDraft({'subject': 'Hello'});
      expect(draft.isDraft, isTrue);
      await client.updateDraft(draft.id, {'subject': 'Hello again'});
      final file = await client.attach(
        draft.id,
        'essay.pdf',
        'application/pdf',
        Uint8List.fromList([1, 2, 3]),
      );
      await client.detach(draft.id, file.id);
      await client.sendDraft(draft.id);

      expect(box.calls, [
        'POST /messages',
        'PATCH /messages/${draft.id}',
        'POST /messages/${draft.id}/attachments',
        'DELETE /messages/${draft.id}/attachments/${file.id}',
        'POST /messages/${draft.id}/send',
      ]);
      expect(FakeMailbox.body(box.requests[2]), {
        '@odata.type': '#microsoft.graph.fileAttachment',
        'name': 'essay.pdf',
        'contentType': 'application/pdf',
        'contentBytes': 'AQID',
      });
      expect(box.requests.last.bodyBytes, isEmpty);
      box.requests.forEach(safe);
    });

    test('answer and forward through Outlook’s own drafts', () async {
      await open();
      for (final kind in MailReplyKind.values) {
        final draft = await client.createReply('a', kind);
        expect(draft.htmlBody, contains('as Outlook  quotes it'));
      }
      expect(box.calls, [
        'POST /messages/a/createReply',
        'POST /messages/a/createReplyAll',
        'POST /messages/a/createForward',
      ]);
      expect(box.requests.every((r) => r.bodyBytes.isEmpty), isTrue);
      expect(
        box.requests.map((r) => r.headers['Prefer']),
        everyElement(
          'outlook.body-content-type="html", '
          'outlook.timezone="South Africa Standard Time"',
        ),
      );
    });

    test('send without a draft', () async {
      await open();
      await client.sendMail({'subject': 'Hello'});
      for (final kind in MailReplyKind.values) {
        await client.sendReply('a', kind, {'subject': 'Re: Hello'});
      }
      expect(box.calls, [
        'POST /sendMail',
        'POST /messages/a/reply',
        'POST /messages/a/replyAll',
        'POST /messages/a/forward',
      ]);
      expect(FakeMailbox.body(box.requests.first), {
        'message': {'subject': 'Hello'},
      });
    });

    test('read a conversation in order, without drafts', () async {
      await open();
      box.add('b', at: '2026-10-12T09:00:00Z');
      box.add('c', at: '2026-10-14T07:00:00Z', folder: 'sentitems');
      box.messages['d'] = {...box.add('d'), 'isDraft': true};
      final talk = await client.conversation("it's");
      expect(talk.map((m) => m.id), ['b', 'a', 'c']);
      final query = box.requests.single.url.queryParameters;
      expect(query[r'$filter'], "conversationId eq 'it''s'");
      expect(query[r'$top'], '50');
      expect(query, isNot(contains(r'$orderby')));
      expect(await client.conversation(''), isEmpty);
    });

    test('find a folder by its role, or say there is none', () async {
      await open();
      expect(await client.folderId(MailFolderKind.archive), 'folder-archive');
      expect(box.calls.single, 'GET /mailFolders/archive');
      box.folders.remove('archive');
      expect(await client.folderId(MailFolderKind.archive), isNull);
      expect(await client.folderId(MailFolderKind.other), isNull);
    });

    test('list folders inside folders after their parent', () async {
      await open();
      box.intercept = (r) => switch (FakeMailbox.call(r)) {
        'GET /mailFolders' => mailJson({
          'value': [
            {'id': 'one', 'displayName': 'One', 'childFolderCount': 1},
            {'id': 'two', 'displayName': 'Two', 'childFolderCount': 0},
          ],
        }),
        'GET /mailFolders/one/childFolders' => mailJson({
          'value': [
            {'id': 'inner', 'displayName': 'Inner', 'childFolderCount': 0},
          ],
        }),
        _ => null,
      };
      final tree = await client.folderTree();
      expect(tree.map((f) => (f.id, f.depth)), [
        ('one', 0),
        ('inner', 1),
        ('two', 0),
      ]);
      expect(box.requests, hasLength(2));
    });

    test('filter on the server, or here during a search', () async {
      await open();
      box.add('b', flagged: true);
      await client.messages(filter: MailFilter.flagged);
      expect(
        box.requests.last.url.queryParameters[r'$filter'],
        "receivedDateTime ge 1900-01-01T00:00:00Z and flag/flagStatus eq 'flagged'",
      );
      final found = await client.messages(
        folder: null,
        search: 'venue',
        filter: MailFilter.flagged,
      );
      expect(box.calls.last, 'GET /messages');
      expect(found.messages.map((m) => m.id), ['b']);
    });

    test('never go anywhere but the student’s own mailbox', () {
      for (final link in [
        'https://graph.microsoft.com.example.test/v1.0/me/messages',
        'http://graph.microsoft.com/v1.0/me/messages',
        'https://graph.microsoft.com/v1.0/users/other/messages',
        'https://graph.microsoft.com/v1.0/me/../users',
        'https://user@graph.microsoft.com/v1.0/me',
        'https://graph.microsoft.com:444/v1.0/me',
        'https://outlook.office.com/api/v2.0/me',
      ]) {
        expect(
          () => OutlookClient.checkedLink(link),
          throwsA(isA<PortalException>()),
          reason: link,
        );
      }
    });

    test('too large never leaves the phone', () async {
      await open();
      await expectLater(
        client.createDraft({'subject': 'x' * MailLimits.request}),
        throwsA(isA<PortalException>()),
      );
      expect(box.requests, isEmpty);
      // The largest file that is offered does fit.
      expect(
        jsonEncode(
          OutlookClient.fileJson(
            'n' * 255,
            'application/pdf',
            Uint8List(MailLimits.file - 1),
          ),
        ).length,
        lessThan(MailLimits.request),
      );
    });
  });

  group('Throttling', () {
    test('waits as long as it is asked to, then tries again', () async {
      await open();
      var refused = 0;
      box.intercept = (_) =>
          refused++ == 0 ? mailJson({}, 429, {'retry-after': '4'}) : null;
      await client.setRead('a', true);
      expect(box.requests, hasLength(2));
      expect(box.waits, [const Duration(seconds: 4)]);
    });

    test('says so when the wait is long, and asks nothing meanwhile', () async {
      await open();
      box.intercept = (_) => mailJson({}, 429, {'retry-after': '120'});
      await expectLater(
        client.setRead('a', true),
        throwsA(
          isA<MailBusy>().having(
            (e) => e.message,
            'message',
            'Outlook is busy right now. Try again in 2 minutes.',
          ),
        ),
      );
      await expectLater(client.messages(), throwsA(isA<MailBusy>()));
      expect(box.requests, hasLength(1));

      box
        ..now = box.now.add(const Duration(minutes: 3))
        ..intercept = null;
      await client.messages();
      expect(box.requests, hasLength(2));
    });

    test('understands a date, and gives up after a few tries', () async {
      await open();
      box.intercept = (_) => mailJson({}, 429, {
        'retry-after': HttpDate.format(box.now.add(const Duration(seconds: 5))),
      });
      await expectLater(client.messages(), throwsA(isA<MailBusy>()));
      expect(box.requests, hasLength(4));
      expect(box.waits, List.filled(3, const Duration(seconds: 5)));
    });

    test('never asks for more than four things at once', () async {
      await open();
      var open_ = 0, most = 0;
      final gates = <Completer<void>>[];
      box.intercept = (_) async {
        most = most < ++open_ ? open_ : most;
        final gate = Completer<void>();
        gates.add(gate);
        await gate.future;
        open_--;
        return null;
      };
      final all = Future.wait([
        for (var i = 0; i < 9; i++) client.setRead('a', i.isEven),
      ]);
      for (var i = 0; i < 9; i++) {
        await pumpEventQueue();
        gates[i].complete();
      }
      await all;
      expect(most, 4);
      expect(box.requests, hasLength(9));
    });
  });

  group('Sending happens once', () {
    Future<void> unsure(
      FutureOr<http.Response?> Function(http.Request) answer,
    ) async {
      await open();
      box.intercept = answer;
      await expectLater(
        client.sendDraft('a'),
        throwsA(isA<MailOutcomeUnknown>()),
      );
      expect(box.writes, ['POST /messages/a/send']);
    }

    test(
      'after a lost connection',
      () =>
          unsure((_) => throw http.ClientException('Connection reset by peer')),
    );

    test('after a server error', () => unsure((_) => mailJson({}, 500)));

    test('after a gateway gives up', () => unsure((_) => mailJson({}, 504)));

    test(
      'after a redirect',
      () => unsure(
        (_) => mailJson({}, 302, {'location': 'https://example.test/'}),
      ),
    );

    test(
      'after a busy server that may have taken it',
      () => unsure((_) => mailJson({}, 503, {'retry-after': '1'})),
    );

    testWidgets('after a timeout', (tester) async {
      await tester.runAsync(open);
      box.intercept = (_) => Completer<http.Response?>().future;
      Object? error;
      unawaited(
        client
            .sendDraft('a')
            .then(
              (_) {},
              onError: (Object e) {
                error = e;
              },
            ),
      );
      await tester.pump(const Duration(seconds: 59));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(error, isA<MailOutcomeUnknown>());
      expect(box.writes, ['POST /messages/a/send']);
      await tester.pump(const Duration(minutes: 5));
      expect(box.writes, hasLength(1));
    });

    test('but a refusal is certain, and says nothing was sent', () async {
      await open();
      box.intercept = (_) => mailJson({
        'error': {'code': 'ErrorInvalidRecipients'},
      }, 400);
      await expectLater(
        client.sendMail({}),
        throwsA(
          isA<PortalException>()
              .having((e) => e is MailOutcomeUnknown, 'unsure', isFalse)
              .having((e) => e.message, 'message', contains('addresses')),
        ),
      );
    });

    test('and being told to wait is certain too', () async {
      await open();
      box.intercept = (_) => mailJson({}, 429, {'retry-after': '1'});
      await expectLater(client.sendDraft('a'), throwsA(isA<MailBusy>()));
      expect(box.requests, hasLength(1));
    });

    test('and so is having no connection at all', () async {
      await open();
      box.intercept = (_) =>
          throw _NoConnection('Failed host lookup: graph.microsoft.com');
      await expectLater(
        client.sendDraft('a'),
        throwsA(
          isA<PortalException>().having(
            (e) => e is MailOutcomeUnknown,
            'unsure',
            isFalse,
          ),
        ),
      );
    });

    test(
      'with an expired token it is asked again, as it was not let in',
      () async {
        await open();
        box.add('draft');
        var expired = true;
        box.intercept = (_) {
          if (!expired) return null;
          expired = false;
          return mailJson({}, 401);
        };
        await client.sendDraft('draft');
        expect(box.writes, hasLength(2));
        expect(box.inFolder('sentitems'), hasLength(1));
      },
    );

    test('an answer after a sign-out still counts', () async {
      await open();
      final gate = Completer<http.Response>();
      box.intercept = (_) => gate.future;
      final sending = client.sendDraft('a');
      await pumpEventQueue();
      await box.portal.signOut();
      gate.complete(http.Response('', 202));
      await sending;
    });
  });

  group('An account change', () {
    test(
      'stops a change that has not left, and ignores a late answer',
      () async {
        await open();
        final gate = Completer<http.Response>();
        box.intercept = (_) => gate.future;
        final change = expectLater(
          client.move('a', 'archive'),
          throwsA(isA<PortalException>()),
        );
        await pumpEventQueue();
        await box.portal.signOut();
        gate.complete(mailJson({'id': 'b', 'parentFolderId': 'x'}, 201));
        await change;
        await expectLater(
          client.setRead('a', true),
          throwsA(isA<PortalException>()),
        );
        expect(box.requests, hasLength(1));
      },
    );

    test('stops requests that were waiting for a turn', () async {
      await open();
      final gate = Completer<void>();
      box.intercept = (r) async {
        await gate.future;
        return null;
      };
      var failed = 0;
      final all = [
        for (var i = 0; i < 6; i++)
          client
              .setRead('a', true)
              .then<void>((_) {}, onError: (_) => failed += 1),
      ];
      await pumpEventQueue();
      await box.portal.signOut();
      gate.complete();
      await Future.wait(all);
      expect(failed, 6);
      expect(box.requests, hasLength(4));
    });
  });

  test('A change without an answer may have been made', () async {
    await open();
    box.intercept = (_) => mailJson({}, 404);
    await expectLater(client.setRead('a', true), throwsA(isA<MailGone>()));
    box.intercept = (_) => mailJson({}, 500);
    await expectLater(
      client.setRead('a', true),
      throwsA(
        isA<PortalException>().having(
          (e) => e.message,
          'message',
          'Not saved. Outlook didn’t accept that change.',
        ),
      ),
    );
    expect(box.requests, hasLength(2));
  });
}
