import 'package:flutter/services.dart';

String attachmentFileName(String value) {
  var name = value.replaceAll(RegExp(r'[\\/\x00-\x1f\x7f]'), '_').trim();
  while (name.startsWith('.')) {
    name = name.substring(1);
  }
  if (name.isEmpty) name = 'attachment';
  if (name.length > 180) {
    final dot = name.lastIndexOf('.');
    final suffix = dot >= 0 && name.length - dot < 16
        ? name.substring(dot)
        : '';
    name = '${name.substring(0, 180 - suffix.length)}$suffix';
  }
  return name;
}

Future<bool> saveMailAttachment(
  String name,
  String contentType,
  Uint8List bytes,
) async =>
    await const MethodChannel('ridge/session')
        .invokeMethod<bool>('saveMailAttachment', {
          'name': attachmentFileName(name),
          'contentType': contentType,
          'bytes': bytes,
        }) ??
    false;
