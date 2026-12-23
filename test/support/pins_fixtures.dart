import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/data/mail/mail_models.dart';
import 'package:ridge/data/shuttles/shuttle_timetable.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/course_pins.dart';
import 'package:ridge/features/amathuba/known_courses.dart';
import 'package:ridge/features/mail/mail_glance.dart';
import 'package:ridge/features/today/pins/today_shelf.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Everything here is made up.
class PinsPortal extends StudentPortal {
  PinsPortal(this._account)
    : super(
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      );

  String? _account;
  int _changes = 0;

  @override
  int get generation => _changes;

  @override
  String? get account => _account;

  @override
  StudentSession get session =>
      _account == null ? StudentSession.visitor : StudentSession.active;

  /// Null signs out.
  void become(String? account) {
    _account = account;
    _changes++;
    notifyListeners();
  }
}

AmathubaCourse pinCourse(
  String code,
  String name, {
  int year = 2026,
  bool pinned = false,
  String? id,
}) => AmathubaCourse.fromJson({
  'pinned': pinned,
  'organization': {
    'id': id ?? '$code$year',
    'name': code.isEmpty ? name : '$code $year | $name',
    'code': code.isEmpty ? '' : '${code}_$year',
    'homeUrl': 'https://amathuba.uct.ac.za/d2l/home/1',
    'isActive': true,
    'hasGradesEnabled': true,
    'semester': {'name': '$year'},
  },
});

final pinCourses = [
  pinCourse('CSC2002S', 'Computer Science 2B'),
  pinCourse('MAM2000W', 'Mathematics 2'),
  pinCourse('PHI1024F', 'Introduction to Philosophy'),
  pinCourse('ACC2012W', 'Financial Accounting and Reporting for Business'),
  pinCourse('CSC1015F', 'Computer Science 1A', year: 2025),
];

AmathubaActivity pinWork(String title, String course, String due) =>
    AmathubaActivity.fromJson({
      'id': title,
      'dueDate': due,
      'source': {
        'name': title,
        'organization': {'id': course, 'name': course},
      },
    });

ShuttleRoute pinRoute(String number, String name) => ShuttleRoute(
  id: number,
  number: number,
  name: name,
  notice: 'Valid 14 September to 31 December 2026',
  sourceUrl: 'https://docs.google.com/spreadsheets/d/e/sample/pubhtml',
  checkedAt: DateTime.utc(2026, 10, 20, 7),
  tabs: [
    for (final (i, label) in ['Mon - Fri', 'Sat - Sun'].indexed)
      Timetable(
        label: label,
        gid: '$i',
        rows: [
          ['UC SOUTH', 'CLAREMONT'],
          for (final hour in ['07', '10', '12', '14', '17'])
            ['$hour:30', '$hour:45'],
        ],
      ),
  ],
);

/// A store for [account], or for a visitor. [connected] is the Amathuba account
/// on the phone.
Future<(CampusStore, PinsPortal)> pinsStore({
  String? account = 'student-1',
  String? connected = '77',
  List<AmathubaCourse>? courses,
  Map<String, Object> saved = const {},
  void Function(Uri)? onRequest,
}) async {
  SharedPreferences.setMockInitialValues({
    'ridgeWelcomed': true,
    'amathuba.account.v1': ?connected,
    ...saved,
  });
  FlutterSecureStorage.setMockInitialValues({});
  TodayShelf.clock = () => DateTime.utc(2026, 12, 23);
  CourseworkFeed.instance.clear();
  await KnownCourses.instance.forget();
  await CoursePins.instance.forget();
  await AmathubaAccount.instance.ended();
  final preferences = await SharedPreferences.getInstance();
  if (connected != null) {
    await preferences.setString('amathuba.account.v1', connected);
  }
  await AmathubaAccount.instance.load();
  await KnownCourses.instance.load();
  if (courses != null) KnownCourses.instance.publish(courses);
  final portal = PinsPortal(account);
  final store = CampusStore(
    preferences,
    client: MockClient((request) async {
      onRequest?.call(request.url);
      return http.Response('', 503);
    }),
    portal: portal,
  )..routes = [pinRoute('1', 'Claremont'), pinRoute('9A', 'Obs Square')];
  return (store, portal);
}

void setUnread(StudentPortal portal, int unread) =>
    MailGlance.writer(portal).inboxLoaded(
      generation: portal.generation,
      inbox: MailFolder(id: 'i', name: 'Inbox', unread: unread, total: 40),
      messages: const [],
    );
