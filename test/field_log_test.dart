import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/transport/field_log.dart';

void main() {
  late Map<String, int> marks;
  setUp(() => marks = {});

  List<String> lines(Object? answer, {bool onlyTelling = false}) =>
      describeFields(answer, marks: marks, onlyTelling: onlyTelling);

  test('names the fields and the form of their values', () {
    expect(
      lines({
        'body': jsonEncode({
          'data': {
            'query': {
              'numrows': 0,
              'rows': [
                {'EMPLID': '1234567', 'EXP6_3': '-1 234.50'},
                {'EMPLID': 'XMPTHA001', 'EXP6_3': ''},
              ],
            },
          },
          'firstname': 'Thandiwe',
          'anonUser': false,
          'personID': 7654321,
          'mail': 'xmptha001@myuct.ac.za',
          'start': '2027-03-01T08:00:00Z',
        }),
      }),
      [
        'body.data.query.numrows: 1 digits',
        'body.data.query.rows: 2 in the list',
        'body.data.query.rows[].EMPLID: 7 digits #1 or student number #2',
        'body.data.query.rows[].EXP6_3: text or empty',
        'body.firstname: text',
        'body.anonUser: yes or no',
        'body.personID: 7 digits #3',
        'body.mail: address of student number #2',
        'body.start: date',
      ],
    );
  });

  test('an empty answer says that it is empty', () {
    expect(lines({'body': 'null'}), ['body: null']);
    expect(lines({'body': ''}), ['body: empty']);
    expect(lines({'body': '{"rows": []}'}), ['body.rows: 0 in the list']);
  });

  test('looks into links, tokens and pages', () {
    final claims = base64Url
        .encode(utf8.encode('{"user":"1234567","displayName":"T Example"}'))
        .replaceAll('=', '');
    expect(
      lines({
        'linkUrl': 'https://example.uct.ac.za/psp/x?EMPLID=1234567&PAGE=1',
        'token': 'eyJhbGciOiJub25lIn0.$claims.signature',
        'body':
            '<body data-t="a b" data-user="1234567"><th>EmplID</th>'
            '<td>1234567</td><p>Thandiwe Example, 7654321</p></body>',
      }),
      [
        'linkUrl: link',
        'linkUrl?EMPLID: 7 digits #1',
        'linkUrl?PAGE: 1 digits',
        'token(token).user: 7 digits #1',
        'token(token).displayName: text',
        'body: page',
        'body data-t: text',
        'body data-user: 7 digits #1',
        'body says "emplid": empty or 7 digits #1',
        'body somewhere: 7 digits #1 or 7 digits #2',
      ],
    );
  });

  test('of a large answer only what can say who someone is', () {
    expect(
      lines({
        'aekToolbars': [
          {'code': 'AEK71132', 'userRole': 'Student'},
        ],
        'other': 'XMPTHA001',
      }, onlyTelling: true),
      ['aekToolbars[].userRole: text', 'other: student number #1'],
    );
  });

  test('never contains a value', () {
    const secrets = [
      'Thandiwe',
      'Example',
      'XMPTHA001',
      'xmptha001',
      '1234567',
      '01234567',
      '9001015009087',
      '0821234567',
      '12 Sample Road',
      'thandiwe.example@example.org',
      '1 234.50',
      'EXM1001F',
    ];
    final said = [
      // Whose names they are is known from the answer about the session.
      ...lines({'firstname': 'Thandiwe', 'surname': 'Example'}),
      for (final secret in secrets) ...[
        ...lines(secret),
        ...lines({'field': secret}),
        ...lines({secret: 'x'}),
        ...lines({
          'list': [secret],
        }),
        ...lines({'page': '<p id="user-$secret">EmplID: $secret</p>'}),
        ...lines({
          'link': Uri.https('example.org', '/a/$secret', {
            'q': secret,
            secret: '1',
          }).toString(),
        }),
      ],
    ].join('\n');
    for (final secret in secrets) {
      expect(said, isNot(contains(secret)), reason: secret);
    }
  });

  group('the mailbox', () {
    final me = Uri.https('graph.microsoft.com', '/v1.0/me', {
      r'$select': 'displayName,mail',
    });

    Future<(List<http.Request>, http.Response)> look(
      Uri uri,
      Future<http.Response> Function(http.Request) answer,
    ) async {
      final sent = <http.Request>[];
      final client = MailFieldLog(
        MockClient((request) {
          sent.add(request);
          return answer(request);
        }),
      );
      addTearDown(client.close);
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer test';
      return (sent, await http.Response.fromStream(await client.send(request)));
    }

    test('is asked for two more fields, at the same address only', () async {
      final (sent, answer) = await look(
        me,
        (_) async => http.Response('{"mail":"x@example.com"}', 200),
      );
      expect(answer.body, '{"mail":"x@example.com"}');
      expect(
        [for (final request in sent) request.url.queryParameters[r'$select']],
        ['displayName,mail', 'employeeId', 'onPremisesExtensionAttributes'],
      );
      for (final request in sent) {
        expect(request.method, 'GET');
        expect(request.url.replace(query: ''), me.replace(query: ''));
        expect(request.followRedirects, isFalse);
      }
    });

    test('answers as before when Microsoft refuses or fails', () async {
      final (sent, answer) = await look(me, (request) async {
        final asked = request.url.queryParameters[r'$select'];
        if (asked == 'employeeId') return http.Response('{}', 403);
        if (asked == 'displayName,mail') return http.Response('{}', 200);
        throw http.ClientException('gone');
      });
      expect((answer.statusCode, answer.body), (200, '{}'));
      expect(sent, hasLength(3));
    });

    test('is asked nothing more elsewhere or without an answer', () async {
      final (messages, _) = await look(
        me.replace(path: '/v1.0/me/messages'),
        (_) async => http.Response('{}', 200),
      );
      expect(messages, hasLength(1));
      final (refused, answer) = await look(
        me,
        (_) async => http.Response('{}', 401),
      );
      expect((refused.length, answer.statusCode), (1, 401));
    });
  });
}
