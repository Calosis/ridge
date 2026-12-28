import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/live/live_storage.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';

/// Exams, a way to them and UCT's rules for them. The student, the seats and
/// the buses are made up.

StudentEvent examOn(
  String day, {
  String code = 'CSC2002S',
  String subject = 'Parallel programming',
  String from = '09:00',
  String? to = '11:15',
  String venue = 'Sports Centre',
  String seat = '114',
  int paper = 1,
}) => StudentEvent.fromJson({
  'description1': '$code Exam',
  'description2': '$code Paper $paper',
  'description3':
      '$subject\nReading time: 0hrs 15min\nWriting time: 2hrs\n'
      'Total duration: 2hrs 15min\n$venue\nSeat#: $seat',
  'courseCode': code,
  'locCode': venue,
  'start': '${day}T$from:00+02:00',
  'end': to == null ? null : '${day}T$to:00+02:00',
}, calendar: 'Examinations');

/// Buses to both ends of Upper Campus.
List<ShuttleRoute> examRoutes({DateTime? checkedAt}) => [
  _route('1', 'Claremont', checkedAt, [
    ['CLAREMONT', 'UC SOUTH', 'TUGWELL'],
    ['06:40', '06:58', '07:05'],
    ['07:20', '07:38', '07:45'],
    ['07:50', '08:12', '08:20'],
    ['08:20', '08:42', '08:50'],
    ['12:30', '12:48', '12:55'],
    ['13:05', '13:23', '13:30'],
  ]),
  _route('9', 'Hiddingh', checkedAt, [
    ['HIDDINGH', 'UC NORTH'],
    ['07:00', '07:25'],
  ]),
];

ShuttleRoute _route(
  String number,
  String name,
  DateTime? checkedAt,
  List<List<String>> rows,
) => ShuttleRoute(
  id: number,
  number: number,
  name: name,
  notice: '',
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample$number/pubhtml',
  checkedAt: checkedAt,
  tabs: [Timetable(label: 'Mon - Fri', gid: number, rows: rows)],
);

/// The parts of UCT's exam policy manual that Ridge keeps, shortened.
const examRulesText =
    '# 5.2 Identification at examinations (PC437, PC0719/1991)\n'
    'Students are required to present their student registration cards at all '
    'University examinations.\n'
    '5.2.1 If a student fails to present his or her student registration card '
    'at an examination written on campus, and cannot be identified by a '
    'departmental representative, he or she will be required to produce his or '
    'her student registration card within 5 working days to the relevant '
    'department. If the student fails to do so, his/her results for that '
    'examination in the subject involved will be cancelled.\n'
    '# 5.6 Formula sheets and other printed material\n'
    'Dictionaries are not allowed unless the examiner has indicated '
    'otherwise.\n'
    '# APPENDIX A: INSTRUCTIONS TO PRINCIPAL INVIGILATORS\n'
    '1.2 The candidates are permitted to enter 15 minutes before an '
    'examination is due to begin.\n'
    '1. ANY BOOKS, NOTES, BAGS OR OTHER MATERIAL NOT AUTHORISED FOR USE IN '
    'THIS EXAMINATION MUST BE PLACED UNDER YOUR DESK.\n'
    '2. NO STUDENT IN THIS VENUE SHALL HAVE ON THEIR PERSON OR DESK ANY DEVICE '
    'CAPABLE OF THE STORAGE, RETRIEVAL, TRANSMISSION, OR RECEPTION OF DATA '
    'INCLUDING (BUT NOT LIMITED TO) CELLPHONES, SMARTPHONES, CALCULATORS, '
    'TABLETS, LAPTOPS, MP3 PLAYERS, IPODS, AND WATCHES.\n'
    '3. EXCEPTIONS MAY BE GRANTED BY COURSE CONVENORS (E.G. NON-PROGRAMMABLE '
    'CALCULATORS).\n'
    '4. A DEVICE SPECIFIED IN (2) THAT IS BROUGHT INTO AN EXAMINATION VENUE '
    'MUST BE PLACED IN A BAG THAT IS NOT ON THE STUDENT’S DESK AND MUST BE '
    'SWITCHED OFF.\n'
    '6. IF THERE ARE ANY STUDENTS PRESENT WITH EXTRA TIME CONCESSIONS, THEY '
    'ARE TO WRITE IN THE EXTRA TIME VENUE (AS COMMUNICATED IN YOUR LETTER).\n'
    '7. YOU MAY NOT LEAVE DURING THE FIRST SIXTY OR THE LAST TWENTY MINUTES OF '
    'THE EXAMINATION. PLEASE NOTE THAT YOU WILL NOT BE ALLOWED TO LEAVE THE '
    'VENUE TO GO TO THE TOILET WITHIN THE FIRST HOUR OF THE EXAMINATION.\n'
    '2.5 Each entrance to the venue should be monitored to receive latecomers '
    'and direct them to their tables after the distribution of papers. No '
    'latecomers may be admitted to the venue after an hour has elapsed. No '
    'extra time may be given to latecomers.\n'
    '5.1 A candidate who has to leave the examination venue for medical '
    'reasons will be escorted to the Paramedic stationed outside by an '
    'invigilator.';

/// UCT's rules as Ridge saved them, or none. Nothing answers.
Future<LiveData> examDayLive({
  String? rules = examRulesText,
  DateTime? readAt,
  Future<http.Response> Function(http.Request request)? answer,
}) async {
  final storage = LiveStorage.memory();
  if (rules != null) {
    await storage.write(
      examManualSource.id,
      SavedReply(
        address: examManualSource.uri,
        checkedAt: readAt ?? DateTime.now().toUtc(),
        bytes: utf8.encode(rules),
      ),
    );
  }
  return LiveData(
    storage: storage,
    client: MockClient(
      answer ?? (_) async => throw http.ClientException('offline'),
    ),
  );
}
