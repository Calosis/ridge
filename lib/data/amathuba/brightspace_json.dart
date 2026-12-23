import 'amathuba_exception.dart';

String brightspaceId(Object? value) {
  final id = value?.toString() ?? '';
  if (!RegExp(r'^\d+$').hasMatch(id)) {
    throw const AmathubaException.of(Trouble.noAnswer, detail: 'Not an id');
  }

  return id;
}

Map<String, dynamic> brightspaceObject(dynamic value) {
  if (value is! Map) {
    throw const AmathubaException.of(Trouble.noAnswer, detail: 'Not an object');
  }

  return Map<String, dynamic>.from(value);
}

List<Map<String, dynamic>> brightspaceRows(dynamic value) {
  if (value is! List) {
    throw const AmathubaException.of(Trouble.noAnswer, detail: 'Not a list');
  }

  return value.map(brightspaceObject).toList();
}
