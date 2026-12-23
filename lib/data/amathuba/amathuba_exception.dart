import '../trouble.dart';

export '../trouble.dart';

class AmathubaException implements TroubleException {
  /// [message] in plain words, for something that needs its own. Everything
  /// else is one of the kinds of [Trouble].
  const AmathubaException(
    String message, {
    this.signInRequired = false,
    this.statusCode,
    this.detail,
  }) : _own = message,
       _trouble = null;

  /// The usual words for [trouble], or a better [message] for this case.
  const AmathubaException.of(
    Trouble trouble, {
    bool? signInRequired,
    this.statusCode,
    String? message,
    this.detail,
  }) : _own = message,
       _trouble = trouble,
       signInRequired = signInRequired ?? trouble == Trouble.signIn;

  final String? _own;
  final Trouble? _trouble;
  final bool signInRequired;
  final int? statusCode;

  /// What happened, for developers. [toString] leaves it out, so that it cannot
  /// end up on a page.
  final String? detail;

  @override
  String get who => 'Amathuba';

  @override
  Trouble get trouble =>
      _trouble ?? (signInRequired ? Trouble.signIn : Trouble.other);

  @override
  String get message => _own ?? trouble.words(who);

  @override
  String toString() => message;
}
