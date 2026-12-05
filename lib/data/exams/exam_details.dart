import '../portal/student_models.dart';

bool isExamEvent(StudentEvent event) => RegExp(
  r'\b(exam|exams|examination|examinations)\b',
  caseSensitive: false,
).hasMatch('${event.calendar} ${event.title}');

/// Completion follows the published finish time, independent of viewing a celebration.
bool isExamComplete(StudentEvent event, DateTime instant) =>
    isExamEvent(event) &&
    event.start != null &&
    event.end != null &&
    event.end!.isAfter(event.start!) &&
    !event.end!.isAfter(instant);

String examDuration(int? minutes) {
  if (minutes == null) return 'Not provided';
  if (minutes == 0) return 'None';

  return [
    if (minutes >= 60) '${minutes ~/ 60} hr',
    if (minutes % 60 > 0) '${minutes % 60} min',
  ].join(' ');
}

int? _minutes(String? text) {
  if (text == null) return null;

  final hours = RegExp(
    r'(\d+)\s*(?:hrs?|hours?)',
    caseSensitive: false,
  ).firstMatch(text);
  final minutes = RegExp(r'(\d+)\s*min', caseSensitive: false).firstMatch(text);
  if (hours == null && minutes == null) return null;

  return (int.tryParse(hours?.group(1) ?? '') ?? 0) * 60 +
      (int.tryParse(minutes?.group(1) ?? '') ?? 0);
}

/// Presentation fields from UCT's published card; missing values stay explicit.
class ExamDetails {
  ExamDetails(this.event) {
    final lines = event.details
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    String? value(String label) {
      for (final line in lines) {
        if (line.toLowerCase().startsWith(label.toLowerCase())) {
          return line.substring(label.length).trim();
        }
      }
      return null;
    }

    readingMinutes = _minutes(value('Reading time:'));
    writingMinutes = _minutes(value('Writing time:'));
    totalMinutes =
        _minutes(value('Total duration:')) ??
        (event.end != null && event.start != null
            ? event.end!.difference(event.start!).inMinutes
            : null);
    final free = lines
        .where(
          (line) => !RegExp(
            r'^(Reading time|Writing time|Total duration|Seat#?\s*):',
            caseSensitive: false,
          ).hasMatch(line),
        )
        .toList();
    subject = free.isNotEmpty
        ? free.first
        : event.title.replaceFirst(
            RegExp(r'\s+Exam$', caseSensitive: false),
            '',
          );
    venue = event.location.isNotEmpty
        ? event.location
        : free.length > 1
        ? free.last
        : '';
    final rawSeat = value('Seat#:') ?? value('Seat:');
    seat = rawSeat == null || rawSeat.isEmpty || rawSeat.toUpperCase() == 'N/A'
        ? null
        : rawSeat;
    paper = RegExp(
      r'Paper\s+\d+',
      caseSensitive: false,
    ).firstMatch(event.subtitle)?.group(0);
  }

  final StudentEvent event;
  late final String subject;
  late final String venue;
  late final String? seat;
  late final String? paper;
  late final int? readingMinutes;
  late final int? writingMinutes;
  late final int? totalMinutes;
}

List<StudentEvent> upcomingExams(
  Iterable<StudentEvent> events,
  DateTime instant,
) =>
    (events
        .where(
          (e) =>
              isExamEvent(e) &&
              e.start != null &&
              (e.end ?? e.start)!.isAfter(instant),
        )
        .toList()
      ..sort((a, b) => a.start!.compareTo(b.start!)));

String examCountdown(StudentEvent event, DateTime localNow) {
  final start = uctTime(event.start!);
  final instant = localNow.subtract(const Duration(hours: 2));
  if (!event.start!.isAfter(instant) &&
      (event.end ?? event.start)!.isAfter(instant)) {
    return 'In progress';
  }

  final days = DateTime.utc(start.year, start.month, start.day)
      .difference(DateTime.utc(localNow.year, localNow.month, localNow.day))
      .inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';

  return 'In $days days';
}
