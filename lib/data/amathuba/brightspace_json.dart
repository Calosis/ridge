import 'amathuba_exception.dart';

String brightspaceId(Object? value) {
  final id = value?.toString() ?? '';
  if (!RegExp(r'^\d+$').hasMatch(id)) {
    throw const AmathubaException(
      'Amathuba returned an invalid item identifier.',
    );
  }

  return id;
}

Map<String, dynamic> brightspaceObject(dynamic value) {
  if (value is! Map) {
    throw const AmathubaException(
      'Amathuba returned incomplete information. Please retry.',
    );
  }

  return Map<String, dynamic>.from(value);
}

List<Map<String, dynamic>> brightspaceRows(dynamic value) {
  if (value is! List) {
    throw const AmathubaException(
      'Amathuba returned an incomplete list. Please retry.',
    );
  }

  return value.map(brightspaceObject).toList();
}
