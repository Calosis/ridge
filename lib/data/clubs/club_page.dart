import 'package:flutter/foundation.dart';
import 'package:html/dom.dart';

import '../campus_info/published_text.dart';
import '../live/live_html.dart';
import '../live/live_source.dart';
import 'club_models.dart';
import 'practice_times.dart';

/// Reads what a club has written about itself on UCT Sport's site. Students
/// write these pages, and no two look alike.
ClubPage parseClubPage(LiveReply reply) {
  final page = uctPage(reply.html());
  final parts = _headed(sections(page, reply.address, boldHeadings: true));
  if (parts.every((part) => part.text.trim().length < 20)) {
    throw const FormatException('Nothing on the page of this club');
  }
  return ClubPage(
    sections: List.unmodifiable(parts),
    times: _times(page),
    contacts: _contacts(page, reply.address),
    links: _links(page, reply.address),
    photos: _photos(page, reply.address),
    amounts: _amounts(page),
  );
}

/// Bold lines are not all headings: some are a time, or a greeting at the end.
/// Those go back into the text they stand in.
List<LiveSection> _headed(List<LiveSection> parts) {
  final kept = <LiveSection>[];
  for (final (index, part) in parts.indexed) {
    final next = parts.elementAtOrNull(index + 1);
    final alone =
        part.blocks.isEmpty && (next == null || next.level <= part.level);
    final heads =
        part.heading.isNotEmpty &&
        !alone &&
        !mentionsTimes(part.heading) &&
        !part.heading.contains('@') &&
        part.heading.length <= 70;
    if (heads || part.heading.isEmpty) {
      kept.add(
        LiveSection(
          heading: part.heading.replaceAll(RegExp(r'[\s:]+$'), ''),
          level: part.level,
          blocks: part.blocks,
        ),
      );
      continue;
    }
    final before = kept.isEmpty
        ? const LiveSection(heading: '', level: 0, blocks: [])
        : kept.removeLast();
    kept.add(
      LiveSection(
        heading: before.heading,
        level: before.level,
        blocks: [
          ...before.blocks,
          LiveText([LiveSpan(part.heading, strong: true)]),
          ...part.blocks,
        ],
      ),
    );
  }
  return kept;
}

/// A page such as the one of hockey has a table with a column for each side.
PracticeTimes _times(Element page) {
  final practices = <Practice>[];
  var whole = true;
  void add(PracticeTimes times) {
    whole &= times.whole;
    for (final practice in times.practices) {
      if (!practices.contains(practice)) practices.add(practice);
    }
  }

  for (final table in page.querySelectorAll('table')) {
    final rows = tableGrid(table);
    final head = rows.firstOrNull;
    if (head == null) continue;
    for (final row in rows.skip(1)) {
      final team = plain(row.first);
      if (mentionsTimes(team)) {
        // A shape of its own. The page shows it as it is.
        whole = false;
        continue;
      }
      for (var i = 1; i < row.length && i < head.length; i++) {
        final cell = plain(row[i]);
        if (!mentionsTimes(cell)) continue;
        final side = plain(head[i])
            .replaceAll(
              RegExp(r'\b(?:schedule|times?)\b', caseSensitive: false),
              '',
            )
            .trim();
        final read = readPractices([cell]);
        add(
          PracticeTimes([
            for (final practice in read.practices)
              Practice(
                weekdays: practice.weekdays,
                hours: practice.hours,
                who: [side, team].where((name) => name.isNotEmpty).join(' '),
                place: practice.place,
                note: practice.note,
              ),
          ], whole: read.whole),
        );
      }
    }
  }

  // Without the tables, which are read. The page itself stays as it is.
  final rest = page.clone(true);
  for (final table in rest.querySelectorAll('table')) {
    table.remove();
  }
  final lines = textLines(rest);
  whole &= !lines.any((line) => _isProse(line) && mentionsClock(line));
  add(readPractices(lines.where((line) => !_isProse(line))));
  return PracticeTimes(List.unmodifiable(practices), whole: whole);
}

/// Prose says a day and a time for many reasons, so only short lines count.
bool _isProse(String line) => line.length > 160 && mentionsTimes(line);

final _student = RegExp(r'^[a-z]{5,8}\d{3}@', caseSensitive: false);

/// The addresses on the page, the club's own before those of its committee.
List<ClubContact> _contacts(Element page, Uri address) {
  final found = <String, ClubContact>{};
  for (final link in page.querySelectorAll('a[href]')) {
    final href = link.attributes['href']!.trim();
    if (!href.toLowerCase().startsWith('mailto:') && !href.contains('@')) {
      continue;
    }
    final to = safeLink(
      href.toLowerCase().startsWith('mailto:') ? href : 'mailto:$href',
      address,
    );
    if (to == null || to.scheme != 'mailto') continue;
    // The words of the link are another person's address: one of the two is
    // wrong, and nobody but the club knows which.
    final said = RegExp(r'[\w.+-]+@[\w.-]+').firstMatch(plain(link))?[0];
    final mail = to.path.toLowerCase();
    if (said != null &&
        said.toLowerCase().split('@').first != mail.split('@').first) {
      continue;
    }
    found.putIfAbsent(
      mail,
      () => ClubContact(to, _student.hasMatch(to.path) ? _role(link) : to.path),
    );
  }
  bool person(ClubContact contact) => _student.hasMatch(contact.link.path);
  // Of the committee only who speaks for the club. The rest is in the text.
  final speaker = found.values.where(
    (contact) => person(contact) && contact.label.isNotEmpty,
  );
  return List.unmodifiable([
    ...found.values.where(_isClub(address)).take(1),
    ...speaker.take(1),
  ]);
}

/// An address that is the club's and not somebody's: it has the name of the
/// club in it, or that of UCT and no first name and surname.
bool Function(ClubContact) _isClub(Uri page) {
  final name = page.pathSegments.lastOrNull ?? '';
  final words = [
    for (final word in name.toLowerCase().split(RegExp('[^a-z]+')))
      if (word.length >= 4 && word != 'club')
        word.substring(0, word.length < 6 ? word.length : 6),
  ];
  return (contact) {
    final mail = contact.link.path.toLowerCase();
    if (_student.hasMatch(mail)) return false;
    if (words.any(mail.contains)) return true;
    final [local, host] = mail.split('@');
    return !local.contains('.') &&
        (host == 'uct.ac.za' || local.startsWith('uct'));
  };
}

/// "Club chairperson" when the line of [link], or the one before it, says so.
String _role(Element link) {
  Node? node = link;
  for (var steps = 0; steps < 4 && node != null; steps++) {
    final parent = node.parent;
    if (parent == null) break;
    final here = parent.nodes.indexOf(node);
    final before = parent.nodes
        .take(here)
        .map((node) => node.text ?? '')
        .join(' ');
    final roles = RegExp(
      r'\b(vice[ -]?)?(chair(?:person|man|woman)?|president|captain)\b',
      caseSensitive: false,
    ).allMatches(oneLine(before));
    if (roles.isNotEmpty) {
      return roles.last[1] == null ? 'Club chairperson' : '';
    }
    node = parent;
    if (const {'li', 'td', 'tr', 'article'}.contains(parent.localName)) {
      break;
    }
  }
  return '';
}

/// Where a club is found besides UCT's site.
const _places = {
  'instagram.com',
  'facebook.com',
  'tiktok.com',
  'youtube.com',
  'linktr.ee',
  'chat.whatsapp.com',
  'discord.gg',
  'discord.com',
  'strava.com',
  'x.com',
  'twitter.com',
};

String _bare(String host) => host.replaceFirst(RegExp(r'^(?:www|m)\.'), '');

List<Uri> _links(Element page, Uri address) {
  final found = <String, Uri>{};
  void add(Uri link) {
    final host = _bare(link.host);
    final clean = link.replace(host: link.host.toLowerCase());
    // One profile, whatever the link carries behind it.
    found.putIfAbsent('$host${link.path.replaceAll(RegExp(r'/+$'), '')}', () {
      return host == 'chat.whatsapp.com'
          ? clean
          : Uri(scheme: 'https', host: clean.host, path: clean.path);
    });
  }

  for (final link in page.querySelectorAll('a[href]')) {
    final to = safeLink(link.attributes['href'], address);
    if (to == null || to.scheme != 'https') continue;
    final host = _bare(to.host);
    final parts = to.pathSegments.where((part) => part.isNotEmpty).toList();
    if (_places.contains(host)) {
      // A single post is not the club.
      if (parts.isEmpty || const {'p', 'reel', 'watch'}.contains(parts.first)) {
        continue;
      }
      add(to);
    }
  }
  // "Instagram: @uct_example", not made into a link by whoever wrote it.
  final text = textLines(page).join('\n');
  for (final match in RegExp(
    r'\bInstagram\b[^\n@]{0,12}@([\w.]{3,30})',
    caseSensitive: false,
  ).allMatches(text)) {
    final name = match[1]!.replaceAll(RegExp(r'\.+$'), '');
    add(Uri.https('www.instagram.com', '/$name/'));
  }
  final instagram = found.keys
      .where((key) => key.startsWith('instagram.com'))
      .skip(1)
      .toList();
  instagram.forEach(found.remove);
  return List.unmodifiable(found.values.take(5));
}

/// The pictures on the page, small versions first: some of the others are as
/// big as the camera made them.
List<Uri> _photos(Element page, Uri address) {
  final found = <Uri>{};
  for (final picture in page.querySelectorAll('img[src]')) {
    final link = safeLink(picture.attributes['src'], address);
    if (link == null || link.scheme != 'https' || link.host != address.host) {
      continue;
    }
    if (!link.path.startsWith('/sites/default/files/')) continue;
    if (!RegExp(
      r'\.(?:jpe?g|png|webp)$',
      caseSensitive: false,
    ).hasMatch(link.path)) {
      continue;
    }
    // Banners and logos.
    final width = int.tryParse(picture.attributes['width'] ?? '');
    if (width != null && width < 200) continue;
    found.add(link);
  }
  bool small(Uri link) => link.path.contains('/styles/');
  return List.unmodifiable([
    ...found.where(small),
    ...found.where((link) => !small(link)),
  ]);
}

/// Prices for a year of membership. Kit and workshops have prices as well.
List<int> _amounts(Element page) {
  final found = <int>{};
  final lines = textLines(page);
  for (final (index, line) in lines.indexed) {
    final about = '${index == 0 ? '' : lines[index - 1]} $line';
    if (RegExp(
      r'\b(?:member(?:ship)?|yearly|annual|per year|whole year|entire year|'
      r'students?|join)\b',
      caseSensitive: false,
    ).hasMatch(about)) {
      found.addAll(amountsIn(line));
    }
  }
  return List.unmodifiable(found);
}

/// A picture as the server sent it, small enough for a phone on data.
@immutable
class ClubPicture {
  const ClubPicture(this.bytes);

  final Uint8List bytes;
}

ClubPicture parseClubPicture(LiveReply reply) {
  final bytes = reply.bytes;
  bool starts(List<int> with_, [int at = 0]) =>
      bytes.length > at + with_.length &&
      listEquals(bytes.sublist(at, at + with_.length), with_);
  if (starts(const [0xff, 0xd8, 0xff]) ||
      starts(const [0x89, 0x50, 0x4e, 0x47]) ||
      starts(const [0x52, 0x49, 0x46, 0x46]) &&
          starts(const [0x57, 0x45, 0x42, 0x50], 8)) {
    return ClubPicture(bytes);
  }
  throw const FormatException('Not a picture');
}
