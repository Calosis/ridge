import '../../api/library/library_client.dart';
import '../../api/portal/student_portal.dart';
import '../../core/campus_clock.dart';
import '../../data/content_json.dart';

/// Whether a student can get a resource, in the order that matters to them.
enum LibraryAccess { shelf, online, unavailable, unknown }

class LibraryAvailability {
  const LibraryAvailability(this.access, this.label, {this.place = ''});

  factory LibraryAvailability.of(LibraryRecord record) {
    final status = _status(record.location['availabilityStatus']);
    final codes = record.availability.toLowerCase();
    final place = libraryText(record.location['mainLocation']);
    final linked = records(object(record.raw['delivery'])['link'])
        .any((link) => libraryText(link['linkType']).startsWith('linktorsrc'));
    final online =
        linked ||
        codes.contains('online') ||
        (codes.contains('fulltext') && !codes.contains('no fulltext'));
    if (status.startsWith('available') ||
        (status.isEmpty && codes.contains('available in'))) {
      return LibraryAvailability(
        LibraryAccess.shelf,
        online ? 'On the shelf and online' : 'On the shelf',
        place: place,
      );
    }
    if (online) {
      return const LibraryAvailability(LibraryAccess.online, 'Online');
    }
    if (_unavailable.hasMatch(status) || _unavailable.hasMatch(codes)) {
      return LibraryAvailability(
        LibraryAccess.unavailable,
        'Not on the shelf',
        place: place,
      );
    }
    return LibraryAvailability(
      LibraryAccess.unknown,
      place.isEmpty ? 'Not clear if it’s in' : 'Ask at the library',
      place: place,
    );
  }

  static final _unavailable = RegExp(
    r'\b(unavailable|not available|on loan)\b',
  );

  static String _status(Object? value) =>
      libraryText(value).toLowerCase().replaceAll('_', ' ');

  final LibraryAccess access;
  final String label;
  final String place;
}

/// A copy of a resource in one library.
class LibraryCopy {
  LibraryCopy.fromJson(Map<String, dynamic> json)
    : library = libraryText(json['mainLocation']),
      shelf = libraryText(json['subLocation']),
      callNumber = libraryText(json['callNumber']),
      status = LibraryAvailability._status(json['availabilityStatus']);

  final String library;
  final String shelf;
  final String callNumber;
  final String status;

  bool get available => status.startsWith('available');

  bool get isEmpty => library.isEmpty && shelf.isEmpty && callNumber.isEmpty;

  String get key => '$library|$shelf|$callNumber';
}

/// Copies in other libraries, without the one the catalogue recommends.
List<LibraryCopy> otherCopies(LibraryRecord record) {
  final seen = {LibraryCopy.fromJson(record.location).key};
  return [
    for (final json in records(object(record.raw['delivery'])['holding']))
      if (LibraryCopy.fromJson(json) case final copy
          when !copy.isEmpty && seen.add(copy.key))
        copy,
  ];
}

extension LibraryRecordDetails on LibraryRecord {
  /// The whole title, set the way a reader would write it.
  String get displayTitle => libraryTitle(title, otherwise: title);

  /// The title before its first colon.
  String get mainTitle {
    final end = _titleBreak.firstMatch(displayTitle)?.start ?? -1;
    return end > 0 ? displayTitle.substring(0, end).trim() : displayTitle;
  }

  String get subtitle {
    final title = displayTitle;
    final start = _titleBreak.firstMatch(title)?.end ?? title.length;
    final rest = title.substring(start).trim();
    return rest.isEmpty ? '' : rest[0].toUpperCase() + rest.substring(1);
  }

  static final _titleBreak = RegExp(r'\s*[:;]\s+');

  String get kind {
    final value = type.replaceAll(RegExp('[_-]'), ' ').trim();
    if (value.isEmpty) return 'Library item';
    if (value == 'dissertation') return 'Thesis';
    return value[0].toUpperCase() + value.substring(1);
  }

  String get cover =>
      records(object(raw['delivery'])['link'])
          .where((link) => link['linkType'] == 'thumbnail')
          .map((link) => libraryText(link['linkURL']))
          .where((url) => Uri.tryParse(url)?.scheme == 'https')
          .firstOrNull ??
      '';
}

enum LoanUrgency { overdue, soon, later, unknown }

/// When a loan is due, measured against campus time.
class LoanDue {
  LoanDue(this.row, this.now)
    : at = _parse(row['duedate'], row['duehour']),
      timed = _clock(row['duehour']) != null;

  final Map<String, dynamic> row;
  final DateTime now;

  /// South African wall-clock time, or null when the library used a form that
  /// cannot be read with certainty.
  final DateTime? at;
  final bool timed;

  int get days => _day(at!).difference(_day(now)).inDays;

  LoanUrgency get urgency {
    final at = this.at;
    if (at == null) return LoanUrgency.unknown;
    if (_wall(now).isAfter(at)) return LoanUrgency.overdue;
    return days <= 2 ? LoanUrgency.soon : LoanUrgency.later;
  }

  String get label {
    final at = this.at;
    if (at == null) {
      final raw = libraryText(row['duedate']);
      return raw.isEmpty ? 'No due date given' : 'Due $raw';
    }
    final clock = '${_two(at.hour)}:${_two(at.minute)}';
    if (urgency == LoanUrgency.overdue) {
      return switch (days) {
        0 => 'Overdue since $clock',
        -1 => 'Overdue by 1 day',
        _ => 'Overdue by ${-days} days',
      };
    }
    final time = timed && !(at.hour == 23 && at.minute >= 58) ? ', $clock' : '';
    return switch (days) {
      0 => 'Due today$time',
      1 => 'Due tomorrow$time',
      < 7 => 'Due ${campusDays[at.weekday - 1]}$time',
      _ => 'Due in $days days',
    };
  }

  static DateTime _wall(DateTime value) => DateTime.utc(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
  );

  static DateTime _day(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  static String _two(int value) => value.toString().padLeft(2, '0');

  static (int, int)? _clock(Object? value) {
    final match = RegExp(r'^(\d{2}):?(\d{2})').firstMatch(libraryText(value));
    if (match == null) return null;
    final hour = int.parse(match[1]!), minute = int.parse(match[2]!);
    return hour < 24 && minute < 60 ? (hour, minute) : null;
  }

  static DateTime? _parse(Object? date, Object? hour) {
    final day = libraryDate(date);
    if (day == null) return null;
    final (h, m) = _clock(hour) ?? (23, 59);
    return DateTime.utc(day.year, day.month, day.day, h, m);
  }
}

/// A requested book, and how long the library keeps the request.
class LibraryRequest {
  LibraryRequest(this.row, this.now) : at = libraryDate(row['expirydate']);

  final Map<String, dynamic> row;
  final DateTime now;

  /// The last day, or null when the library gave none that can be read.
  final DateTime? at;

  int get _days => at!.difference(LoanDue._day(now)).inDays;

  /// Whether the library says that it can be fetched now.
  late final bool waiting =
      (at == null || _days >= 0) &&
      [
        row['requeststatus'],
        row['holdstatus'],
      ].any((status) => _ready.hasMatch(libraryText(status)));

  static final _ready = RegExp(
    r'\b(on|at)\b.*\bhold shelf\b|\bready (for|to)\b',
    caseSensitive: false,
  );

  /// Only a book that is waiting can be too late to fetch.
  LoanUrgency get urgency => at == null
      ? LoanUrgency.unknown
      : waiting && _days <= 2
      ? LoanUrgency.soon
      : LoanUrgency.later;

  /// "until Friday", or the library's own words.
  String get until {
    final at = this.at;
    if (at == null) {
      final raw = libraryText(row['expirydate']);
      return raw.isEmpty ? '' : 'until $raw';
    }
    return switch (_days) {
      0 => 'until today',
      1 => 'until tomorrow',
      > 1 && < 7 => 'until ${campusDays[at.weekday - 1]}',
      _ => 'until ${libraryDay(row['expirydate'])}',
    };
  }
}

/// Reads year-first dates only. Day-first and month-first forms cannot be told
/// apart, so those are shown exactly as the library wrote them.
DateTime? libraryDate(Object? value) {
  final match = RegExp(r'^(\d{4})[-/.]?(\d{2})[-/.]?(\d{2})(?:\D|$)')
      .firstMatch(libraryText(value));
  if (match == null) return null;
  final month = int.parse(match[2]!), day = int.parse(match[3]!);
  final date = DateTime.utc(int.parse(match[1]!), month, day);
  return date.month == month && date.day == day ? date : null;
}

/// A library date as a student would say it, or the library's own text.
String libraryDay(Object? value) {
  final date = libraryDate(value);
  return date == null
      ? libraryText(value)
      : '${date.day} ${campusMonths[date.month - 1]} ${date.year}';
}

String libraryMoney(Map<String, dynamic> row) {
  final amount = libraryText(row['finesum']);
  final currency = libraryText(row['currency']);
  if (amount.isEmpty) return '';
  return currency == 'ZAR' ? 'R $amount' : '$currency $amount'.trim();
}

List<Map<String, dynamic>> accountItems(
  Map<String, dynamic> data,
  String area,
) {
  // Primo returns an empty object for an account section with no records.
  if (data.isEmpty) return [];
  if (area == 'blocks_messages') {
    final group = object(data['blocksmessages']);
    if (!data.containsKey('blocksmessages')) {
      throw const PortalException.of(
        Trouble.noAnswer,
        who: 'the library',
        detail: 'No account notices',
      );
    }
    return [
      ...records(group['blockmessage']),
      if (libraryText(group['globalblocks']).isNotEmpty)
        {'text': libraryText(group['globalblocks'])},
    ];
  }

  final group = object(data[area]);
  final value =
      group[{'loans': 'loan', 'fines': 'fine', 'requests': 'request'}[area]];
  if (value is Map) return [object(value)];
  if (value is List) return records(value);
  // Primo groups some request types in separate arrays.
  if (area == 'requests') {
    final output = <Map<String, dynamic>>[];
    void visit(Object? node) {
      if (node is Map) {
        if (node.containsKey('requestid')) {
          output.add(object(node));
          return;
        }
        for (final child in node.values) {
          visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          visit(child);
        }
      }
    }

    visit(data);
    return output;
  }
  if (data.containsKey(area)) return [];

  throw PortalException.of(
    Trouble.noAnswer,
    who: 'the library',
    detail: 'No $area in the account',
  );
}
