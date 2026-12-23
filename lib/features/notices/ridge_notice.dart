import '../../api/amathuba/learning_api.dart';
import '../../api/amathuba/amathuba_client.dart' show AmathubaActivity;
import '../../core/campus_clock.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../amathuba/course_labels.dart';
import '../amathuba/update_row.dart' show distinctUpdates;

/// Who is speaking.
enum NoticeSource {
  uct('UCT'),
  amathuba('Amathuba'),
  jammie('Jammie');

  const NoticeSource(this.label);

  final String label;
}

/// What it is about, the most pressing first.
enum NoticeKind {
  /// Work Amathuba still lists as open after its deadline.
  overdue(NoticeSource.amathuba),

  /// Sent to the student's own UCT inbox.
  official(NoticeSource.uct),

  /// A mark was released or changed.
  mark(NoticeSource.amathuba),

  announcement(NoticeSource.amathuba),

  /// The dates printed on a published Jammie timetable. Public.
  timetable(NoticeSource.jammie);

  const NoticeKind(this.source);

  final NoticeSource source;
}

/// One thing addressed to the student, from whichever service sent it.
class RidgeNotice {
  const RidgeNotice({
    required this.key,
    required this.kind,
    required this.title,
    required this.item,
    this.from = '',
    this.excerpt = '',
    this.date,
    this.unread = false,
  });

  /// Unique within its [kind]: the id the service gave it.
  final String key;
  final NoticeKind kind;
  final String title;

  /// The course code or name, "UCT" or "Jammie".
  final String from;

  /// Its text on one line, when the list already has it.
  final String excerpt;

  /// An instant. Null when the service gave none, never a guess.
  final DateTime? date;
  final bool unread;

  /// What the service sent: a [CampusAlert], an [AmathubaUpdate], an
  /// [AmathubaActivity] or a [JammieNotice].
  final Object item;

  NoticeSource get source => kind.source;

  /// Unique across every source.
  String get id => '${kind.name}:$key';

  /// Something will be lost if this waits. Nothing is urgent because of the
  /// words in it: Ridge does not judge what UCT writes.
  bool get urgent => kind == NoticeKind.overdue && unread;
}

String _line(String text) => text
    .replaceAll(RegExp(r'^\s*•\s+', multiLine: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String alertTitle(CampusAlert alert) =>
    alert.title.isEmpty ? 'UCT notice' : alert.title;

List<RidgeNotice> uctNotices(Iterable<CampusAlert> alerts) => [
  for (final alert in alerts)
    RidgeNotice(
      key: alert.code,
      kind: NoticeKind.official,
      from: 'UCT',
      title: alertTitle(alert),
      excerpt: _line(alert.message) == alert.title ? '' : _line(alert.message),
      date: alert.date,
      unread: !alert.read,
      item: alert,
    ),
];

/// Announcements and marks. Amathuba also reports activity such as a new file;
/// that has no page to open and stays in the list of course updates.
List<RidgeNotice> amathubaNotices(
  Iterable<AmathubaUpdate> updates, {
  required bool Function(AmathubaUpdate) isNew,
}) {
  final newest = [...updates]..sort((a, b) => _later(a.date, b.date));
  return [
    for (final update in distinctUpdates(newest))
      if (update.gradeId != null || update.announcementId != null)
        RidgeNotice(
          key: update.id,
          kind: update.gradeId == null
              ? NoticeKind.announcement
              : NoticeKind.mark,
          from: _course(update.course),
          title: update.message,
          date: update.date,
          unread: isNew(update),
          item: update,
        ),
  ];
}

/// How long something stays here after its deadline. The full list of work, in
/// Amathuba, goes further back.
const overdueWindow = Duration(days: 7);

List<RidgeNotice> overdueNotices(
  Iterable<AmathubaActivity> work, {
  required DateTime now,
  required bool Function(String id) seen,
}) => [
  for (final item in work)
    if (!item.completed)
      if (item.due case final due?)
        if (due.isBefore(now) && now.difference(due) < overdueWindow)
          RidgeNotice(
            key: item.id,
            kind: NoticeKind.overdue,
            from: _course(item.course),
            title: item.title,
            excerpt:
                'Was due ${inSentence(plainDeadline(due, uctTime(now)))}. '
                'Not marked as done.',
            date: due,
            unread: !seen(item.id),
            item: item,
          ),
];

String _course(String name) {
  final course = courseLabel(name);
  return course.code.isEmpty ? course.title : course.code;
}

/// The words printed on one or more timetables, and the routes they are on.
class JammieNotice {
  const JammieNotice(this.text, this.routes);

  final String text;
  final List<ShuttleRoute> routes;

  ShuttleServicePeriod? get period => ShuttleServicePeriod.parse(text);

  /// "Route 9B", "Routes 1, 5 and 9B" or "14 routes".
  String get routeNames {
    final numbers = {for (final route in routes) route.number.trim()}.toList();
    if (numbers.length > 4) return '${numbers.length} routes';
    if (numbers.length < 2) return 'Route ${numbers.firstOrNull ?? ''}'.trim();
    return 'Routes ${numbers.take(numbers.length - 1).join(', ')} '
        'and ${numbers.last}';
  }
}

/// When this phone first read a timetable's words. [first] is null for the ones
/// that were there from the start: they are not news.
typedef JammieSeen = ({DateTime? first, bool read});

/// One notice for each distinct text, however many timetables carry it. Dates
/// that have passed drop out.
///
/// UCT prints these words on a timetable without saying when, so the date is
/// when Ridge first read them. With saved routes, only news about those is new.
List<RidgeNotice> jammieNotices(
  Iterable<ShuttleRoute> routes, {
  required DateTime now,
  required JammieSeen? Function(String text) seen,
  Set<String> saved = const {},
}) {
  final day = shuttleDay(uctTime(now));
  final byText = <String, List<ShuttleRoute>>{};
  for (final route in routes) {
    final text = _line(route.notice);
    if (text.isNotEmpty) byText.putIfAbsent(text, () => []).add(route);
  }
  final hasSaved = routes.any((route) => saved.contains(route.favoriteId));
  return [
    for (final MapEntry(key: text, value: routes) in byText.entries)
      if (JammieNotice(text, routes) case final item
          when item.period == null || !item.period!.end.isBefore(day))
        RidgeNotice(
          key: text,
          kind: NoticeKind.timetable,
          from: 'Jammie',
          title: printedNotice(text),
          excerpt: [item.routeNames, ?_when(item.period, day)].join(' · '),
          date: seen(text)?.first,
          unread:
              seen(text) != null &&
              seen(text)!.first != null &&
              !seen(text)!.read &&
              (!hasSaved ||
                  routes.any((route) => saved.contains(route.favoriteId))),
          item: item,
        ),
  ];
}

/// A timetable's words in sentence case, where UCT set them in capitals.
String printedNotice(String text) {
  if (text != text.toUpperCase()) return text;
  final names = {...campusMonths, ...campusDays, 'Jammie', 'UCT'};
  return text
      .toLowerCase()
      .replaceAllMapped(
        RegExp(r'[a-z]+'),
        (word) =>
            names.where((name) => name.toLowerCase() == word[0]).firstOrNull ??
            word[0]!,
      )
      .replaceFirstMapped(
        RegExp(r'^[a-z]'),
        (first) => first[0]!.toUpperCase(),
      );
}

String? _when(ShuttleServicePeriod? period, DateTime day) {
  if (period == null) return null;
  final starts = period.start.isAfter(day);
  final date = starts ? period.start : period.end;
  return '${starts ? 'From' : 'Until'} ${date.day} ${campusMonths[date.month - 1]}';
}

int _later(DateTime? a, DateTime? b) =>
    (b ?? DateTime.utc(1970)).compareTo(a ?? DateTime.utc(1970));

/// Newest first. At the same moment, the more pressing kind.
int compareNotices(RidgeNotice a, RidgeNotice b) {
  final date = _later(a.date, b.date);
  return date != 0 ? date : a.kind.index.compareTo(b.kind.index);
}

typedef NoticeDay = ({String title, bool urgent, List<RidgeNotice> notices});

/// What cannot wait, then day by day. Within a day, unread before read and the
/// more pressing kind before the other.
///
/// [fresh] keeps what was unread a moment ago in its place, so that a list does
/// not move under the finger that marks something as read.
List<NoticeDay> noticeDays(
  Iterable<RidgeNotice> notices,
  DateTime now, {
  bool Function(RidgeNotice notice) fresh = _unread,
}) {
  bool pressing(RidgeNotice notice) =>
      notice.kind == NoticeKind.overdue && fresh(notice);
  final urgent = notices.where(pressing).toList()..sort(compareNotices);
  final rest = notices.where((notice) => !pressing(notice)).toList()
    ..sort(compareNotices);
  final days = <String, List<RidgeNotice>>{};
  for (final notice in rest) {
    final day = notice.date == null && notice.kind == NoticeKind.timetable
        ? 'Jammie timetables'
        : noticeDay(notice.date, now);
    days.putIfAbsent(day, () => []).add(notice);
  }
  return [
    if (urgent.isNotEmpty) (title: 'Overdue', urgent: true, notices: urgent),
    for (final MapEntry(:key, :value) in days.entries)
      (
        title: key,
        urgent: false,
        notices: value
          ..sort((a, b) {
            if (fresh(a) != fresh(b)) return fresh(a) ? -1 : 1;
            final kind = fresh(a) ? a.kind.index.compareTo(b.kind.index) : 0;
            return kind != 0 ? kind : compareNotices(a, b);
          }),
      ),
  ];
}

bool _unread(RidgeNotice notice) => notice.unread;

/// "Today", "Yesterday", "Monday 9 November" or "9 November 2025". [now] is
/// campus time.
String noticeDay(DateTime? date, DateTime now) {
  if (date == null) return 'No date';
  final day = uctTime(date);
  final age = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (age == 0) return 'Today';
  if (age == 1) return 'Yesterday';
  final month = campusMonths[day.month - 1];
  if (day.year != now.year) return '${day.day} $month ${day.year}';
  return '${campusDays[day.weekday - 1]} ${day.day} $month';
}

/// Everything a bell, a card or a home-screen widget needs to know.
class NoticesSummary {
  const NoticesSummary({
    this.unread = 0,
    this.bySource = const {},
    this.lead,
    this.silent = const {},
  });

  factory NoticesSummary.of(
    Iterable<RidgeNotice> notices, {
    Set<NoticeSource> silent = const {},
  }) {
    final unread = notices.where((notice) => notice.unread).toList()
      ..sort((a, b) {
        if (a.urgent != b.urgent) return a.urgent ? -1 : 1;
        return compareNotices(a, b);
      });
    final bySource = <NoticeSource, int>{};
    for (final notice in unread) {
      bySource.update(notice.source, (count) => count + 1, ifAbsent: () => 1);
    }
    return NoticesSummary(
      unread: unread.length,
      bySource: bySource,
      lead: unread.firstOrNull,
      silent: silent,
    );
  }

  final int unread;
  final Map<NoticeSource, int> bySource;

  /// The unread notice to show when there is room for one.
  final RidgeNotice? lead;

  /// Asked, and did not answer. "Nothing new" is not known while one is here.
  final Set<NoticeSource> silent;

  bool get urgent => lead?.urgent ?? false;

  /// "UCT", "UCT and Amathuba".
  String get silentNames => [
    for (final source in NoticeSource.values)
      if (silent.contains(source)) source.label,
  ].join(' and ');

  /// "Notices from UCT and Amathuba didn’t load". Only when something is
  /// [silent].
  String get silentWords => 'Notices from $silentNames didn’t load';

  /// "Notices, 3 new".
  String get spoken => [
    'Notices',
    if (unread > 0) '$unread new',
    if (unread == 0 && silent.isEmpty) 'nothing new',
    if (silent.isNotEmpty) 'those from $silentNames didn’t load',
  ].join(', ');
}
