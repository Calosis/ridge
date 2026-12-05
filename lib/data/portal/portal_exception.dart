class PortalException implements Exception {
  const PortalException(this.message, {this.requiresLogin = false});

  final String message;
  final bool requiresLogin;

  @override
  String toString() => message;
}

class MailConnectionRequired extends PortalException {
  const MailConnectionRequired([
    super.message = 'Connect Outlook using your UCT Microsoft account.',
  ]);
}
