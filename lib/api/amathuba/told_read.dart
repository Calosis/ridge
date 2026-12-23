import '../../data/amathuba/amathuba_exception.dart';
import '../transport/field_log.dart';
import '../transport/request_log.dart';

/// What went wrong, without anything that was in an answer.
String causeForLog(Object error) => switch (error) {
  AmathubaException(:final trouble, :final statusCode, :final detail) => [
    trouble.name,
    if (statusCode != null) 'status $statusCode',
    ?detail,
  ].join(', '),
  _ => '${error.runtimeType}',
};

/// Reads something and understands it. A build that looks for the cause of a
/// failure says which of the two did not work: the kind of trouble, or the
/// names and kinds of the fields that came. Never a value.
Future<T> toldRead<T>(
  String what, {
  required Future<Object?> Function() read,
  required T Function(Object? answer) understand,
}) async {
  final Object? answer;
  try {
    answer = await read();
  } catch (error) {
    logAnswer(what, 'not read, ${causeForLog(error)}');
    rethrow;
  }
  try {
    final result = understand(answer);
    logAnswer(what, 'understood');
    return result;
  } catch (error) {
    logAnswer(what, 'not understood, ${causeForLog(error)}');
    logFieldsOf(what, answer);
    rethrow;
  }
}
