import '../trouble.dart';

export '../trouble.dart';

/// Something at UCT, in the library or in Outlook did not work.
class PortalException implements TroubleException {
  /// [message] in plain words, for something that needs its own: "Choose an
  /// answer first." Everything else is one of the kinds of [Trouble].
  const PortalException(
    String message, {
    this.requiresLogin = false,
    this.offline = false,
    this.who = 'UCT',
    this.detail,
  }) : _own = message,
       _trouble = null;

  /// The usual words for [trouble], or a better [message] for this case.
  const PortalException.of(
    Trouble trouble, {
    this.who = 'UCT',
    bool? requiresLogin,
    String? message,
    this.detail,
  }) : _own = message,
       _trouble = trouble,
       requiresLogin = requiresLogin ?? trouble == Trouble.signIn,
       offline = trouble == Trouble.offline;

  final String? _own;
  final Trouble? _trouble;
  final bool requiresLogin;

  /// There was no connection. Without this UCT was reached, or took too long.
  final bool offline;

  @override
  final String who;

  /// What happened, for developers. [toString] leaves it out, so that it cannot
  /// end up on a page.
  final String? detail;

  @override
  Trouble get trouble =>
      _trouble ??
      (offline
          ? Trouble.offline
          : requiresLogin
          ? Trouble.signIn
          : Trouble.other);

  @override
  String get message => _own ?? trouble.words(who);

  @override
  String toString() => message;
}

class MailConnectionRequired extends PortalException {
  const MailConnectionRequired([
    super.message = 'Sign in to Outlook to see your mail.',
  ]) : super(who: 'Outlook');
}
