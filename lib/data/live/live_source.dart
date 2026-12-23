import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' show Document;
import 'package:html/parser.dart' as html_parser;

import '../freshness.dart';
import 'official_pages.dart';

/// One official page or feed that Ridge reads while it runs, and how.
///
/// Declare it `const`, at the top level of the feature that shows it:
///
/// ```dart
/// const libraryHours = LiveSource(
///   id: 'campus_info.library_hours',
///   page: OfficialPage.libraryHours,
///   parse: parseLibraryHours,
///   goodFor: GoodFor.today,
/// );
/// ```
///
/// One address per item, such as the page of a single event, is a source made
/// at run time with its own [id], [address], [opens] and a [keep].
@immutable
class LiveSource<T extends Object> {
  const LiveSource({
    required this.id,
    required this.page,
    this.address,
    this.opens,
    this.hosts = const {},
    this.keepOnly,
    required this.parse,
    this.plausible,
    this.freshFor = const Duration(hours: 6),
    required this.goodFor,
    this.timeout = const Duration(seconds: 25),
    this.maxBytes = 1500000,
    this.keep,
    this.crawlDelay = Duration.zero,
  });

  /// Also the name of the saved copy on the phone, so never use one again for
  /// something else. Lower-case letters, digits, dots, dashes and underscores.
  final String id;

  /// What a student opens to read it for themselves.
  final OfficialPage page;

  /// What Ridge reads, when that is a feed behind [page] and not the page.
  final String? address;

  /// What a student opens, when that is a page of its own under [page].
  final Uri? opens;

  /// Hosts a redirect may lead to, besides the source's own with and without
  /// "www.". A redirect to anywhere else is refused.
  final Set<String> hosts;

  /// Cuts a page down to the part that is needed, before [parse] sees it and
  /// before it is saved. For a page that is many times bigger than that part.
  /// A top-level or static function, because it runs in another isolate.
  ///
  /// Throws a [FormatException] when the part is not there. Give the source a
  /// new [id] when this starts to cut differently: as long as the page itself
  /// stays the same, the old cut is what is saved.
  final Uint8List Function(Uint8List page)? keepOnly;

  /// Turns a reply into plain data. A top-level or static function: a big page
  /// is parsed in another isolate.
  ///
  /// Throws a [FormatException] when it does not recognise what it got. "There
  /// is nothing at the moment" is an answer only once the page was recognised.
  final T Function(LiveReply reply) parse;

  /// Compares what was just read with the copy from before. When this is
  /// false the page counts as changed and the good copy stays.
  final bool Function(T next, T? before)? plausible;

  /// How long before a page that opens asks again. Nothing is requested before
  /// that, unless the student refreshes. No student ever hears of it.
  final Duration freshFor;

  /// How long a copy can be shown without a word about its age, whatever became
  /// of the attempts to replace it. See [GoodFor]. Every source has to decide:
  /// ask what an old copy would make a student do. Whether they may act on it
  /// today is another question, which `LiveCopy.isCurrent` answers.
  final Duration goodFor;

  /// How long to wait while there is nothing to show. With a copy on the screen
  /// it is [timeoutWithCopy] at most.
  final Duration timeout;
  static const timeoutWithCopy = Duration(seconds: 15);
  final int maxBytes;

  /// For sources made per item: how many saved copies to keep, newest first,
  /// among those that share everything before the last dot of [id].
  final int? keep;

  /// The Crawl-delay that robots.txt on this host asks for.
  final Duration crawlDelay;

  /// The page to send a student to.
  Uri get official => opens ?? page.uri;

  Uri get uri => address == null ? page.uri : Uri.parse(address!);

  bool allows(String host) {
    final own = uri.host;
    final bare = own.startsWith('www.') ? own.substring(4) : own;
    return host == bare || host == 'www.$bare' || hosts.contains(host);
  }

  /// Throws when [next] is not [plausible] after [before].
  T accept(T next, Object? before) {
    if (plausible?.call(next, before is T ? before : null) == false) {
      throw FormatException('What $id says now is not plausible');
    }
    return next;
  }
}

/// What a server said, before anyone has understood it.
@immutable
class LiveReply {
  const LiveReply({
    required this.address,
    required this.checkedAt,
    required this.bytes,
  });

  /// Synthetic pages in tests.
  LiveReply.text(
    String text, {
    String address = 'https://www.uct.ac.za/',
    DateTime? checkedAt,
  }) : this(
         address: Uri.parse(address),
         checkedAt: checkedAt ?? DateTime.now().toUtc(),
         bytes: utf8.encode(text),
       );

  /// Where the reply came from, after redirects. Relative links start here.
  final Uri address;

  /// When the server last said this, in UTC. Dates printed without a year are
  /// near it.
  final DateTime checkedAt;
  final Uint8List bytes;

  String get text => decodeText(bytes);

  Object? json() => jsonDecode(text);

  /// The page without anything that runs, frames another site or asks for
  /// input.
  Document html() {
    final document = html_parser.parse(text);
    for (final element in document.querySelectorAll(
      'script, style, noscript, template, iframe, object, embed, form, svg',
    )) {
      element.remove();
    }
    return document;
  }
}

/// Names the source of one page among many: short, stable, and made of
/// characters that a saved copy may be named with.
String addressKey(Uri address) {
  var hash = 0x811c9dc5;
  for (final unit in '$address'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  final last = address.pathSegments.where((part) => part.isNotEmpty).lastOrNull;
  final words = (last ?? 'page').toLowerCase().replaceAll(
    RegExp('[^a-z0-9]+'),
    '-',
  );
  final name = words.length <= 40 ? words : words.substring(0, 40);
  return '${name}_${hash.toRadixString(16)}';
}

/// UTF-8, or Windows-1252 when it plainly is not UTF-8. Servers and pages name
/// the wrong one often enough that the bytes are the better witness.
String decodeText(Uint8List bytes) {
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xff && bytes[1] == 0xfe) ||
          (bytes[0] == 0xfe && bytes[1] == 0xff))) {
    throw const FormatException('UTF-16 is not supported');
  }
  final text = utf8.decode(bytes, allowMalformed: true);
  final broken = text.contains('\uFFFD');
  final reallyUtf8 = text.runes.any((rune) => rune > 0x7f && rune != 0xfffd);
  if (!broken || reallyUtf8) return text;

  return String.fromCharCodes([
    for (final byte in bytes)
      byte >= 0x80 && byte < 0xa0 ? _windows1252[byte - 0x80] : byte,
  ]);
}

const _windows1252 = [
  0x20ac, 0x81, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021, //
  0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8d, 0x017d, 0x8f, //
  0x90, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014, //
  0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0x9d, 0x017e, 0x0178,
];
