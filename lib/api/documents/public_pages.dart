import 'public_documents.dart';

/// The pages that UCT publishes for everybody. Ridge shows them in a frame of
/// its own, `UctPage`, and nothing else gets into that frame: it shares its
/// cookies with the student's sign-in.
abstract final class PublicPages {
  /// Whether [address] is such a page. UCT's sites with a sign-in of their own
  /// are not, and neither is a file.
  static bool has(Uri address) =>
      address.scheme == 'https' &&
      address.userInfo.isEmpty &&
      !address.hasPort &&
      (PublicDocuments.trusts(address.host) || _isManual(address)) &&
      !PublicDocuments.has(address) &&
      !_download.hasMatch(address.path);

  /// The exam site asks for a sign-in, but not for its book of rules.
  static bool _isManual(Uri address) =>
      address.host == 'examtimetable.uct.ac.za' &&
      RegExp(r'\.html?$', caseSensitive: false).hasMatch(address.path);

  /// What a web view cannot show and a browser can save.
  static final _download = RegExp(
    r'\.(zip|rar|7z|csv|txt|rtf|od[pst]|epub|ics|mp3|m4a|wav|mp4|mov|avi|apk|'
    r'exe|msi|dmg|mobileconfig|xml|json|svg|tiff?|ppsx?|docm|xlsm)$',
    caseSensitive: false,
  );

  /// [address] as Ridge may ask for it: https in place of http, and null for
  /// what is neither a page nor a number, a message or a place.
  static Uri? secure(Uri? address) => switch (address) {
    final Uri plain when plain.isScheme('http') && !plain.hasPort =>
      plain.replace(scheme: 'https'),
    Uri(scheme: 'https' || 'tel' || 'mailto' || 'sms' || 'geo') => address,
    _ => null,
  };
}
