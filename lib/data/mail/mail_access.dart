import 'dart:convert';

/// The Microsoft Graph permissions Ridge can use, if UCT asked for them.
///
/// Ridge never asks for more. It works with whatever the token it was given
/// allows, and leaves the rest to Outlook web.
enum MailPermission {
  /// Move, archive, delete, mark as read or unread, flag and save drafts.
  readWrite('Mail.ReadWrite'),

  /// Send, reply and forward.
  send('Mail.Send');

  const MailPermission(this.scope);

  final String scope;
}

/// What Ridge may do in the mailbox that is signed in.
///
/// This only decides what to offer. Microsoft decides what happens: a request
/// it refuses is remembered in [refused] until the account or the connection
/// changes.
class MailAccess {
  const MailAccess({this.scopes, this.refused = const {}});

  static const unknown = MailAccess();

  /// The permissions named in the token, or null when it does not say.
  final Set<String>? scopes;
  final Set<MailPermission> refused;

  bool get known => scopes != null;

  bool _granted(MailPermission permission) =>
      !refused.contains(permission) &&
      (scopes?.any((s) => s.toLowerCase() == permission.scope.toLowerCase()) ??
          false);

  /// Move, archive, delete, mark as unread, and keep drafts.
  bool get organise => _granted(MailPermission.readWrite);

  /// Mark as read and flag. Ridge has always tried these, so they are offered
  /// until the token or Outlook says no.
  bool get mark =>
      organise || !known && !refused.contains(MailPermission.readWrite);

  /// Write and send mail.
  bool get send => _granted(MailPermission.send);

  MailAccess refuse(MailPermission permission) =>
      MailAccess(scopes: scopes, refused: {...refused, permission});

  /// Reads the `scp` claim of a delegated token.
  ///
  /// The signature is not checked, because nothing is protected by the answer.
  /// A token that cannot be read is [unknown], never "everything".
  static MailAccess ofToken(String token) {
    final parts = token.split('.');
    if (parts.length != 3 || parts[1].length > 64 * 1024) return unknown;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final scopes = claims is Map ? claims['scp'] : null;
      if (scopes is! String || scopes.trim().isEmpty) return unknown;
      return MailAccess(scopes: scopes.trim().split(RegExp(r'\s+')).toSet());
    } on FormatException {
      return unknown;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is MailAccess &&
      other.known == known &&
      _same(other.scopes ?? const {}, scopes ?? const {}) &&
      _same(other.refused, refused);

  static bool _same(Set<Object> a, Set<Object> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(scopes ?? const {}),
    Object.hashAllUnordered(refused),
  );
}
