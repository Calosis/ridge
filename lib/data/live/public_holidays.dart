import 'package:flutter/foundation.dart';

import '../campus_info/published_text.dart' show monthNumber;
import '../freshness.dart';
import 'live_html.dart';
import 'live_source.dart';
import 'official_pages.dart';

/// The days government lists as public holidays, for the years it publishes.
///
/// The yearly ones follow from the Public Holidays Act and can be worked out.
/// This also has the ones declared for a single day, such as an election.
const publicHolidays = LiveSource<PublicHolidays>(
  id: 'gov.public_holidays',
  page: OfficialPage.publicHolidays,
  parse: parsePublicHolidays,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

@immutable
class PublicHolidays {
  const PublicHolidays(this.names);

  /// By campus date, midnight UTC.
  final Map<DateTime, String> names;

  /// What [day] is called, or null when it is not a listed holiday.
  String? operator [](DateTime day) =>
      names[DateTime.utc(day.year, day.month, day.day)];
}

final _line = RegExp(r'^(\d{1,2}) ([A-Za-z]+)\s*:\s*(.+)$');

/// A year as a heading, and under it lines such as "1 May: Workers' Day".
PublicHolidays parsePublicHolidays(LiveReply reply) {
  final document = reply.html();
  final root = document.querySelector('.field--name-body') ?? document.body;
  final names = <DateTime, String>{};
  final years = <int, int>{};
  for (final section in sections(root!, reply.address)) {
    final year = int.tryParse(section.heading);
    if (year == null || year < 2000 || year > 2100) continue;

    for (final line in section.text.split('\n')) {
      final match = _line.firstMatch(line.trim());
      final month = monthNumber(match?[2] ?? '');
      if (match == null || month == null) continue;

      final day = DateTime.utc(year, month, int.parse(match[1]!));
      final name = match[3]!.replaceAll('*', '').trim();
      if (day.month != month || name.isEmpty) continue;
      names[day] = name;
      years[year] = (years[year] ?? 0) + 1;
    }
  }
  // Twelve a year by law. Fewer means the page was not understood.
  if (years.isEmpty || years.values.any((days) => days < 12 || days > 25)) {
    throw const FormatException('No complete list of public holidays');
  }
  // By law the Monday after a holiday on a Sunday is one too. The page names
  // most of those, but not all.
  for (final MapEntry(key: day, value: name) in names.entries.toList()) {
    if (day.weekday != DateTime.sunday) continue;
    names.putIfAbsent(
      DateTime.utc(day.year, day.month, day.day + 1),
      () => '$name observed',
    );
  }
  return PublicHolidays(Map.unmodifiable(names));
}
