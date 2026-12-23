import 'package:flutter/foundation.dart';

import '../../api/documents/public_documents.dart';
import '../freshness.dart';
import '../live/live.dart';

/// A file that UCT publishes for everybody, such as a handbook or a map.
typedef UctFile = ({String title, String detail, Uri link});

/// Files that stand together on the page. [heading] is empty without one.
@immutable
class UctFileGroup {
  const UctFileGroup(this.heading, this.files);

  final String heading;
  final List<UctFile> files;
}

const campusMapsSource = LiveSource<List<UctFileGroup>>(
  id: 'campus_info.maps',
  page: OfficialPage.campusMaps,
  parse: parseUctFiles,
  freshFor: Duration(days: 7),
  goodFor: GoodFor.weeks,
);

const handbooksSource = LiveSource<List<UctFileGroup>>(
  id: 'campus_info.handbooks',
  page: OfficialPage.handbooks,
  parse: parseUctFiles,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

/// Reads the files a page of UCT lists, under its headings.
///
/// Such a page names a file in bold, in the link or both: "**Upper Campus** –
/// view full size", "**Law** – (Handbook 10, 2027)", or "**Commerce** – 2027"
/// over a list with "Undergraduate (Handbook 6a, 2027)". Nothing is fetched
/// but the page: how big a file is shows once it is opened.
List<UctFileGroup> parseUctFiles(LiveReply reply) {
  final groups = <UctFileGroup>[];
  final seen = <Uri>{};
  for (final section in sections(uctPage(reply.html()), reply.address)) {
    final files = <UctFile>[];
    var about = '';
    void read(List<LiveSpan> spans, {bool listed = false}) {
      final at = spans.indexWhere(
        (span) => span.link != null && PublicDocuments.has(span.link!),
      );
      final name = _said(spans.where((span) => span.strong));
      if (at < 0) {
        if (name.isNotEmpty) about = name;
        return;
      }
      final link = spans[at].link!;
      if (!seen.add(link)) return;

      final linked = _said(spans.where((span) => span.link == link));
      // One word says little by itself: "Commerce, undergraduate".
      final title = name.isNotEmpty
          ? name
          : listed && about.isNotEmpty && !linked.contains(' ')
          ? '$about, ${linked.toLowerCase()}'
          : linked;
      if (title.isEmpty) return;
      files.add((
        title: title,
        detail: _said(spans.where((span) => span.link == null && !span.strong)),
        link: link,
      ));
    }

    for (final block in section.blocks) {
      switch (block) {
        case LiveText(:final spans):
          read(spans);
        case LiveList(:final items):
          for (final item in items) {
            read(item.spans, listed: true);
          }
        case LiveTable():
          break;
      }
    }
    if (files.isNotEmpty) {
      groups.add(UctFileGroup(section.heading, List.unmodifiable(files)));
    }
  }
  if (groups.isEmpty) {
    throw FormatException('No files on the page', '${reply.address}');
  }
  return List.unmodifiable(groups);
}

/// Without the dashes and brackets that hold a line together.
String _said(Iterable<LiveSpan> spans) =>
    tidy(spans.map((span) => span.text).join())
        .replaceAll(RegExp(r'^[\s(–—:-]+|[\s)–—:-]+$'), '');
