import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../data/documents/ridge_document.dart';
import '../../data/trouble.dart';
import '../transport/public_http_client.dart';
import 'robot_rules.dart';

/// The link leads to a web page and not to a file, or to a site Ridge does not
/// take files from.
class NotADocument implements Exception {
  const NotADocument();
}

/// How many bytes are here, and of how many when the server said so.
typedef DownloadProgress = ({int here, int? all});

/// Fetches the forms, timetables, handbooks and maps that UCT publishes for
/// everybody.
///
/// Requests carry nothing about the student and no cookies. A file behind a
/// sign-in is fetched by the client that owns that session, never here.
class PublicDocuments {
  PublicDocuments({http.Client? client})
    : _http = PublicHttpClient(client: client);

  final PublicHttpClient _http;

  /// The biggest handbooks have about ten million bytes.
  static const maxBytes = 40 * 1000 * 1000;

  /// UCT services with a sign-in of their own.
  static const _signedIn = {
    'adfs.uct.ac.za',
    'amathuba.uct.ac.za',
    'bookmyresource.uct.ac.za',
    'examtimetable.uct.ac.za',
    'login.uct.ac.za',
    'mycareer.uct.ac.za',
    'sso.uct.ac.za',
    'sts.uct.ac.za',
    'studentsonline.uct.ac.za',
  };

  /// UCT's own sites. Whoever writes to one of them wrote for everybody.
  static bool trusts(String host) =>
      (host == 'uct.ac.za' || host.endsWith('.uct.ac.za')) &&
      !_signedIn.contains(host.replaceFirst(RegExp(r'^www\.'), ''));

  /// Addresses like /media/819597 lead to the file they are about.
  static final _file = RegExp(
    r'\.(pdf|png|jpe?g|gif|webp|docx?|xlsx?|pptx?)$|'
    r'^/(\w+/)?media/\d+/?$',
    caseSensitive: false,
  );

  /// Whether [address] is a file that Ridge can fetch for a student.
  static bool has(Uri address) =>
      _isPublic(address) && _file.hasMatch(address.path);

  static bool _isPublic(Uri address) =>
      address.scheme == 'https' &&
      address.userInfo.isEmpty &&
      !address.hasPort &&
      trusts(address.host);

  static const _patience = Duration(minutes: 3);

  /// Until a file begins to arrive. The rest is a matter of its size.
  static const _silence = Duration(seconds: 25);
  static const _headers = {
    'User-Agent': 'Mozilla/5.0 (compatible; CampusReader/1.0)',
    'Accept-Language': 'en-ZA,en;q=0.8',
  };

  /// What each site asked of programs, while Ridge runs.
  static final _robots = <String, RobotRules>{};

  @visibleForTesting
  static void forgetRobots() => _robots.clear();

  /// The rules of the site that has [address]. Null when they lead somewhere
  /// Ridge does not follow, and then its files open as web pages. While the
  /// site is out of order this throws, and the student can try again.
  Future<RobotRules?> _rules(Uri address) async {
    final host = address.host;
    var rules = _robots[host];
    if (rules == null) {
      final PublicReply reply;
      try {
        // The answer counts for the site that was asked, also when it comes
        // from another one, as for uct.ac.za and www.uct.ac.za.
        reply = await _http.fetch(
          Uri.https(host, '/robots.txt'),
          allows: trusts,
          timeout: _silence,
          maxBytes: 500 * 1000,
          headers: _headers,
        );
      } on FormatException {
        return null;
      }
      if (reply.status >= 500 || _isPage(reply)) throw Trouble.noAnswer;
      _robots[host] = rules = RobotRules.of(reply.status, reply.bytes);
    }
    return rules;
  }

  /// A web page in place of what was asked for.
  static bool _isPage(PublicReply reply) =>
      reply.status == 200 &&
      (reply.headers['content-type'] ?? '').toLowerCase().contains('html');

  /// Every address on the way has to be one that [has] accepts or a file of the
  /// same site, and one that the site lets programs read.
  Future<RidgeDocument> read(
    Uri address, {
    void Function(DownloadProgress progress)? onProgress,
  }) async {
    if (!has(address)) throw const NotADocument();

    final started = Stopwatch()..start();
    var from = address;
    PublicReply? reply;
    for (var site = 0; reply == null; site++) {
      if (site == 3) throw const NotADocument();
      final rules = await _rules(from);
      if (rules == null || !rules.allow(from)) throw const NotADocument();
      try {
        reply = await _http.fetch(
          from,
          allows: (host) => host == from.host,
          timeout: _patience - started.elapsed,
          silence: _silence,
          askTwice: !rules.wantsPauses,
          maxBytes: maxBytes,
          headers: const {
            ..._headers,
            'Accept': 'application/pdf,image/*;q=0.9,*/*;q=0.8',
          },
          onProgress: onProgress == null
              ? null
              : (here, all) => onProgress((here: here, all: all)),
        );
      } on OutsideSourceException catch (error) {
        final next = Uri.tryParse('${error.source}');
        if (next == null || !_isPublic(next)) throw const NotADocument();
        from = next;
      }
    }
    switch (reply.status) {
      case 200:
        break;
      case 404 || 410:
        throw Trouble.gone;
      default:
        throw Trouble.noAnswer;
    }
    final document = RidgeDocument(
      bytes: reply.bytes,
      name: _name(reply),
      contentType: (reply.headers['content-type'] ?? '')
          .split(';')
          .first
          .trim(),
    );
    if (document.kind == DocumentKind.page) {
      // An address that still names a file gave a page in its place, as a site
      // in trouble does. The browser would show that page and not the file.
      throw has(reply.address) ? Trouble.noAnswer : const NotADocument();
    }
    return document;
  }

  /// What the site calls the file, or the last part of its address.
  static String _name(PublicReply reply) {
    final said = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(reply.headers['content-disposition'] ?? '')?[1];
    return said ??
        reply.address.pathSegments
            .where((part) => part.isNotEmpty)
            .lastOrNull ??
        'document';
  }

  void close() => _http.close();
}
