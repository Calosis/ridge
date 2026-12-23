import 'dart:convert';
import 'dart:typed_data';

import 'package:ridge/api/amathuba/amathuba_web_files.dart';

/// A drawn picture of 6 by 4 pixels.
final smallPicture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAYAAAAECAIAAAAiZtkUAAAAEUlEQVR4nGPQiOpBQwzkCgEAuPkZUUhugTIAAAAASUVORK5CYII=',
);

/// What Amathuba sends in place of a stored picture it does not give: 980 by
/// 200 see-through pixels. Only its first bytes matter here.
final standInPicture = Uint8List.fromList([
  ...const [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13],
  ...ascii.encode('IHDR'),
  ...const [0, 0, 3, 212, 0, 0, 0, 200, 8, 6, 0, 0, 0],
  ...List.filled(200, 0),
]);

const signInPage = '<!DOCTYPE html><html><body>Log in</body></html>';

/// The hidden page of Amathuba, with made-up answers.
class FakeWebFiles implements AmathubaWebFiles {
  FakeWebFiles(this.answer);

  final Future<AmathubaWebAnswer> Function(Uri address) answer;
  final asked = <Uri>[];
  bool closed = false;

  @override
  Future<AmathubaWebAnswer> read(Uri address, {required int maxBytes}) {
    asked.add(address);
    return answer(address);
  }

  @override
  void close() => closed = true;
}

AmathubaWebAnswer webAnswer(
  Uri ended, {
  int status = 200,
  String type = 'image/png',
  List<int>? body,
  bool tooBig = false,
}) => (
  status: status,
  ended: ended,
  type: type,
  body: body == null ? null : Uint8List.fromList(body),
  tooBig: tooBig,
);
