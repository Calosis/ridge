class AmathubaException implements Exception {
  const AmathubaException(
    this.message, {
    this.signInRequired = false,
    this.statusCode,
  });

  final String message;
  final bool signInRequired;
  final int? statusCode;

  @override
  String toString() => message;
}
