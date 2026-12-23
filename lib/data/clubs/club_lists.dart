import 'package:html/dom.dart';

import '../campus_info/published_text.dart';
import '../live/live_html.dart';
import '../live/live_source.dart';
import 'club_models.dart';
import 'practice_times.dart';

/// Readers for the lists of clubs and societies that UCT publishes. Each one
/// throws a [FormatException] when it does not recognise the page.

/// The directory of student societies: one table for every group.
SocietyDirectory parseSocieties(LiveReply reply) {
  final page = uctPage(reply.html());
  final groups = <ClubGroup>[];
  final found = <String, Club>{};
  for (final item in page.querySelectorAll('.uct-accordion__item')) {
    final question = item.querySelector('.uct-accordion__question');
    final table = item.querySelector('table');
    if (question == null || table == null) continue;

    final rows = tableGrid(table);
    if (rows.isEmpty || !_isDirectory(rows.first)) continue;

    final title = plain(question);
    final group = ClubGroup(
      _groupName(title),
      ClubKind.of(title),
      about: _before(table, item),
    );
    var any = false;
    for (final row in rows.skip(1)) {
      final club = _society(row, group, 'society', reply.address);
      if (club == null) continue;
      any = true;
      // Two groups may list the same one. The entry that says more counts.
      found.update(
        club.id,
        (before) => before.email == null && club.email != null ? club : before,
        ifAbsent: () => club,
      );
    }
    if (any) groups.add(group);
  }
  if (found.isEmpty) throw const FormatException('No list of societies');

  final parts = sections(page, reply.address, boldHeadings: true);
  return SocietyDirectory(
    societies: _sorted(found.values),
    groups: List.unmodifiable(groups),
    joining: _about(parts, RegExp(r'how to join', caseSensitive: false)),
    starting: _starting(page, reply.address),
  );
}

/// The student-run development agencies: the same kind of table on a page of
/// its own.
List<Club> parseAgencies(LiveReply reply) {
  final page = uctPage(reply.html());
  for (final table in page.querySelectorAll('table')) {
    final rows = tableGrid(table);
    if (rows.isEmpty || !_isDirectory(rows.first)) continue;

    const group = ClubGroup('Development agencies', ClubKind.agency);
    final clubs = <String, Club>{};
    for (final row in rows.skip(1)) {
      final club = _society(row, group, 'agency', reply.address);
      if (club != null) clubs.putIfAbsent(club.id, () => club);
    }
    if (clubs.isNotEmpty) return _sorted(clubs.values);
  }
  throw const FormatException('No list of development agencies');
}

/// "Name" or "Society & Website", and "Email".
bool _isDirectory(List<Element> head) =>
    head.length >= 2 &&
    RegExp(
      r'\b(society|name)\b',
      caseSensitive: false,
    ).hasMatch(plain(head[0])) &&
    RegExp(r'\be-?mail\b', caseSensitive: false).hasMatch(plain(head[1]));

String _groupName(String heading) => heading
    .replaceAll(RegExp(r'\bsocieties\b', caseSensitive: false), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The paragraphs above [table].
String _before(Element table, Element item) {
  final text = <String>[];
  for (final paragraph in item.querySelectorAll('p')) {
    var parent = paragraph.parent;
    while (parent != null && parent != table && parent != item) {
      parent = parent.parent;
    }
    if (parent != table) text.add(plain(paragraph));
  }
  return text.where((line) => line.isNotEmpty).join('\n\n');
}

Club? _society(List<Element> row, ClubGroup group, String prefix, Uri address) {
  if (row.length < 2) return null;
  final name = plain(row[0]);
  final key = clubKey(name);
  if (key.isEmpty || name.length > 120) return null;

  return Club(
    id: '$prefix.$key',
    name: name,
    group: group,
    site: _link(row[0], address),
    email: _email(row[1], address),
    aliases: {key},
  );
}

Uri? _link(Element cell, Uri address) {
  final href = cell.querySelector('a[href]')?.attributes['href'];
  if (href == null) return null;
  // Facebook answers on https as well. The lists are older than that.
  return safeLink(
    href.trim().replaceFirst(
      RegExp(r'^http://(?=(?:www\.)?facebook\.com/)'),
      'https://',
    ),
    address,
  );
}

final _address = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');

String? _email(Element cell, Uri address) {
  final linked = cell.querySelector('a[href^="mailto:"]');
  final link = linked == null
      ? null
      : safeLink(
          linked.attributes['href']!.replaceAll(RegExp(r'%20|\s'), ''),
          address,
        );
  return link?.path ?? _address.firstMatch(plain(cell))?[0];
}

List<Club> _sorted(Iterable<Club> clubs) => List.unmodifiable(
  clubs.toList()..sort((a, b) => sortName(a).compareTo(sortName(b))),
);

/// Where a club stands in the alphabet. Half of them start with "UCT".
String sortName(Club club) => club.name.toLowerCase().replaceFirst(
  RegExp(r'^(?:the\s+)?(?:uct\s+)?'),
  '',
);

/// The part under the heading that matches, up to the next one of its rank.
List<LiveSection> _about(List<LiveSection> parts, RegExp heading) {
  final start = parts.indexWhere((part) => heading.hasMatch(part.heading));
  if (start < 0) return const [];
  final level = parts[start].level;
  return [
    parts[start],
    ...parts
        .skip(start + 1)
        .takeWhile((part) => part.heading.isNotEmpty && part.level > level),
  ];
}

List<LiveSection> _starting(Element page, Uri address) {
  for (final box in page.querySelectorAll('.uct-accordion')) {
    final title = box.querySelector('.uct-accordion__title');
    if (title == null ||
        !RegExp(r'\bstart\b', caseSensitive: false).hasMatch(plain(title))) {
      continue;
    }
    final answer = box.querySelector('.uct-accordion__content');
    if (answer != null) return sections(answer, address, boldHeadings: true);
  }
  return const [];
}

/// UCT Sport's list of clubs, codes and fees, and from the menu next to it the
/// page of every club.
SportDirectory parseSports(LiveReply reply) {
  final document = reply.html();
  final pages = _clubPages(document, reply.address);
  final page = uctPage(document);
  final fees = <ClubFee>[];
  for (final table in page.querySelectorAll('table')) {
    final rows = tableGrid(table);
    if (rows.isEmpty) continue;
    final head = [for (final cell in rows.first) plain(cell).toLowerCase()];
    final name = head.indexWhere((cell) => cell.contains('club'));
    final code = head.indexWhere((cell) => cell.contains('code'));
    final fee = head.indexWhere((cell) => cell.contains('fee'));
    if (name < 0 || fee < 0) continue;

    for (final row in rows.skip(1)) {
      if (row.length <= fee || row.length <= name) continue;
      final said = plain(row[name]);
      if (clubKey(said).isEmpty) continue;
      final known = code < 0 || code >= row.length ? '' : plain(row[code]);
      fees.add(
        ClubFee(
          name: said,
          code:
              RegExp(
                r'^(?:tb[acd]|n/?a|-)?$',
                caseSensitive: false,
              ).hasMatch(known)
              ? ''
              : known,
          cents: amountsIn(plain(row[fee])).firstOrNull,
        ),
      );
    }
  }
  if (fees.isEmpty) throw const FormatException('No list of sports clubs');

  const group = ClubGroup('Sport', ClubKind.sport);
  final open = [...pages];
  final clubs = <Club>[];
  for (final fee in fees) {
    // "Tennis Social" is a way to join Tennis.
    final whole = fees.any(
      (other) =>
          other.name.length < fee.name.length &&
          fee.name.toLowerCase().startsWith('${other.name.toLowerCase()} '),
    );
    if (whole) continue;

    final page = _pageOf(fee.name, open);
    if (page != null) open.remove(page);
    final name = page != null && !_spelled(fee.name, page.name)
        ? page.name
        : fee.name;
    clubs.add(
      Club(
        id: 'sport.${clubKey(name)}',
        name: name,
        group: group,
        setting: page?.setting ?? '',
        page: page?.address,
        fees: [
          fee,
          for (final other in fees)
            if (other.name.toLowerCase().startsWith(
              '${fee.name.toLowerCase()} ',
            ))
              other,
        ],
        aliases: {clubKey(fee.name), if (page != null) clubKey(page.name)},
      ),
    );
  }
  // A page of its own, and no price yet.
  for (final page in open) {
    clubs.add(
      Club(
        id: 'sport.${clubKey(page.name)}',
        name: page.name,
        group: group,
        setting: page.setting,
        page: page.address,
        aliases: {clubKey(page.name)},
      ),
    );
  }
  return SportDirectory(
    clubs: _sorted({for (final club in clubs) club.id: club}.values),
  );
}

/// Whether two names differ only in how much of the name they give. When they
/// do not, one of them has a typing error, and the name of the page is right.
bool _spelled(String listed, String page) {
  final one = clubKey(listed), two = clubKey(page);
  return one.startsWith(two) || two.startsWith(one) || two.contains(one);
}

typedef _Page = ({String name, Uri address, String setting});

/// The best match first: the same name, then a longer or shorter one.
_Page? _pageOf(String name, List<_Page> pages) =>
    pages.where((page) => clubKey(page.name) == clubKey(name)).firstOrNull ??
    pages.where((page) => sameSport(page.name, name)).firstOrNull;

/// The entries of the menu under "Individual sports" and "Team sports".
List<_Page> _clubPages(Document document, Uri address) {
  final pages = <String, _Page>{};
  for (final item in document.querySelectorAll('li.menu-item')) {
    final label = item.children
        .where((child) => child.localName == 'a')
        .firstOrNull;
    final list = item.children
        .where((child) => child.localName == 'ul')
        .firstOrNull;
    if (label == null || list == null) continue;
    final setting = plain(label);
    if (!RegExp(
      r'^(individual|team) sports?$',
      caseSensitive: false,
    ).hasMatch(setting)) {
      continue;
    }
    for (final link in list.querySelectorAll('a[href]')) {
      final to = safeLink(link.attributes['href'], address);
      final name = plain(link);
      if (to == null || to.host != address.host || name.isEmpty) continue;
      pages.putIfAbsent(
        clubKey(name),
        () => (name: name, address: to, setting: setting),
      );
    }
  }
  return pages.values.toList();
}

/// UCT Sport's table of practice times.
List<ListedTimes> parsePracticeTimes(LiveReply reply) {
  final page = uctPage(reply.html());
  for (final table in page.querySelectorAll('table')) {
    final rows = tableGrid(table);
    if (!rows.any(
      (row) =>
          row.length >= 2 &&
          RegExp(
            r'practi[cs]ing times',
            caseSensitive: false,
          ).hasMatch(plain(row[1])),
    )) {
      continue;
    }
    final found = <ListedTimes>[];
    for (final row in rows) {
      if (row.length < 2) continue;
      final name = plain(row[0]);
      final lines = textLines(row[1]);
      if (name.isEmpty || lines.isEmpty) continue;
      final times = readPractices(lines, loosePlaces: true);
      if (RegExp(
        r'practi[cs]ing times',
        caseSensitive: false,
      ).hasMatch(lines.first)) {
        continue;
      }
      found.add(ListedTimes(name: name, text: lines.join('\n'), times: times));
    }
    if (found.isNotEmpty) return List.unmodifiable(found);
  }
  throw const FormatException('No practice times');
}

/// Who at UCT Sport looks after which clubs.
List<SportCoordinator> parseCoordinators(LiveReply reply) {
  final page = uctPage(reply.html());
  final found = <SportCoordinator>[];
  for (final row in page.querySelectorAll('tr')) {
    final cells = row.children
        .where((cell) => cell.localName == 'td' || cell.localName == 'th')
        .toList();
    if (cells.length < 2) continue;
    final who = textLines(cells[0]);
    final about = textLines(cells[1]);
    if (who.isEmpty) continue;

    String said(RegExp label) {
      for (final line in about) {
        final match = label.firstMatch(line);
        if (match == null) continue;
        final rest = line.substring(match.end);
        final next = _labels.firstMatch(rest);
        return rest.substring(0, next?.start ?? rest.length).trim();
      }
      return '';
    }

    final sports = said(_areas)
        .split(RegExp('[,()]'))
        .map((sport) => sport.trim())
        .where((sport) => sport.isNotEmpty)
        .toList();
    if (sports.isEmpty) continue;

    final phone = said(_phone);
    found.add(
      SportCoordinator(
        name: who.first,
        role: who.skip(1).join(' '),
        sports: List.unmodifiable(sports),
        email: switch (_email(cells[1], reply.address)) {
          final to? => Uri(scheme: 'mailto', path: to),
          _ => null,
        },
        phone: phone.isEmpty ? null : safeLink('tel:$phone', reply.address),
        office: said(_office),
      ),
    );
  }
  if (found.isEmpty) throw const FormatException('No sport coordinators');
  return List.unmodifiable(found);
}

final _areas = RegExp(
  r'\bareas? of responsibility\s*:\s*|\bareas? of responsibilit\w*\s*:\s*',
  caseSensitive: false,
);
final _phone = RegExp(r'\bphone\s*:\s*', caseSensitive: false);
final _office = RegExp(r'\blocation\s*:\s*', caseSensitive: false);
final _labels = RegExp(
  r'\b(?:areas? of responsib\w*|e-?mail|phone|location)\s*:',
  caseSensitive: false,
);

/// What UCT Sport has put on its front page about signing up. Empty when it
/// says nothing about that.
List<SportNotice> parseSportNotices(LiveReply reply) {
  final page = uctPage(reply.html());
  final found = <SportNotice>[];
  for (final slide in page.querySelectorAll('article.media')) {
    final title = slide.querySelector('.field--name-name');
    final caption = slide.querySelector('.field--name-field-caption-long');
    if (title == null || caption == null) continue;
    final text = plain(caption).replaceFirst(RegExp(r'^Caption\s+'), '');
    final heading = plain(title);
    if (text.isEmpty || text.length > 900) continue;
    if (RegExp(
      r'\bsubscri|\bsign(?:ing)?[ -]?up|\bpeoplesoft\b|\bmembership',
      caseSensitive: false,
    ).hasMatch('$heading $text')) {
      found.add(SportNotice(heading, text));
    }
  }
  return List.unmodifiable(found);
}

/// The steps to join a club or society on PeopleSoft.
SignUpSteps parseSignUp(LiveReply reply) {
  final page = uctPage(reply.html());
  final parts = sections(page, reply.address, boldHeadings: true);
  final text = parts.map((part) => part.text).join('\n');
  if (!RegExp(r'peoplesoft', caseSensitive: false).hasMatch(text)) {
    throw const FormatException('No steps to sign up');
  }
  Uri? address;
  for (final link in page.querySelectorAll('a[href]')) {
    // The page has a stray space in its link, and the address as its words.
    for (final said in [plain(link), link.attributes['href']!]) {
      final to = safeLink(
        said.replaceAll(RegExp(r'%20|\s'), ''),
        reply.address,
      );
      if (to != null &&
          to.scheme == 'https' &&
          to.host == 'studentsonline.uct.ac.za') {
        address ??= to.replace(path: to.path == '/' ? '' : to.path);
      }
    }
  }
  return SignUpSteps(sections: parts, address: address);
}
