import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/building.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/features/amathuba/amathuba_account.dart';
import 'package:ridge/features/amathuba/course_pins.dart';
import 'package:ridge/features/amathuba/forget_amathuba.dart';
import 'package:ridge/features/amathuba/known_courses.dart';
import 'package:ridge/features/hub/hub_services.dart';
import 'package:ridge/features/profile/sign_out.dart';
import 'package:ridge/features/search/campus_destinations.dart';
import 'package:ridge/features/today/pins/pin_choices.dart';
import 'package:ridge/features/today/pins/pin_face.dart';
import 'package:ridge/features/today/pins/pin_layout.dart';
import 'package:ridge/features/today/pins/today_shelf.dart';
import 'package:ridge/features/today/today_arrangement.dart';
import 'package:ridge/features/today/today_moment.dart' show TodayTile;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/pins_fixtures.dart';

final _now = DateTime.utc(2026, 12, 23, 10);

List<String> _ids(TodayShelf shelf) => [for (final pin in shelf.pins) pin.id];

List<String> _titles(CampusStore store) => [
  for (final pin in TodayShelf.of(store).pins)
    ?PinFaces(store, _now).of(pin)?.title,
];

/// The same phone after Ridge was closed and opened again.
Future<TodayShelf> _again(CampusStore store) async {
  await Future<void>.delayed(Duration.zero);
  return TodayShelf(
    store.preferences,
    PersonalCalendar(store.preferences, store.studentPortal),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Ridge’s own choice', () {
    test(
      'two courses, those pinned in Amathuba first, then the pages',
      () async {
        final (store, _) = await pinsStore(
          courses: [
            pinCourse('MAM2000W', 'Mathematics 2'),
            pinCourse('CSC2002S', 'Computer Science 2B', pinned: true),
            pinCourse('CSC2042S', 'Machine Learning', pinned: true),
            pinCourse('INF2011S', 'Systems Analysis', pinned: true),
          ],
        );
        expect(TodayShelf.of(store).isOwn, isFalse);
        expect(_ids(TodayShelf.of(store)), [
          'CSC2002S2026',
          'CSC2042S2026',
          'Mail',
          'Results',
          'Jammie',
          'card',
        ]);
      },
    );

    test('a pin made in Ridge’s Amathuba counts like Amathuba’s own', () async {
      final (store, _) = await pinsStore(courses: pinCourses);
      await CoursePins.instance.load();
      await CoursePins.instance.toggle(pinCourses[2]);
      expect(_ids(TodayShelf.of(store)).take(2), [
        'PHI1024F2026',
        'CSC2002S2026',
      ]);
    });

    test('results lead when no course is of this year', () async {
      for (final courses in [
        null,
        <Never>[],
        [pinCourse('CSC1015F', 'Computer Science 1A', year: 2025)],
      ]) {
        final (store, _) = await pinsStore(courses: courses);
        expect(_ids(TodayShelf.of(store)), [
          'Results',
          'Mail',
          'Jammie',
          'card',
        ]);
      }
    });

    test('a new year lets go of last year’s courses', () async {
      final (store, _) = await pinsStore(courses: pinCourses);
      expect(_ids(TodayShelf.of(store)).first, 'CSC2002S2026');
      TodayShelf.clock = () => DateTime.utc(2027, 1, 4);
      expect(_ids(TodayShelf.of(store)).first, 'Results');
    });

    test('a visitor gets what works without an account', () async {
      final (store, _) = await pinsStore(account: null, connected: null);
      final shelf = TodayShelf.of(store);
      expect(_ids(shelf), [
        'Jammie',
        'library-hours',
        'academic-dates',
        'clubs',
      ]);
      for (final pin in shelf.pins) {
        expect(PinFaces(store, _now).of(pin)!.detail, isNot('UCT sign-in'));
      }
    });

    test('never repeats the dock', () async {
      for (final account in [null, 'student-1']) {
        final (store, _) = await pinsStore(account: account);
        expect(_ids(TodayShelf.of(store)), isNot(contains('Amathuba')));
      }
    });
  });

  test('every page has a name of its own that never changes', () async {
    final (store, _) = await pinsStore();
    final ids = [for (final page in campusDestinations(store)) page.id];
    expect(ids, isNot(contains('')));
    expect(ids.toSet(), hasLength(ids.length));
    expect(
      ids,
      containsAll({
        for (final visitor in [true, false])
          for (final pin in suggestedPins(visitor: visitor)) pin.id,
      }),
    );
    // Phones remember these. Renaming one loses its pin.
    expect(
      ids,
      containsAll([
        'Amathuba', 'Mail', 'Jammie', 'planner', 'exams', 'Results', //
        'library', 'booking', 'writing', 'fees', 'aid', 'careers', 'clubs',
        'card', 'notices', 'timetable', 'tasks', 'focus', 'whats-on',
        'library-hours', 'events', 'academic-dates', 'computer-labs',
        'wellness-gym', 'how-do-i', 'campus-protection', 'saved',
      ]),
    );
  });

  test('everything in the list belongs to a group with a name', () async {
    final (store, _) = await pinsStore(courses: pinCourses);
    final groups = PinChoices(PinFaces(store, _now)).groups('');
    expect(groups.map((group) => group.title), [
      'Your courses',
      'Every day',
      'Study',
      'Money and careers',
      'Campus life',
      'Support',
    ]);
    // Last year's course is found by its name only.
    expect(groups.first.choices, hasLength(4));
    final found = PinChoices(PinFaces(store, _now)).groups('1015');
    expect(found.single.choices.single.title, 'Computer Science 1A');
  });

  group('A changed shelf', () {
    test('stays exactly as it was left', () async {
      final (store, _) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      expect(await shelf.remove(const TodayPin.page('Results')), isTrue);
      expect(await shelf.add(const TodayPin.page('exams')), isTrue);
      final left = _ids(shelf);
      expect(left, [
        'CSC2002S2026',
        'MAM2000W2026',
        'Mail',
        'Jammie',
        'card',
        'exams',
      ]);

      // Ridge would choose something else by now.
      KnownCourses.instance.publish(pinCourses.reversed.toList());
      TodayShelf.clock = () => DateTime.utc(2027, 2, 1);
      expect(_ids(shelf), left);
      expect(_ids(await _again(store)), left);
    });

    test('takes nothing twice', () async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      await shelf.add(const TodayPin.page('Mail'));
      expect(shelf.isOwn, isFalse);
      await shelf.arrange(const [
        TodayPin.page('Mail'),
        TodayPin.page('fees'),
        TodayPin.page('Mail'),
      ]);
      expect(_ids(shelf), ['Mail', 'fees']);
    });

    test('can be undone, also back to Ridge’s choice', () async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      final before = _ids(shelf);
      final undo = shelf.snapshot();
      await shelf.remove(const TodayPin.page('Mail'));
      final second = shelf.snapshot();
      await shelf.remove(const TodayPin.page('Jammie'));
      await second();
      expect(_ids(shelf), ['Results', 'Jammie', 'card']);
      await undo();
      expect(_ids(shelf), before);
      expect(shelf.isOwn, isFalse);
      expect((await _again(store)).isOwn, isFalse);
    });

    test('can go back to Ridge’s choice and follows it again', () async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      await shelf.arrange(const [TodayPin.page('fees')]);
      await shelf.reset();
      expect(shelf.isOwn, isFalse);
      expect(_ids(shelf).first, 'Results');
      KnownCourses.instance.publish(pinCourses);
      expect(_ids(await _again(store)).first, 'CSC2002S2026');
    });

    test('may be empty, and stays empty', () async {
      final (store, _) = await pinsStore();
      await TodayShelf.of(store).arrange(const []);
      final again = await _again(store);
      expect(again.pins, isEmpty);
      expect(again.isOwn, isTrue);
    });

    test('says so when the phone kept nothing', () async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf(_FullPreferences(), store.personal);
      expect(await shelf.add(const TodayPin.page('fees')), isFalse);
      // It still shows what was asked for, until Ridge closes.
      expect(_ids(shelf).last, 'fees');
    });
  });

  // It was a tile of its own on Home until it moved to the pins.
  group('The student card', () {
    String saved(List<String> ids) => jsonEncode({
      'pins': [
        for (final id in ids) {'kind': 'page', 'id': id},
      ],
    });
    String key(String account) =>
        TodayShelf.keyOf(PersonalCalendar.spaceOf(account));
    const hidden = '{"off": ["card"]}';
    const card = TodayPin.page('card');

    test('takes the place of the library, and only of a student', () {
      for (final courses in [
        <TodayPin>[],
        [for (final course in pinCourses) TodayPin.course(course, owner: '77')],
      ]) {
        List<String> ids({required bool card}) => [
          for (final pin in suggestedPins(
            visitor: false,
            courses: courses,
            card: card,
          ))
            pin.id,
        ];
        final now = ids(card: true), without = ids(card: false);
        expect(now.last, 'card');
        expect(without.last, 'library');
        expect(now, hasLength(without.length));
      }
      for (final hub in [
        null,
        ['radio'],
      ]) {
        expect(
          suggestedPins(visitor: true, fromHub: hub),
          isNot(contains(card)),
        );
      }
    });

    test('is the last of the student’s own pins, once', () async {
      final (store, _) = await pinsStore(
        connected: null,
        saved: {
          key('student-1'): saved(['fees', 'Mail']),
        },
      );
      final shelf = TodayShelf.of(store);
      expect(_ids(shelf), ['fees', 'Mail', 'card']);
      expect(_titles(store).last, 'Student card');
      expect(_ids(await _again(store)), ['fees', 'Mail', 'card']);

      await shelf.remove(card);
      expect(_ids(await _again(store)), ['fees', 'Mail']);
      await shelf.add(const TodayPin.page('exams'));
      expect(_ids(await _again(store)), ['fees', 'Mail', 'exams']);
    });

    test('stays where the student had pinned it', () async {
      final (store, _) = await pinsStore(
        saved: {
          key('student-1'): saved(['card', 'fees']),
        },
      );
      expect(_ids(TodayShelf.of(store)), ['card', 'fees']);
    });

    test('is there for a student who had no pins at all', () async {
      final (store, _) = await pinsStore(
        saved: {key('student-1'): saved(const [])},
      );
      final shelf = TodayShelf.of(store);
      expect(_ids(shelf), ['card']);
      await shelf.remove(card);
      expect(_ids(await _again(store)), isEmpty);
    });

    test('is not added to a full shelf, also not later', () async {
      const full = [
        'Mail', 'Results', 'Jammie', 'library', 'fees', 'exams', //
        'clubs', 'news', 'tasks', 'planner',
      ];
      expect(full, hasLength(maxTodayPins));
      final (store, _) = await pinsStore(
        saved: {key('student-1'): saved(full)},
      );
      final shelf = TodayShelf.of(store);
      expect(_ids(shelf), full);
      await shelf.remove(const TodayPin.page('news'));
      expect(_ids(await _again(store)), [...full]..remove('news'));
    });

    test('does not come back to who had hidden it', () async {
      final (store, portal) = await pinsStore(
        connected: null,
        saved: {
          'today.arrangement.v1': hidden,
          key('student-1'): saved(['fees', 'Mail']),
        },
      );
      final shelf = TodayShelf.of(store);
      expect(_ids(shelf), ['fees', 'Mail']);
      // Whoever has Ridge's choice keeps the one from before.
      portal.become('student-2');
      expect(_ids(shelf), ['Results', 'Mail', 'Jammie', 'library']);

      // Arranging Home afterwards does not bring it back either.
      final home = TodayArrangement.of(store);
      await home.show(TodayTile.weather, false);
      await home.reset();
      portal.become('student-1');
      expect(_ids(shelf), ['fees', 'Mail']);
      expect(_ids(await _again(store)), ['fees', 'Mail']);
      // Unless they ask for it.
      await shelf.add(card);
      expect(_ids(await _again(store)), ['fees', 'Mail', 'card']);
    });

    test('is every account’s own matter', () async {
      final (store, portal) = await pinsStore(
        connected: null,
        saved: {
          key('student-1'): saved(['fees']),
          key('student-2'): saved(['exams']),
          TodayShelf.keyOf(PersonalCalendar.visitor): saved(['clubs']),
        },
      );
      final shelf = TodayShelf.of(store);
      await shelf.remove(card);
      expect(_ids(shelf), ['fees']);

      portal.become('student-2');
      expect(_ids(shelf), ['exams', 'card']);
      await _signOut(store, portal);
      expect(_ids(shelf), ['clubs']);
      await shelf.add(const TodayPin.page('events'));
      expect(_ids(shelf), ['clubs', 'events']);

      portal.become('student-1');
      expect(_ids(shelf), ['fees']);
      portal.become('student-2');
      expect(_ids(shelf), ['exams', 'card']);
    });
  });

  group('Whose pins', () {
    test('every account and a visitor have a shelf of their own', () async {
      final (store, portal) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      await shelf.arrange([
        shelf.courseOf(pinCourses.first),
        const TodayPin.page('fees'),
      ]);

      await _signOut(store, portal);
      expect(_ids(shelf), isNot(anyElement(startsWith('CSC'))));
      expect(shelf.isOwn, isFalse);
      await shelf.arrange(const [TodayPin.page('clubs')]);

      portal.become('student-2');
      expect(_ids(shelf), ['Results', 'Mail', 'Jammie', 'card']);

      await _signOut(store, portal);
      expect(_ids(shelf), ['clubs']);
    });

    test('are there again after signing in again', () async {
      final (store, portal) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      await shelf.arrange([
        const TodayPin.page('fees'),
        shelf.courseOf(pinCourses.first),
        const TodayPin.page('Mail'),
      ]);
      await _signOut(store, portal);

      portal.become('student-1');
      expect(_ids(shelf), ['fees', 'Mail']);
      expect(shelf.waitsForAmathuba, isTrue);
      // Changing the rest does not throw the course away, nor move it.
      await shelf.add(const TodayPin.page('exams'));

      await _connect('77');
      expect(_ids(shelf), ['fees', 'CSC2002S2026', 'Mail', 'exams']);
      expect(shelf.waitsForAmathuba, isFalse);
    });

    test('a course shows for its own Amathuba account only', () async {
      final (store, _) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      await shelf.arrange([
        shelf.courseOf(pinCourses.first),
        const TodayPin.page('Mail'),
      ]);
      await _connect('88');
      expect(_ids(shelf), ['Mail']);
      await _connect('77');
      expect(_ids(shelf), ['CSC2002S2026', 'Mail']);
    });

    test('a course pinned before the account was known is not lost', () async {
      final (store, _) = await pinsStore(connected: null);
      KnownCourses.instance.publish(pinCourses);
      final shelf = TodayShelf.of(store);
      await shelf.arrange([shelf.courseOf(pinCourses.first)]);
      expect(_ids(shelf), ['CSC2002S2026']);

      await _connect('77', courses: pinCourses);
      expect(_ids(shelf), ['CSC2002S2026']);

      // Somebody else without this course.
      await _connect('88', courses: [pinCourses[1]]);
      expect(_ids(shelf), isEmpty);
    });

    test('undo after somebody else signed in changes nothing', () async {
      final (store, portal) = await pinsStore();
      final shelf = TodayShelf.of(store);
      final undo = shelf.snapshot();
      await shelf.arrange(const [TodayPin.page('fees')]);
      portal.become('student-2');
      expect(await undo(), isFalse);
      expect(shelf.isOwn, isFalse);
      portal.become('student-1');
      expect(_ids(shelf), ['fees']);
    });

    test('signing out can delete them, and nobody else’s', () async {
      final (store, portal) = await pinsStore();
      final shelf = TodayShelf.of(store);
      Future<List<String>> found(String account) async => [
        for (final data in addedDataOf(store)) ...await data.find(account),
      ];
      expect(await found('student-1'), isNot(contains('pins on Home')));
      await shelf.arrange(const [TodayPin.page('fees')]);
      portal.become('student-2');
      await shelf.arrange(const [TodayPin.page('exams')]);
      expect(await found('student-1'), contains('pins on Home'));

      for (final data in addedDataOf(store)) {
        await data.delete('student-2');
      }
      expect(shelf.isOwn, isFalse);
      portal.become('student-1');
      expect(_ids(shelf), ['fees']);
    });
  });

  group('The old pins of the Hub', () {
    test('move over once, behind the courses, none lost or doubled', () async {
      final (store, _) = await pinsStore(
        courses: pinCourses,
        saved: {
          'hubPins': [
            'fees', 'societies', 'Mail', 'clubs', 'Amathuba', 'planner', //
            'exams', 'radio', 'careers',
          ],
        },
      );
      final shelf = TodayShelf.of(store);
      const moved = [
        'CSC2002S2026', 'MAM2000W2026', 'fees', 'clubs', 'Mail', //
        'Amathuba', 'planner', 'exams', 'radio', 'careers',
      ];
      expect(_ids(shelf), moved);
      expect(shelf.pins, hasLength(lessThanOrEqualTo(maxTodayPins)));
      // All of them lead somewhere.
      expect(_titles(store), hasLength(moved.length));

      await shelf.remove(const TodayPin.page('fees'));
      expect(_ids(await _again(store)), [...moved]..remove('fees'));

      // Asked for Ridge's choice, a student gets that and not the old Hub.
      await shelf.reset();
      expect(_ids(await _again(store)), [
        'CSC2002S2026', 'MAM2000W2026', 'Mail', 'Results', 'Jammie', //
        'card',
      ]);
      expect(store.preferences.getStringList('hubPins'), hasLength(9));
    });

    group('survive', () {
      const old = ['fees', 'radio', 'Mail'], now = [...old, 'card'];

      Future<(CampusStore, PinsPortal)> updated({String? account}) =>
          pinsStore(account: account, connected: null, saved: {'hubPins': old});

      test('starting the same version again and again', () async {
        final (store, _) = await updated(account: 'student-1');
        expect(_ids(TodayShelf.of(store)), now);
        for (var start = 0; start < 3; start++) {
          final shelf = await _again(store);
          expect(_ids(shelf), now);
          expect(shelf.isOwn, isFalse);
          shelf.dispose();
        }
        expect(store.preferences.getStringList('hubPins'), old);
      });

      test('Ridge closing before the first change is kept', () async {
        final (store, _) = await updated(account: 'student-1');
        final lost = TodayShelf(_FullPreferences(hub: old), store.personal);
        expect(await lost.add(const TodayPin.page('exams')), isFalse);
        // Nothing of it reached the phone, so the next start has the old ones.
        expect(_ids(await _again(store)), now);
        expect(store.preferences.getStringList('hubPins'), old);
      });

      test('signing out in the middle of the first change', () async {
        final (store, portal) = await updated(account: 'student-1');
        final shelf = TodayShelf.of(store);
        final saving = shelf.add(const TodayPin.page('exams'));
        final leaving = _signOut(store, portal);
        expect(await saving, isTrue);
        await leaving;
        // The visitor has the old ones that work without an account.
        expect(shelf.isOwn, isFalse);
        expect(_ids(shelf), ['radio']);
        await shelf.add(const TodayPin.page('events'));

        portal.become('student-1');
        expect(_ids(shelf), [...now, 'exams']);
        expect(store.preferences.getStringList('hubPins'), old);
      });

      test('the first start of the update without a session', () async {
        // The student is only known once UCT has answered.
        final (store, portal) = await updated();
        final shelf = TodayShelf.of(store);
        expect(_ids(shelf), ['radio']);
        portal.become('student-1');
        expect(_ids(shelf), now);
      });

      test('a damaged shelf of a student who had not changed it', () async {
        final (store, _) = await pinsStore(
          connected: null,
          saved: {
            'hubPins': old,
            TodayShelf.keyOf(PersonalCalendar.spaceOf('student-1')): '{"pi',
          },
        );
        expect(_ids(TodayShelf.of(store)), now);
      });
    });

    test('keep to what opens without an account for a visitor', () async {
      final (store, _) = await pinsStore(
        account: null,
        connected: null,
        saved: {
          'hubPins': ['Results', 'Mail', 'radio', 'Jammie'],
        },
      );
      expect(_ids(TodayShelf.of(store)), ['radio', 'Jammie']);
    });

    test('an empty one is no choice for Today', () async {
      final (store, _) = await pinsStore(saved: {'hubPins': <String>[]});
      expect(_ids(TodayShelf.of(store)).first, 'Results');
    });

    test('a service known by UCT’s number leads where it does now', () async {
      final (store, _) = await pinsStore(
        saved: {
          'hubPins': ['service:3601', 'service:900004', 'service:1'],
        },
      );
      store.content.features = [
        for (final (id, title) in [
          ('3601', 'UCT Radio'),
          ('900004', 'PG Events'),
        ])
          UctFeature.fromJson({
            'code': id,
            'desc': title,
            'menuRefCode': 'TILE',
            'action': 'https://example.test/$id',
          }),
      ];
      expect(_titles(store), ['UCT Radio', 'PG Events', 'Student card']);
      expect(hubService(store.content, 'service:1'), isNull);
      // Gone from UCT's list today, and not from the shelf.
      expect(_ids(TodayShelf.of(store)), contains('service:1'));
    });
  });

  group('A pin that leads nowhere', () {
    test('is not drawn and comes back by itself', () async {
      final (store, _) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      final route = store.routes.last, routes = store.routes;
      await shelf.arrange([
        shelf.courseOf(pinCourses[2]),
        TodayPin(PinKind.route, route.favoriteId, title: route.name),
        const TodayPin.page('service:12'),
        const TodayPin.page('Mail'),
      ]);
      expect(_titles(store), [
        'Introduction to Philosophy',
        'Obs Square',
        'Mail',
      ]);

      store.routes = [store.routes.first];
      KnownCourses.instance.publish(pinCourses.take(2).toList());
      expect(_titles(store), ['Mail']);

      store.routes = routes;
      KnownCourses.instance.publish(pinCourses);
      expect(_titles(store), hasLength(3));
    });

    test('keeps its place while the others are arranged', () async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      const mail = TodayPin.page('Mail'),
          gone = TodayPin.page('service:12'),
          fees = TodayPin.page('fees');
      await shelf.arrange(const [mail, gone, fees]);
      await shelf.arrange(const [fees, mail], away: const [gone]);
      expect(shelf.pins, const [fees, mail, gone]);
      await shelf.arrange(const [fees, mail]);
      expect(shelf.pins, const [fees, mail]);
    });

    test('a place waits for its list and goes with it', () async {
      final (store, _) = await pinsStore();
      final faces = PinFaces(store, _now);
      const library = TodayPin(PinKind.place, 'b1', title: 'Main Library');
      const stop = TodayPin(
        PinKind.place,
        'position:9',
        title: 'Jameson Steps',
      );
      expect(faces.of(library)?.title, 'Main Library');
      expect(faces.of(stop)?.title, 'Jameson Steps');

      store.buildings = [
        const Building(name: 'Menzies', campus: 'Upper Campus', grid: 'C4'),
      ];
      expect(PinFaces(store, _now).of(library), isNull);
    });
  });

  group('What was saved', () {
    Future<TodayShelf> shelfOf(String saved) async {
      final (store, _) = await pinsStore(
        saved: {TodayShelf.keyOf(PersonalCalendar.spaceOf('student-1')): saved},
      );
      return TodayShelf.of(store);
    }

    test('and is damaged is no shelf', () async {
      for (final saved in [
        '',
        '{',
        '[]',
        '7',
        '{"pins": 3}',
        '{"pins": [null, 4, {"kind": "page"}, {"kind": "course", "id": "1"}]}',
      ]) {
        final shelf = await shelfOf(saved);
        expect(shelf.isOwn, isFalse, reason: saved);
        expect(_ids(shelf), hasLength(4), reason: saved);
      }
    });

    test('keeps the good pins beside a damaged one', () async {
      final shelf = await shelfOf(
        '{"pins": [{"kind": "page", "id": "fees"}, 4, {"kind": "page"}, '
        '{"kind": "page", "id": "exams", "title": 5}]}',
      );
      expect(_ids(shelf), ['fees', 'exams', 'card']);
    });

    test('by a later version is kept and not shown', () async {
      const later = {'kind': 'club', 'id': 'chess', 'since': 2027};
      final shelf = await shelfOf(
        jsonEncode({
          'pins': [
            {'kind': 'page', 'id': 'fees'},
            later,
            {'kind': 'page', 'id': 'Mail'},
          ],
        }),
      );
      expect(_ids(shelf), ['fees', 'Mail', 'card']);
      await shelf.add(const TodayPin.page('exams'));
      final preferences = await SharedPreferences.getInstance();
      final kept = jsonDecode(
        preferences.getString(TodayShelf.keyOf(shelf.space))!,
      );
      expect((kept as Map)['pins'][1], later);
      expect(kept['pins'], hasLength(5));
    });

    test('a course opens by its name before Amathuba has answered', () async {
      final (store, _) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      await shelf.arrange([shelf.courseOf(pinCourses.first)]);
      final read = TodayPin.fromJson(jsonDecode(jsonEncode(shelf.pins.first)));
      expect(read, shelf.pins.first);
      expect(read!.course!.homeUrl, pinCourses.first.homeUrl);
      expect(read.course!.gradesEnabled, isTrue);
      expect(read.course!.year, 2026);
      expect(read.owner, '77');
    });
  });

  group('What is new behind a pin', () {
    PinFact? mail(CampusStore store) =>
        PinFaces(store, _now).of(const TodayPin.page('Mail'))!.fact;

    test('unread mail, when it is known and there is any', () async {
      final (store, portal) = await pinsStore();
      expect(mail(store), isNull);
      setUnread(portal, 0);
      expect(mail(store), isNull);
      setUnread(portal, 3);
      expect(mail(store)?.text, '3 unread');
      setUnread(portal, 240);
      expect(mail(store)?.text, '99+ unread');
      // Somebody else's mail is not known.
      portal.become('student-2');
      expect(mail(store), isNull);
    });

    test('is part of what a screen reader says', () async {
      final (store, portal) = await pinsStore();
      setUnread(portal, 3);
      expect(
        PinFaces(store, _now).of(const TodayPin.page('Mail'))!.spoken,
        'Mail, 3 unread',
      );
    });
  });

  group('Courses kept for the shelf', () {
    test('are there after Ridge was closed, for the same account', () async {
      await pinsStore(courses: pinCourses);
      await Future<void>.delayed(Duration.zero);
      final again = KnownCourses();
      await again.load();
      expect(again.all!.map((course) => course.id), [
        for (final course in pinCourses) course.id,
      ]);
      await _connect('88');
      await Future<void>.delayed(Duration.zero);
      expect(again.all, isNull);
      again.dispose();
    });

    test('are nobody’s after signing out', () async {
      await pinsStore(courses: pinCourses);
      await Future<void>.delayed(Duration.zero);
      await forgetAmathuba();
      expect(KnownCourses.instance.all, isNull);
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getKeys().where((key) => key.contains('courses')),
        isEmpty,
      );
    });
  });

  group('Rows', () {
    test('of tiles are full, and the first has the widest', () {
      expect(
        {for (var count = 0; count <= 5; count++) count: tileRows(count, 2)},
        {
          0: <int>[],
          1: [1],
          2: [2],
          3: [1, 2],
          4: [2, 2],
          5: [1, 2, 2],
        },
      );
      expect(tileRows(5, 4), [2, 3]);
      expect(tileRows(4, 3), [2, 2]);
    });

    test('of pages never leave one alone', () {
      expect(
        [for (var count = 1; count <= 10; count++) pageColumns(count, 4)],
        [
          1, 2, 3, 4, 3, 4, 4, 4, 3, 4, //
        ],
      );
      for (var most = 1; most <= 8; most++) {
        for (var count = 2; count <= maxTodayPins; count++) {
          final columns = pageColumns(count, most);
          expect(columns, lessThanOrEqualTo(most));
          expect(columns == 1 || count % columns != 1, isTrue);
        }
      }
    });

    test('hold every pin once at any width and text size', () {
      for (final width in [180.0, 244.0, 284.0, 308.0, 540.0, 720.0]) {
        for (final scale in [1.0, 1.3, 2.0]) {
          for (var count = 1; count <= maxTodayPins; count++) {
            for (var tiles = 0; tiles <= count; tiles++) {
              final plan = PinPlan(
                tiles: tiles,
                pages: count - tiles,
                width: width,
                scale: scale,
              );
              final layout = PinLayout(plan, [
                for (var i = 0; i < count; i++) 70.0 + i,
              ]);
              expect(layout.slots, hasLength(count));
              for (final (i, slot) in layout.slots.indexed) {
                expect(slot.left, greaterThanOrEqualTo(0));
                expect(slot.right, lessThanOrEqualTo(width + .01));
                expect(slot.width, greaterThanOrEqualTo(48));
                expect(slot.height, greaterThanOrEqualTo(70 + i));
                expect(slot.bottom, lessThanOrEqualTo(layout.height + .01));
                expect(layout.form(i) == PinForm.tile, i < tiles);
                expect(layout.slots.where((other) => other.overlaps(slot)), [
                  slot,
                ]);
                expect(layout.nearest(slot.center, from: i), i);
              }
              if (tiles > 0 && tiles < count) {
                final above = layout.slots[tiles - 1];
                final below = layout.slots[tiles];
                // More than between anything inside the two groups.
                expect(below.top - above.bottom, greaterThan(20));
                // A tile does not go among the pages, or a page among them.
                expect(layout.nearest(below.center, from: 0), lessThan(tiles));
                expect(
                  layout.nearest(above.center, from: tiles),
                  greaterThanOrEqualTo(tiles),
                );
              }
            }
          }
        }
      }
    });

    test('of a phone are two tiles over four pages', () {
      final plan = PinPlan(tiles: 2, pages: 4, width: 308, scale: 1);
      final layout = PinLayout(plan, [87, 69, 78, 78, 96, 78]);
      expect([for (final row in plan.rows) row.count], [2, 4]);
      expect(layout.slots[1].height, 87);
      // The second tile starts where the third page does.
      expect(layout.slots[1].left, layout.slots[4].left);
      expect(layout.height, 87 + 28 + 96);
    });
  });
}

/// What signing out of Ridge does to the pins.
Future<void> _signOut(CampusStore store, PinsPortal portal) async {
  portal.become(null);
  store.personal.signedOut();
  await forgetAmathuba();
}

/// Somebody connects Amathuba. [courses] is what it lists then.
Future<void> _connect(String account, {List<dynamic>? courses}) async {
  await AmathubaAccount.instance.ended();
  await (await SharedPreferences.getInstance()).setString(
    'amathuba.account.v1',
    account,
  );
  await AmathubaAccount.instance.load();
  await KnownCourses.instance.load();
  if (courses != null) KnownCourses.instance.publish(courses.cast());
}

/// A phone without space.
class _FullPreferences implements SharedPreferences {
  _FullPreferences({this.hub});

  final List<String>? hub;

  @override
  Object? get(String key) => null;

  @override
  String? getString(String key) => null;

  @override
  List<String>? getStringList(String key) => key == 'hubPins' ? hub : null;

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
