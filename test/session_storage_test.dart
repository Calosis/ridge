import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';

/// Ridge on a phone whose secure storage came from another one, or is broken.
/// Apart from student_session_test.dart, whose stand-in for the storage cannot
/// be taken out again.
void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  tearDown(() => messenger.setMockMethodCallHandler(storage, null));

  var cookies = '';
  StudentPortal start() {
    final portal = StudentPortal(
      cookieReader: () async => cookies,
      cookieClearer: () async => cookies = '',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'personID': 123,
            'profileID': '13307',
            'authUserInfo': {'profileGroupId': '11769'},
            'firstname': 'Naledi',
          }),
          200,
        ),
      ),
    );
    addTearDown(portal.dispose);
    return portal;
  }

  test('What cannot be decrypted leaves a visitor who can sign in', () async {
    var asked = 0;
    messenger.setMockMethodCallHandler(storage, (_) async {
      asked++;
      throw PlatformException(code: 'BadPaddingException');
    });
    cookies = '';
    final portal = start();
    await portal.recall();
    expect(asked, greaterThan(0));
    expect(await portal.restore(), isFalse);
    expect(portal.session, StudentSession.visitor);

    cookies = 'test-session=opaque';
    expect(await portal.restore(), isTrue);
    expect(portal.session, StudentSession.active);
    await portal.signOut();
    expect(portal.session, StudentSession.visitor);
  });

  test('Storage that never answers does not hold up a start', () async {
    messenger.setMockMethodCallHandler(
      storage,
      (_) => Completer<Object?>().future,
    );
    cookies = 'test-session=opaque';
    final portal = start();
    await portal.recall().timeout(const Duration(seconds: 3));
    expect(portal.session, StudentSession.visitor);

    unawaited(portal.restore());
    await pumpEventQueue();
    expect(portal.session, StudentSession.active);
    await portal.signOut().timeout(const Duration(seconds: 9));
    expect(portal.session, StudentSession.visitor);
  });
}
