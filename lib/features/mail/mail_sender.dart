import '../../data/mail/mail_models.dart';

/// Services whose name is not simply their part of the address.
const _services = {'lib': 'UCT Libraries', 'icts': 'UCT ICTS'};

/// Parts of UCT's addresses that say where a mailbox is kept, not what it is.
const _mailHosts = {'mail', 'smtp', 'wf', 'www'};

/// Anyone can have an address here, so the domain says nothing about them.
const _public = {
  'gmail.com',
  'googlemail.com',
  'hotmail.com',
  'icloud.com',
  'live.com',
  'me.com',
  'outlook.com',
  'proton.me',
  'protonmail.com',
  'yahoo.com',
  'yahoo.co.za',
};

final _noReply = RegExp(
  r'(^|[-_.+])(no|do-?not|dont)[-_.]?reply',
  caseSensitive: false,
);

final _automatic = RegExp(
  r'^(notifications?|notify|alerts?|updates?|info|admin|system|service|support|'
  r'mailer(-daemon)?|postmaster)([-_.+]|$)',
  caseSensitive: false,
);

String _host(String address) =>
    address.substring(address.lastIndexOf('@') + 1).trim().toLowerCase();

/// Nobody reads what is sent to this address.
bool mailNoReply(String address) => _noReply.hasMatch(address.split('@').first);

/// Whether an address is one of UCT's own. The end of the domain decides:
/// `uct.ac.za.example.com` and `my-uct.ac.za` belong to somebody else.
bool mailFromUct(String address) {
  if (!address.contains('@')) return false;
  final host = _host(address);
  return const [
    'uct.ac.za',
    'myuct.ac.za',
  ].any((domain) => host == domain || host.endsWith('.$domain'));
}

/// The part of a domain that somebody registered: `takealot.com` for
/// `news.mail.takealot.com`, `fnb.co.za` for `mail.fnb.co.za`.
String _registered(String host) {
  final parts = host.split('.');
  final country =
      parts.length > 2 &&
      parts.last.length == 2 &&
      const {
        'ac',
        'co',
        'com',
        'edu',
        'gov',
        'net',
        'nom',
        'org',
        'school',
        'web',
      }.contains(parts[parts.length - 2]);
  final keep = country ? 3 : 2;
  return parts.length <= keep
      ? host
      : parts.sublist(parts.length - keep).join('.');
}

/// Something readable for a sender without a name.
///
/// Only UCT's own systems get a friendly name. For everyone else it is the
/// registered domain as it is, so that an address cannot dress up as someone
/// it is not. The full address stays one tap away.
String mailNameOf(String address) {
  final at = address.lastIndexOf('@');
  if (at < 1 || at == address.length - 1) return address;

  final local = address.substring(0, at), host = _host(address);
  if (!mailFromUct(address)) {
    final domain = _registered(host);
    return _public.contains(domain) ? address : domain;
  }
  if (!mailNoReply(address) && !_automatic.hasMatch(local)) return local;

  // `noreply@amathuba.uct.ac.za`: the part next to UCT's own domain.
  final parts = host.split('.');
  final part = parts.length > 3 ? parts[parts.length - 4] : '';
  if (part.isEmpty || _mailHosts.contains(part)) return 'UCT';
  return _services[part] ??
      (part.length <= 3
          ? part.toUpperCase()
          : '${part[0].toUpperCase()}${part.substring(1)}');
}

/// The writer of [message] under a name that can be read. A name that is itself
/// an address counts as none: it may not be the address the message came from.
MailPerson mailWriter(MailMessage message) {
  final address = message.senderAddress, name = message.senderName.trim();
  return MailPerson(
    name: name.isNotEmpty && (!name.contains('@') || address.isEmpty)
        ? name
        : address.isEmpty
        ? 'Unknown sender'
        : mailNameOf(address),
    address: address,
  );
}

/// The address to show next to the writer's name in a list, when the name was
/// made from it and it is not UCT's.
String? mailRowAddress(MailMessage message) {
  final name = message.senderName.trim(), address = message.senderAddress;
  if (address.isEmpty || mailFromUct(address)) return null;
  if (name.isNotEmpty && !name.contains('@')) return null;
  return mailNameOf(address) == address ? null : address;
}
