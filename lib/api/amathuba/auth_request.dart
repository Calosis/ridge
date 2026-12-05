import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../data/amathuba/amathuba_exception.dart';

/// Public native-client configuration recovered from the installed Pulse APK.
/// Only our own interactive authorization responses are accepted; no Pulse
/// session credentials are imported. No institution discovery is performed.
class AmathubaAuthRequest {
  AmathubaAuthRequest() : verifier = randomValue(), state = randomValue();

  final String verifier;
  final String state;

  static const tenantId = '6d665046-9dc7-49c8-9521-c482b938d31f';
  static const clientId = '73b7099f-d148-46f7-95cc-4b957cdf0f75';
  static const redirect = 'brightspacepulse://auth';

  static String randomValue() {
    final random = Random.secure();
    final bytes = List.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  Uri get url {
    final challenge = sha256.convert(ascii.encode(verifier));
    final encodedChallenge = base64UrlEncode(challenge.bytes)
        .replaceAll('=', '');

    return Uri.https('auth.brightspace.com', '/oauth2/auth', {
      'client_id': clientId,
      'response_type': 'code',
      'redirect_uri': redirect,
      'tenant_id': tenantId,
      'state': state,
      'scope': '*:*:read core:*:*',
      'code_challenge': encodedChallenge,
      'code_challenge_method': 'S256',
    });
  }

  bool isCallback(Uri uri) =>
      uri.scheme == 'brightspacepulse' &&
      uri.host == 'auth' &&
      (uri.path.isEmpty || uri.path == '/');

  String codeFrom(Uri uri) {
    if (!isCallback(uri) || uri.queryParameters['state'] != state) {
      throw const AmathubaException(
        'Sign-in response could not be verified. Please try again.',
      );
    }
    if (uri.queryParameters['error'] != null) {
      throw const AmathubaException(
        'Amathuba sign-in was declined. Please try again.',
      );
    }

    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw const AmathubaException('Amathuba did not return a sign-in code.');
    }

    return code;
  }
}
