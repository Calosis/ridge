import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/amathuba/amathuba_client.dart';
import 'package:ridge/api/amathuba/amathuba_web_files.dart';
import 'package:ridge/api/transport/public_file_reader.dart';
import 'package:ridge/data/amathuba/course_address.dart';
import 'package:ridge/data/picture_type.dart';

import 'support/amathuba_fixtures.dart';
import 'support/course_pictures.dart';

const _course = '/content/enforced/12345-CSC2002S_2026/map.png';
const _stored = '/d2l/common/viewFile.d2lfile/Database/MTIz/graph.png?ou=12345';

http.Response _picture([List<int>? bytes]) => http.Response.bytes(
  bytes ?? smallPicture,
  200,
  headers: {'content-type': 'image/png'},
);

http.Response _to(String address) =>
    http.Response('', 302, headers: {'location': address});

Matcher _fails(Trouble trouble, [String? words]) => throwsA(
  isA<AmathubaException>()
      .having((e) => e.trouble, 'trouble', trouble)
      .having((e) => e.message, 'message', words ?? anything),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final noWeb = FakeWebFiles((_) => fail('The web sign-in was not needed'));
  final noPublic = PublicFileReader(
    client: MockClient((r) => fail('No other site was meant')),
  );

  Future<AmathubaClient> clientWith(
    Future<http.Response> Function(http.Request) handle, {
    FakeWebFiles? web,
    PublicFileReader? public,
  }) async {
    final client = await learningClient(
      handle,
      webFiles: () => web ?? noWeb,
      publicFiles: public ?? noPublic,
    );
    client.courseFiles.hold('a text');
    return client;
  }

  test('an address says how it has to be asked', () {
    CourseAddressKind kind(String source) => CourseAddress(source).kind;
    expect(kind(_course), CourseAddressKind.courseFile);
    expect(
      kind('https://amathuba.uct.ac.za/content/enforced/1-A/Week 1.png'),
      CourseAddressKind.courseFile,
    );
    expect(kind(_stored), CourseAddressKind.storedFile);
    expect(
      kind('/d2l/lp/files/temp/Image.png/View'),
      CourseAddressKind.tempFile,
    );
    expect(
      kind('/d2l/api/le/1.95/1/news/2/attachments/3'),
      CourseAddressKind.api,
    );
    expect(
      kind(
        '/d2l/common/dialogs/quickLink/quickLink.d2l?ou=1&type=coursefile&fileId=A.pdf',
      ),
      CourseAddressKind.fileLink,
    );
    expect(kind('data:image/png;base64,AAAA'), CourseAddressKind.embedded);
    expect(kind('cid:image001.png@01D'), CourseAddressKind.mailPart);
    expect(kind('http://example.org/a.png'), CourseAddressKind.web);
    expect(
      kind('https://amathuba.uct.ac.za.example.org/content/a.png'),
      CourseAddressKind.web,
    );
    expect(kind('file:///etc/passwd'), CourseAddressKind.none);
    expect(kind('javascript:alert(1)'), CourseAddressKind.none);
    expect(kind(''), CourseAddressKind.none);
  });

  test('a text can not make the account do anything', () {
    for (final address in [
      '/d2l/logout',
      '/content/../d2l/logout',
      '/content/%2e%2e/d2l/logout',
      '/D2L/LOGIN?target=x',
      '/d2l/lp/auth/saml/login',
      '/d2l/lms/group/user_group_leave.d2l?ou=1',
      '/d2l/lp/files/temp/Image.png/Delete',
      '/d2l/lp/files/temp/Image.png/x/View',
      '/d2l/lp/files/temp/View',
      '/d2l/common/dialogs/quickLink/quickLink.d2l?type=survey',
    ]) {
      expect(CourseAddress(address).kind.needsSignIn, isFalse, reason: address);
    }
  });

  test('a picture of the course comes with the sign-in, once', () async {
    final asked = <http.Request>[];
    final client = await clientWith((r) async {
      asked.add(r);
      return _picture();
    });
    final both = await Future.wait([
      client.courseFiles.picture(_course),
      client.courseFiles.picture(_course),
    ]);
    final again = await client.courseFiles.picture(_course);

    expect(asked.single.url.path, _course);
    expect(asked.single.headers['Authorization'], 'Bearer own-access');
    expect(asked.single.followRedirects, isFalse);
    expect(both.first.bytes, smallPicture);
    expect(again.type, 'image/png');
  });

  test('the token stays with Amathuba, also after a redirect', () async {
    final seen = <http.Request>[];
    final client = await clientWith(
      (r) async => _to('https://files.example.org/abc/map.png?key=1'),
      public: PublicFileReader(
        client: MockClient((r) async {
          seen.add(r);
          return seen.length == 1 ? _to('/abc/other.png') : _picture();
        }),
      ),
    );
    expect((await client.courseFiles.picture(_course)).bytes, smallPicture);

    expect(seen, hasLength(2));
    for (final request in seen) {
      expect(request.url.host, 'files.example.org');
      expect(request.followRedirects, isFalse);
      expect(
        request.headers.keys.map((name) => name.toLowerCase()),
        isNot(anyOf(contains('authorization'), contains('cookie'))),
      );
    }
  });

  test('a redirect does not lead to an address inside a network', () async {
    for (final address in [
      'https://127.0.0.1/a.png',
      'https://router.local/a.png',
      'https://user:pass@example.org/a.png',
      'ftp://example.org/a.png',
    ]) {
      final client = await clientWith((r) async => _to(address));
      await expectLater(
        client.courseFiles.picture(_course),
        _fails(Trouble.notAllowed),
        reason: address,
      );
    }
  });

  test('pictures on other sites are read without any sign-in', () async {
    final client = await clientWith(
      (r) => fail('Amathuba was asked'),
      public: PublicFileReader(
        client: MockClient((r) async {
          expect(r.headers.containsKey('Authorization'), isFalse);
          return _picture();
        }),
      ),
    );
    final file = await client.courseFiles.picture('http://example.org/a.png');
    expect(file.bytes, smallPicture);
  });

  test('where the token is refused, the web sign-in helps', () async {
    var tokens = 0;
    final web = FakeWebFiles(
      (address) async => webAnswer(address, body: smallPicture),
    );
    final client = await clientWith((r) async {
      tokens++;
      return _to('/d2l/login?target=x&sessionExpired=0');
    }, web: web);
    final files = client.courseFiles;

    await Future.wait([
      for (var i = 0; i < 4; i++)
        files.picture('/content/enforced/12345-CSC2002S_2026/$i.png'),
    ]);
    // Only the first of its kind had to find out.
    expect(tokens, 1);
    expect(web.asked, hasLength(4));

    // Another kind finds out for itself.
    await files.picture(_stored);
    expect(tokens, 2);

    files.release('a text');
    expect(web.closed, isTrue);
  });

  test('an ended web sign-in is said once and asked again when told', () async {
    var signedIn = false;
    final web = FakeWebFiles(
      (address) async => signedIn
          ? webAnswer(address, body: smallPicture)
          : webAnswer(
              Uri.parse('https://amathuba.uct.ac.za/d2l/login?target=x'),
              type: 'text/html',
            ),
    );
    final client = await clientWith((r) async => _to('/d2l/login'), web: web);
    final files = client.courseFiles;
    const second = '/content/enforced/12345-CSC2002S_2026/second.png';

    await expectLater(files.picture(_course), _fails(Trouble.signIn));
    await expectLater(files.picture(second), _fails(Trouble.signIn));
    expect(web.asked, hasLength(1));
    expect(client.connected, isTrue);

    var told = 0;
    files.addListener(() => told++);
    signedIn = true;
    files.askAgain(signedIn: true);
    expect(told, 1);
    expect((await files.picture(_course)).bytes, smallPicture);
  });

  test('the empty picture of Amathuba is no picture', () async {
    expect(isStandIn(standInPicture), isTrue);
    expect(isStandIn(smallPicture), isFalse);

    // Nobody knows yet whether the web sign-in is there.
    final web = FakeWebFiles(
      (address) async => webAnswer(
        address,
        body: address.path.contains('/content/')
            ? smallPicture
            : standInPicture,
      ),
    );
    final client = await clientWith(
      (r) async => r.url.path.startsWith('/content/')
          ? _to('/d2l/login')
          : _picture(standInPicture),
      web: web,
    );
    await expectLater(
      client.courseFiles.picture(_stored),
      _fails(Trouble.signIn),
    );
    // It is there, so the picture itself is not.
    await client.courseFiles.picture(_course);
    await expectLater(
      client.courseFiles.picture(_stored),
      _fails(Trouble.gone),
    );
  });

  test('what is too big or no picture is not shown', () async {
    // An answer that says so is not read at all.
    var read = false;
    await expectLater(
      bodyOf(
        http.StreamedResponse(
          Stream.fromFuture(Future(() => [1])).map((chunk) {
            read = true;
            return chunk;
          }),
          200,
          contentLength: 99000000,
        ),
        1000,
        patience: const Duration(seconds: 1),
        stopped: () => false,
      ),
      throwsA(isA<FileTooBig>()),
    );
    expect(read, isFalse);

    final growing = await clientWith(
      (r) async => _picture(Uint8List(13 * 1024 * 1024)),
    );
    await expectLater(
      growing.courseFiles.picture(_course),
      _fails(Trouble.other, 'It is too big to show here.'),
    );

    final text = await clientWith(
      (r) async => http.Response(
        'not a picture',
        200,
        headers: {'content-type': 'image/png'},
      ),
    );
    await expectLater(
      text.courseFiles.picture(_course),
      _fails(Trouble.changed),
    );

    // A sign-in page that calls itself fine.
    final page = await clientWith(
      (r) async => http.Response(
        signInPage,
        200,
        headers: {'content-type': 'text/html'},
      ),
      web: FakeWebFiles(
        (address) async => webAnswer(address, body: smallPicture),
      ),
    );
    expect((await page.courseFiles.picture(_course)).bytes, smallPicture);
  });

  test('trouble keeps its meaning', () async {
    for (final (status, trouble) in [
      (404, Trouble.gone),
      (429, Trouble.busy),
      (500, Trouble.noAnswer),
    ]) {
      final client = await clientWith((r) async => http.Response('', status));
      await expectLater(
        client.courseFiles.picture(_course),
        _fails(trouble),
        reason: '$status',
      );
    }
    final offline = await clientWith(
      (r) async => throw http.ClientException('no network'),
    );
    await expectLater(
      offline.courseFiles.picture(_course),
      _fails(Trouble.offline),
    );
    final mail = await clientWith((r) => fail('Nothing to ask'));
    await expectLater(
      mail.courseFiles.picture('cid:image001.png'),
      _fails(Trouble.other),
    );
  });

  test('nothing is left for the next account', () async {
    final answer = Completer<http.Response>();
    var asked = 0;
    final client = await clientWith((r) {
      asked++;
      return asked == 1 ? Future.value(_picture()) : answer.future;
    });
    final files = client.courseFiles;
    await files.picture(_course);
    final account = files.account;

    // One is still on its way when the student leaves, another waits for it.
    final late = expectLater(files.picture(_stored), throwsA(anything));
    final behind = expectLater(
      files.picture('$_stored&second=1'),
      throwsA(anything),
    );
    await pumpEventQueue();
    await client.disconnect();
    answer.complete(_picture());
    await late;
    await behind;

    expect(files.account, isNot(account));
    expect(asked, 2);
    // Kept from before, it would come without being asked for.
    await expectLater(files.picture(_course), _fails(Trouble.signIn));
  });

  group('the web sign-in of one student', () {
    late int removals;
    late bool removable;
    late List<FakeWebFiles> pages;

    Future<AmathubaClient> connected() async {
      removals = 0;
      removable = true;
      pages = [];
      final client = await learningClient(
        (r) async => r.url.host == 'auth.brightspace.com'
            ? learningResponse({
                'access_token': 'next-access',
                'refresh_token': 'next-refresh',
                'expires_in': 3600,
              })
            : _to('/d2l/login'),
        removeWebSignIn: () async {
          removals++;
          return removable;
        },
        webFiles: () {
          pages.add(
            FakeWebFiles(
              (address) async => webAnswer(address, body: smallPicture),
            ),
          );
          return pages.last;
        },
      );
      client.courseFiles.hold('a text');
      return client;
    }

    Future<void> connectAnother(AmathubaClient client) async {
      // As the sign-in page does.
      await client.forgetWebSignIn();
      final request = AmathubaAuthRequest();
      await client.signIn(
        request,
        Uri.parse('brightspacepulse://auth?state=${request.state}&code=test'),
      );
    }

    test('goes when Amathuba is disconnected', () async {
      final client = await connected();
      await client.courseFiles.picture(_course);
      await client.disconnect();
      expect(removals, 1);
      expect(pages.single.closed, isTrue);

      await expectLater(
        client.courseFiles.picture(_course),
        _fails(Trouble.signIn),
      );
      expect(pages, hasLength(1));
    });

    test('is new for the next one', () async {
      final client = await connected();
      await client.disconnect();
      await connectAnother(client);
      expect(removals, 2);
      expect((await client.courseFiles.picture(_course)).bytes, smallPicture);
      expect(pages, hasLength(1));
    });

    test('is left alone while an account stays connected', () async {
      final client = await connected();
      // Connected by an earlier Ridge, which kept no note about it.
      await client.courseFiles.picture(_course);
      expect(removals, 0);

      // The student opened the sign-in page and changed their mind.
      await client.forgetWebSignIn();
      expect(client.connected, isTrue);
      final later = AmathubaClient(removeWebSignIn: () async => true);
      await later.restore();
      expect(later.connected, isTrue);
    });

    test('is not used when an earlier one may be left', () async {
      final client = await connected();
      removable = false;
      await client.disconnect();
      await connectAnother(client);
      await expectLater(
        client.courseFiles.picture(_course),
        _fails(Trouble.signIn),
      );

      // Nor after Ridge was closed and opened.
      final later = AmathubaClient(
        httpClient: MockClient((r) async => _to('/d2l/login')),
        webFiles: () => fail('Asked with a sign-in of unknown origin'),
      );
      await later.restore();
      expect(later.connected, isTrue);
      later.courseFiles.hold('a text');
      await expectLater(
        later.courseFiles.picture(_course),
        _fails(Trouble.signIn),
      );

      // Signing in once more, now without the old one, settles it.
      removable = true;
      await connectAnother(client);
      await client.courseFiles.picture(_course);
      expect(pages, hasLength(1));
    });

    test('counts as left when the phone does not say', () async {
      const channel = MethodChannel('ridge/session');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(await removeAmathubaWebSignIn(), isFalse);

      // Both have to be rid of it: Amathuba, and where the token comes from.
      final calls = <String>[];
      for (final left in [
        <String>[],
        ['amathuba.uct.ac.za'],
        ['auth.brightspace.com'],
        ['amathuba.uct.ac.za', 'auth.brightspace.com'],
      ]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return left;
        });
        expect(await removeAmathubaWebSignIn(), left.isEmpty, reason: '$left');
      }
      expect(calls.toSet(), {'clearAmathubaSession'});
    });
  });

  test('the log says the kind of address and never the address', () async {
    final lines = <String>[];
    final client = await clientWith((r) async => _picture());
    await runZoned(
      () => client.courseFiles.picture(_course),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => lines.add(line),
      ),
    );
    // Silent, unless the app was built to find a fault.
    expect(
      lines,
      const bool.fromEnvironment('RIDGE_LOG')
          ? ['RIDGE answer picture course file, token: 200 image/png']
          : isEmpty,
    );
  });

  test('a picture is known by its bytes', () {
    Uint8List of(String text) => Uint8List.fromList(utf8.encode(text));
    expect(pictureTypeOf(smallPicture), 'image/png');
    expect(
      pictureTypeOf(of('<?xml version="1.0"?>\n<svg xmlns="x"></svg>')),
      'image/svg+xml',
    );
    expect(pictureTypeOf(of(signInPage)), isNull);
    expect(pictureTypeOf(Uint8List(0)), isNull);
  });
}
