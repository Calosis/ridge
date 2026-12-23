import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/mail/mail_models.dart';
import 'package:ridge/data/mail/mail_people.dart';
import 'package:ridge/data/mail/mail_writing.dart';

import 'mail_fixture.dart';

MailMessage _draft(String content, {String type = 'html'}) =>
    MailMessage.fromJson({
      'id': 'd',
      'body': {'contentType': type, 'content': content},
    });

void main() {
  group('Recipients', () {
    List<String> read(String value) => [
      for (final person in parseRecipients(value).people)
        '${person.name}|${person.address}',
    ];

    test('are read from what people paste', () {
      expect(read('a@example.test'), ['|a@example.test']);
      expect(read('Naledi Mokoena <n@example.test>'), [
        'Naledi Mokoena|n@example.test',
      ]);
      expect(
        read(
          '"Jacobs, Amina" <a@example.test>; b@example.test,\nc@example.test',
        ),
        ['Jacobs, Amina|a@example.test', '|b@example.test', '|c@example.test'],
      );
      expect(read('a@example.test b@example.test'), [
        '|a@example.test',
        '|b@example.test',
      ]);
    });

    test('keep what is not an address, so that nothing disappears', () {
      final read = parseRecipients('a@example.test, naledi, b@example');
      expect(read.people, hasLength(1));
      expect(read.rest, 'naledi, b@example');
      for (final bad in [
        'a@b',
        '@example.test',
        'a b@example.test',
        'a@.test',
      ]) {
        expect(isMailAddress(bad), isFalse, reason: bad);
      }
      expect(isMailAddress("o'neil+uct@myuct.ac.za"), isTrue);
    });

    test('of an answer are the writer, or where they want answers', () {
      final box = FakeMailbox();
      box.add(
        'a',
        to: [
          mailPerson('Me', 'Student@example.test'),
          mailPerson('Thandeka', 'thandeka@example.test'),
        ],
        cc: [
          mailPerson('Naledi', 'NALEDI@example.test'),
          mailPerson('Sipho', 'sipho@example.test'),
        ],
      );
      ({List<String> to, List<String> cc}) who(String id, bool all) {
        final people = replyRecipients(
          box.message(id),
          all: all,
          me: 'student@example.test',
        );
        return (
          to: [for (final p in people.to) p.key],
          cc: [for (final p in people.cc) p.key],
        );
      }

      expect(who('a', false).to, ['naledi@example.test']);
      expect(who('a', false).cc, isEmpty);
      expect(who('a', true).to, [
        'naledi@example.test',
        'thandeka@example.test',
      ]);
      // Nobody twice, and never the student.
      expect(who('a', true).cc, ['sipho@example.test']);

      box.add('b', replyTo: [mailPerson('Helpdesk', 'help@example.test')]);
      expect(who('b', false).to, ['help@example.test']);

      // Answering one's own message goes on with the same people.
      box.add(
        'c',
        address: 'student@example.test',
        to: [mailPerson('Sipho', 'sipho@example.test')],
      );
      expect(who('c', false).to, ['sipho@example.test']);

      // A note to oneself is still answered to somebody.
      box.add('d', address: 'student@example.test');
      expect(who('d', false).to, ['student@example.test']);
    });

    test('are suggested from loaded mail, those written to first', () {
      final box = FakeMailbox();
      box
        ..add('a')
        ..add('b', name: 'Nal Automatic', address: 'no-reply@example.test')
        ..add(
          'c',
          address: 'student@example.test',
          to: [mailPerson('Nala Botha', 'nb@example.test')],
        );
      final people = MailPeople(
        ['a', 'b', 'c'].map(box.message),
        me: 'student@example.test',
      );
      List<String> matching(String typed) => [
        for (final person in people.matching(typed)) person.name,
      ];
      expect(matching('nal'), ['Nala Botha', 'Naledi Mokoena']);
      expect(matching('mok nal'), ['Naledi Mokoena']);
      expect(matching('nb@'), ['Nala Botha']);
      expect(matching('ledi'), isEmpty);
      expect(matching(' '), isEmpty);
      expect(
        people.matching('nala', without: [people.matching('nala').single]),
        isEmpty,
      );
    });
  });

  group('The text', () {
    test('cannot turn into HTML', () {
      expect(
        mailTextToHtml('<img src=x onerror=alert(1)> & more'),
        '<div id="msg-text"><div>&lt;img src=x onerror=alert(1)&gt; &amp; more</div></div>',
      );
    });

    test('stands above the original, which stays as it was', () {
      const quoted =
          '<html><HEAD></HEAD><BODY dir="ltr"><hr><p>Old  &amp; odd</p></BODY></html>';
      final body = mailBody('Hi', quoted: quoted);
      expect(body.replaceFirst(mailTextToHtml('Hi'), ''), quoted);
      expect(body.indexOf('Hi'), lessThan(body.indexOf('<hr>')));
      expect(mailBody('Hi'), startsWith('<html><body><div'));
    });

    test('of a draft comes back the way it was typed', () {
      const text = 'Dear Naledi,\n\n  Two  spaces & a <tag>\n\nThanks\nTest';
      final alone = openMailDraft(_draft(mailBody(text)))!;
      expect(alone.text, text);
      expect(alone.quoted, isEmpty);

      final answer = openMailDraft(
        _draft(
          mailBody(text, quoted: '<html><body><hr><p>Old</p></body></html>'),
        ),
      )!;
      expect(answer.text, text);
      expect(answer.quoted, contains('<hr><p>Old</p>'));
      expect(answer.quoted, isNot(contains('Dear')));
      // And once more, as Outlook hands it back with its own prefix.
      final again = openMailDraft(
        _draft(
          mailBody(
            text,
            quoted: answer.quoted,
          ).replaceAll('id="msg-text"', 'id="x_msg-text"'),
        ),
      )!;
      expect(again.text, text);
    });

    test('of a draft with formatting is left to Outlook web', () {
      for (final body in [
        '<p>Some <b>bold</b> words</p>',
        '<ul><li>One</li></ul>',
        '<p>Mine</p><div id="appendonsend"></div><hr><p>Old</p>',
      ]) {
        expect(openMailDraft(_draft(body)), isNull, reason: body);
      }
      expect(
        openMailDraft(_draft('<div>One</div><p>Two</p>'))!.text,
        'One\nTwo',
      );
      expect(openMailDraft(_draft('Plain\n', type: 'text'))!.text, 'Plain');
    });

    test('of an original reads line by line', () {
      expect(
        htmlToText(
          '<style>p{}</style><h1>News</h1><p>One<br>Two</p><table><tr><td>A</td></tr><tr><td>B</td></tr></table>',
        ),
        'News\nOne\nTwo\n\nA\nB',
      );
      expect(
        htmlToText('<p class="MsoNormal">One</p><p class="MsoNormal">Two</p>'),
        'One\nTwo',
      );
    });
  });

  test('A quote names who wrote what, safely', () {
    final box = FakeMailbox()..add('a', subject: '<Test>');
    final quote = mailQuote(box.message('a'), sent: 'Monday at 09:00');
    expect(quote, contains('Naledi Mokoena &lt;naledi@example.test&gt;'));
    expect(quote, contains('<b>Sent:</b> Monday at 09:00'));
    expect(quote, contains('&lt;Test&gt;'));
    expect(quote, contains('<b>14:00</b>'));
    expect(quote, isNot(contains('Cc:')));
  });

  test('A subject gets one prefix', () {
    String re(String subject) => mailReplySubject(subject, MailReplyKind.reply);
    String fw(String subject) =>
        mailReplySubject(subject, MailReplyKind.forward);
    expect(re('Test'), 'Re: Test');
    expect(re('RE: Test'), 'RE: Test');
    expect(re(''), 'Re:');
    expect(re('Fw: Test'), 'Re: Fw: Test');
    expect(re('Results'), 'Re: Results');
    expect(fw('Test'), 'Fw: Test');
    expect(fw('FWD: Test'), 'FWD: Test');
  });

  test('A promised attachment is noticed in both languages', () {
    for (final text in [
      'See the attached essay',
      'I attach my essay',
      'Attachment below',
      'Sien die aangehegte',
      'My opdrag is aangeheg.',
    ]) {
      expect(mentionsAttachment(text), isTrue, reason: text);
    }
    expect(mentionsAttachment('I am unattached to this'), isFalse);
  });

  test('Outlook web opens with what is known', () {
    final link = outlookComposeLink(
      to: const [MailPerson(address: 'a+b@example.test')],
      subject: 'Tea & cake',
      body: 'One two\nthree',
    );
    expect(link.complete, isTrue);
    expect(
      '${link.uri}',
      'https://outlook.office.com/mail/deeplink/compose?to=a%2Bb%40example.test'
          '&subject=Tea%20%26%20cake&body=One%20two%0Athree',
    );
    final long = outlookComposeLink(subject: 'Long', body: 'word ' * 4000);
    expect(long.complete, isFalse);
    expect('${long.uri}', endsWith('compose?subject=Long'));
    expect(
      '${outlookComposeLink().uri}',
      'https://outlook.office.com/mail/deeplink/compose',
    );
  });
}
