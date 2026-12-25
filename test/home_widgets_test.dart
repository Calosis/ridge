import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/course_names.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/core/home_widgets/home_widgets.dart';
import 'package:ridge/data/amathuba/amathuba_activity.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/data/schedule/campus_briefing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A made-up student on a made-up connection.
class _Portal extends StudentPortal {
  StudentSession _state = StudentSession.active;
  String? _who = '1001';
  int _version = 0;
  String title = 'CSC2002S/LEC';

  void become(StudentSession state, {String? who = '1001'}) {
    _version++;
    _state = state;
    _who = who;
    authenticated = state == StudentSession.active;
    notifyListeners();
  }

  Future<void> Function()? leave;

  @override
  Future<void> signOut() async {
    become(StudentSession.visitor, who: null);
    await leave?.call();
  }

  @override
  StudentSession get session => _state;
  @override
  String? get account => _who;
  @override
  int get generation => _version;
  @override
  Future<bool> restore() async => authenticated;
  @override
  Future<List<CampusAlert>> alerts() async => const [];
  @override
  Future<CalendarFeed> timetable(DateTime start, DateTime end) async {
    final at = DateTime.now().toUtc().add(const Duration(hours: 2));
    return CalendarFeed(
      events: [
        StudentEvent.fromJson({
          'desc1': title,
          'locationDescription': 'Leslie Social 2A',
          'start': at.toIso8601String(),
          'end': at.add(const Duration(minutes: 45)).toIso8601String(),
        }, calendar: 'Timetable'),
      ],
      errors: const [],
      calendars: const ['Timetable'],
    );
  }
}

/// The Android half: keeps one document and counts sign-outs.
class _Phone {
  _Phone() {
    messenger.setMockMethodCallHandler(HomeWidgets.channel, _answer);
  }

  static final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  int epoch = 0;
  String? document;
  int reads = 0;
  int writes = 0;

  Future<Object?> _answer(MethodCall call) async {
    if (call.method == 'read') {
      reads++;
      return {'epoch': epoch, 'document': document};
    }
    if (call.method != 'publish') return null;
    final sent = Map<String, Object?>.from(call.arguments as Map);
    if (sent['epoch'] != epoch) return false;
    document = sent['document'] as String;
    writes++;
    return true;
  }

  /// What clearPortalSession does.
  Future<void> signOut() async {
    epoch++;
    document = null;
    await messenger.handlePlatformMessage(
      HomeWidgets.channel.name,
      HomeWidgets.channel.codec.encodeMethodCall(MethodCall('cleared', epoch)),
      (_) {},
    );
  }

  /// Waits for a document that [test] accepts.
  Future<String> until(bool Function(String document) test) async {
    for (var i = 0; i < 80; i++) {
      if (document case final document? when test(document)) return document;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    fail('No such document. The last one was $document');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Portal portal;
  late CampusStore store;
  late CampusBriefing briefing;
  late CourseworkFeed coursework;
  late CourseNames names;
  late _Phone phone;
  final open = <HomeWidgets>[];

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    portal = _Portal()..authenticated = true;
    store = CampusStore(
      await SharedPreferences.getInstance(),
      client: MockClient((_) async => http.Response('', 503)),
      portal: portal,
      secondarySignOut: () async {},
    );
    briefing = CampusBriefing(portal, classes: store.classes);
    coursework = CourseworkFeed();
    names = CourseNames();
    phone = _Phone();
  });

  tearDown(() {
    for (final widgets in open) {
      widgets.dispose();
    }
    open.clear();
    briefing.dispose();
    store.dispose();
    _Phone.messenger.setMockMethodCallHandler(HomeWidgets.channel, null);
  });

  Future<HomeWidgets> start() async {
    final widgets = HomeWidgets(
      store: store,
      briefing: briefing,
      coursework: coursework,
      names: names,
    );
    open.add(widgets);
    await widgets.start();
    return widgets;
  }

  AmathubaActivity quiz(String title) => AmathubaActivity.fromJson({
    'id': 'https://activity.example/1',
    'dueDate': DateTime.now()
        .toUtc()
        .add(const Duration(days: 2))
        .toIso8601String(),
    'source': {
      'name': title,
      'organization': {'name': 'CSC2002S_2026'},
    },
  });

  Map<String, dynamic> read(String document) =>
      jsonDecode(document) as Map<String, dynamic>;

  test('writes classes, coursework and names as they arrive', () async {
    await start();
    await briefing.refresh();
    await phone.until((text) => text.contains('Leslie Social 2A'));

    coursework.publish([quiz('Quiz 4')], DateTime.now().toUtc());
    names.fromExams({'CSC2002S': 'Parallel programming'});
    final document = read(
      await phone.until(
        (text) => text.contains('Quiz 4') && text.contains('Parallel'),
      ),
    );
    final event = ((document['day'] as Map)['events'] as List).single as Map;
    expect(
      (event['title'], event['short']),
      ('Parallel programming', 'CSC2002S'),
    );
    // The classes have their own saved copy, so this file keeps no second one.
    expect(jsonEncode(document['facts']), isNot(contains('Leslie')));
  });

  test('a start without news shows what was kept', () async {
    coursework.publish([quiz('Quiz 4')], DateTime.now().toUtc());
    final first = await start();
    await phone.until((text) => text.contains('Quiz 4'));
    first.dispose();
    open.clear();

    coursework = CourseworkFeed();
    await start();
    final writes = phone.writes;
    names.fromExams({'STA1000S': 'Statistics'});
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(phone.writes, greaterThanOrEqualTo(writes));
    expect(phone.document, contains('Quiz 4'));
  });

  group('deadlines from the last time', () {
    Future<void> restart({bool ended = false}) async {
      // Ridge runs once. What ran before must not write any more.
      for (final widgets in open) {
        widgets.dispose();
      }
      open.clear();
      coursework.publish([quiz('Quiz 4')], DateTime.now().toUtc());
      final first = await start();
      await phone.until((text) => text.contains('Quiz 4'));
      first.dispose();
      open.clear();
      coursework = CourseworkFeed();
      if (ended) coursework.clear();
    }

    test('are for the Amathuba tab, until it has an answer', () async {
      await restart();
      var heard = 0;
      coursework.addListener(() => heard++);
      await start();
      final last = coursework.remembered.value!;
      expect(last.items.single.title, 'Quiz 4');
      expect(last.items.single.course, contains('CSC2002S'));
      expect(last.items.single.url, isNull);
      expect(DateTime.now().difference(last.readAt).inMinutes, 0);
      // Home, the tasks and the notices know as little as before.
      expect(coursework.items, isNull);
      expect(heard, 0);

      coursework.publish(const [], DateTime.now().toUtc());
      expect(coursework.remembered.value, isNull);
    });

    test('are never those of somebody else', () async {
      await restart();
      portal.become(StudentSession.active, who: '1002');
      await start();
      expect(coursework.remembered.value, isNull);
      await phone.until((text) => !text.contains('Quiz 4'));
    });

    test('go on sign-out and with another account', () async {
      await restart();
      await start();
      expect(coursework.remembered.value, isNotNull);
      await phone.signOut();
      expect(coursework.remembered.value, isNull);

      phone.document = null;
      await restart();
      await start();
      expect(coursework.remembered.value, isNotNull);
      portal.become(StudentSession.active, who: '1002');
      expect(coursework.remembered.value, isNull);
    });

    test('are gone when Amathuba turned out to have ended first', () async {
      await restart(ended: true);
      await start();
      expect(coursework.remembered.value, isNull);
      await phone.until((text) => !text.contains('Quiz 4'));
    });
  });

  test('a sign-out leaves nothing behind', () async {
    await start();
    coursework.publish([quiz('Quiz 4')], DateTime.now().toUtc());
    await briefing.refresh();
    await phone.until(
      (text) => text.contains('Leslie') && text.contains('Quiz 4'),
    );

    portal.leave = phone.signOut;
    await store.signOut();
    final document = await phone.until((text) => text.isNotEmpty);
    expect(document, isNot(contains('Leslie')));
    expect(document, isNot(contains('Quiz 4')));
    expect(document, isNot(contains('CSC2002S')));
    expect(document, contains('Sign in to Ridge'));
    expect(coursework.items, isNull);
  });

  test('another account starts empty', () async {
    await start();
    coursework.publish([quiz('Quiz 4')], DateTime.now().toUtc());
    await briefing.refresh();
    await phone.until(
      (text) => text.contains('CSC2002S') && text.contains('Quiz 4'),
    );

    portal.title = 'MAM2000W/LEC';
    portal.become(StudentSession.active, who: '1002');
    final document = await phone.until((text) => text.contains('MAM2000W'));
    expect(document, isNot(contains('CSC2002S')));
    expect(document, isNot(contains('Quiz 4')));
  });

  test('a session that UCT ended hides the classes', () async {
    await start();
    await briefing.refresh();
    await phone.until((text) => text.contains('Leslie'));

    portal.become(StudentSession.ended);
    final document = await phone.until((text) => !text.contains('Leslie'));
    expect(document, contains('Sign in again'));
  });

  test('an iPhone gets the same file, a computer none', () async {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await start();
    expect(phone.reads, 0);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await start();
    coursework.publish([quiz('Quiz 4')], DateTime.now().toUtc());
    await phone.until((text) => text.contains('Quiz 4'));
    expect(phone.reads, 1);
  });

  test('where nothing draws widgets, nothing happens', () async {
    _Phone.messenger.setMockMethodCallHandler(HomeWidgets.channel, null);
    await start();
    await briefing.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    expect(phone.document, isNull);
    expect(await HomeWidgets.canAdd(), isFalse);
    expect(await HomeWidgets.add(HomeWidgetKind.today), isFalse);
  });
}
