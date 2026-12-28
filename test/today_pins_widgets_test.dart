import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/core/home_widgets/coursework_feed.dart';
import 'package:ridge/data/amathuba/amathuba_learning.dart';
import 'package:ridge/features/amathuba/courses/amathuba_course_page.dart';
import 'package:ridge/features/amathuba/forget_amathuba.dart';
import 'package:ridge/features/amathuba/known_courses.dart';
import 'package:ridge/features/campus_info/library_hours_page.dart';
import 'package:ridge/features/today/pins/pin_board.dart';
import 'package:ridge/features/today/pins/pin_button.dart';
import 'package:ridge/features/today/pins/today_pins.dart';
import 'package:ridge/features/today/pins/today_shelf.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/pins_fixtures.dart';

final _now = DateTime.utc(2026, 10, 20, 10, 18);

const _mail = TodayPin.page('Mail');

final _ten = [
  for (final id in [
    'Mail', 'Results', 'Jammie', 'library', 'fees', 'exams', //
    'clubs', 'card', 'news', 'tasks',
  ])
    TodayPin.page(id),
];

Future<void> _pump(
  WidgetTester tester,
  CampusStore store, {
  Size size = const Size(384, 832),
  double text = 1,
  bool front = true,
  ValueChanged<int>? onNavigate,
  Widget? child,
}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final clock = CampusClock()..value = _now;
  addTearDown(clock.dispose);
  await tester.pumpWidget(
    ClockScope(
      clock: clock,
      child: MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: TickerMode(
            enabled: front,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: child ?? TodayPins(store: store, onNavigate: onNavigate),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// What stands on the board, in order.
List<String> _shown(WidgetTester tester) => [
  for (final face in tester.widget<PinBoard>(find.byType(PinBoard).last).faces)
    face.pin.id,
];

/// A name on the board that was drawn last.
Finder _name(String name) =>
    find.descendant(of: find.byType(PinBoard).last, matching: find.text(name));

/// The picture above [name].
Offset _pin(WidgetTester tester, String name) =>
    tester.getTopLeft(_name(name)) + const Offset(10, -26);

Future<void> _edit(WidgetTester tester) async {
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
}

/// The place of what is called [name] on the board.
Rect _place(WidgetTester tester, String name) => tester.getRect(
  find.ancestor(of: _name(name), matching: find.byType(RidgePress)).first,
);

/// The lines [name] is set in.
List<String> _lines(WidgetTester tester, String name) {
  final text = tester.renderObject<RenderParagraph>(
    find.descendant(of: _name(name), matching: find.byType(RichText)),
  );
  final lines = <double, String>{};
  for (final word in RegExp(r'\S+').allMatches(name)) {
    final box = text.getBoxesForSelection(
      TextSelection(baseOffset: word.start, extentOffset: word.end),
    );
    lines.update(
      box.first.top,
      (line) => '$line ${word[0]}',
      ifAbsent: () => word[0]!,
    );
  }
  return lines.values.toList();
}

/// No name on the board is cut.
void _expectWhole(WidgetTester tester) {
  final texts = find.descendant(
    of: find.byType(PinBoard).last,
    matching: find.byType(RichText),
  );
  for (final element in texts.evaluate()) {
    final text = element.widget as RichText;
    final painter = TextPainter(
      text: text.text,
      textDirection: TextDirection.ltr,
      textScaler: text.textScaler,
      maxLines: text.maxLines,
    )..layout(maxWidth: (element.renderObject! as RenderBox).size.width + .5);
    expect(painter.didExceedMaxLines, isFalse, reason: '${text.text}');
    painter.dispose();
  }
}

void main() {
  // Real letters: the test's own are twice as wide.
  setUpAll(loadGalleryFonts);

  testWidgets('a tap opens what is behind the pin', (tester) async {
    final (store, _) = await pinsStore(account: null, connected: null);
    await _pump(tester, store);
    expect(_shown(tester), [
      'Jammie',
      'library-hours',
      'academic-dates',
      'clubs',
    ]);
    await tester.tap(find.text('Library hours'));
    // The page keeps loading here, so it never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LibraryHoursPage), findsOneWidget);
  });

  testWidgets('a course without a connection leads to Amathuba’s tab', (
    tester,
  ) async {
    final (store, _) = await pinsStore(courses: pinCourses);
    int? tab;
    await _pump(tester, store, onNavigate: (index) => tab = index);
    await tester.tap(find.text('Computer Science 2B'));
    await tester.pumpAndSettle();
    expect(tab, 4);
  });

  testWidgets('says what is new, and nothing about what it does not know', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final (store, portal) = await pinsStore(courses: pinCourses);
    await _pump(tester, store);
    expect(find.textContaining('unread'), findsNothing);
    expect(find.bySemanticsLabel('Mail'), findsOneWidget);

    setUnread(portal, 3);
    CourseworkFeed.instance.publish([
      pinWork('Assignment 3', 'CSC2002S2026', '2026-10-20T21:59:00Z'),
      pinWork('Essay', 'MAM2000W2026', '2026-11-20T21:59:00Z'),
    ], _now);
    await tester.pumpAndSettle();
    // On the icon, so that the row stays even.
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Due today'), findsOneWidget);
    expect(find.textContaining('Due '), findsOneWidget);
    expect(find.bySemanticsLabel('Mail, 3 unread'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Computer Science 2B, CSC2002S, Due today'),
      findsOneWidget,
    );

    setUnread(portal, 120);
    await tester.pumpAndSettle();
    expect(find.text('99+'), findsOneWidget);
    expect(find.bySemanticsLabel('Mail, 99+ unread'), findsOneWidget);

    setUnread(portal, 0);
    await tester.pumpAndSettle();
    expect(find.text('0'), findsNothing);
    expect(find.bySemanticsLabel('Mail'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('nothing is asked for because of a pin', (tester) async {
    final asked = <Uri>[];
    final (store, _) = await pinsStore(
      courses: pinCourses,
      onRequest: asked.add,
    );
    await _pump(tester, store);
    await _edit(tester);
    await tester.enterText(find.byType(EditableText), 'jammie');
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
  });

  testWidgets('Ridge’s choice does not move under a finger', (tester) async {
    final (store, portal) = await pinsStore();
    await _pump(tester, store);
    expect(_shown(tester).first, 'Results');

    // Right after opening, courses may still arrive.
    KnownCourses.instance.publish([pinCourses[1]]);
    await tester.pumpAndSettle();
    expect(_shown(tester).first, 'MAM2000W2026');

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4100)),
    );
    KnownCourses.instance.publish(pinCourses);
    await tester.pumpAndSettle();
    expect(_shown(tester).first, 'MAM2000W2026');

    // The next time Today is opened.
    await _pump(tester, store, front: false);
    await _pump(tester, store);
    expect(_shown(tester).first, 'CSC2002S2026');

    // What is no longer the student's goes at once.
    portal.become(null);
    store.personal.signedOut();
    await forgetAmathuba();
    await tester.pumpAndSettle();
    expect(_shown(tester), isNot(contains('CSC2002S2026')));
  });

  testWidgets('courses are tiles over an even row of pages', (tester) async {
    final handle = tester.ensureSemantics();
    final courses = [
      pinCourse('CSC2002S', 'Computer Science 2002'),
      pinCourse('CSC2042S', 'AI: Machine Learning'),
      pinCourse('PHI1024F', 'Introduction to Philosophy'),
    ];
    final (store, _) = await pinsStore(courses: courses);
    final shelf = TodayShelf.of(store);
    await shelf.arrange([
      _mail,
      shelf.courseOf(courses[0]),
      for (final id in ['Results', 'Jammie', 'library']) TodayPin.page(id),
    ]);
    await _pump(tester, store);
    expect(
      tester.getSemantics(find.text('Your pins')),
      isSemantics(label: 'Your pins', isHeader: true),
    );

    // One course has the whole width.
    final card = tester.getRect(find.byType(TodayPins));
    var tile = _place(tester, 'Computer Science 2002');
    expect(tile.left - card.left, greaterThanOrEqualTo(PinBoard.inset));
    expect(card.right - tile.right, tile.left - card.left);
    expect(_lines(tester, 'Computer Science 2002'), hasLength(1));

    // Two share it, and no "2002" is left alone.
    await shelf.add(shelf.courseOf(courses[1]));
    await tester.pumpAndSettle();
    expect(_shown(tester), [
      'CSC2002S2026', 'CSC2042S2026', //
      'Mail', 'Results', 'Jammie', 'library',
    ]);
    tile = _place(tester, 'Computer Science 2002');
    final second = _place(tester, 'AI: Machine Learning');
    expect(second.size, tile.size);
    expect(second.left - tile.right, 12);
    expect(_lines(tester, 'Computer Science 2002'), [
      'Computer',
      'Science 2002',
    ]);
    final pages = [
      for (final name in ['Mail', 'Results', 'Jammie', 'Library'])
        _place(tester, name),
    ];
    expect({for (final page in pages) page.top}, hasLength(1));
    expect({for (final page in pages) page.width}, hasLength(1));
    expect(pages.first.top - tile.bottom, 28);
    expect(
      tester.getRect(find.byType(TodayPins)).bottom - pages.first.bottom,
      greaterThanOrEqualTo(16),
    );

    // Of three, the first is as wide as the two under it.
    await shelf.add(shelf.courseOf(courses[2]));
    await tester.pumpAndSettle();
    tile = _place(tester, 'Computer Science 2002');
    expect(tile.left, _place(tester, 'AI: Machine Learning').left);
    expect(tile.right, _place(tester, 'Introduction to Philosophy').right);
    handle.dispose();
  });

  testWidgets('an empty shelf takes no room', (tester) async {
    final (store, _) = await pinsStore();
    await TodayShelf.of(store).arrange(const []);
    await _pump(tester, store);
    expect(tester.getSize(find.byType(TodayPins)).height, 0);
  });

  group('Editing', () {
    testWidgets('removes, undoes and goes back to Ridge’s choice', (
      tester,
    ) async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      await _pump(tester, store);
      await _edit(tester);
      // Always there, and only of use once something has changed.
      RidgeButton reset() =>
          tester.widget<RidgeButton>(find.widgetWithText(RidgeButton, 'Reset'));
      expect(reset().onPressed, isNull);

      await tester.tap(find.bySemanticsLabel('Remove Mail'));
      await tester.pumpAndSettle();
      expect(shelf.contains(_mail), isFalse);
      expect(find.text('Mail removed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(shelf.contains(_mail), isTrue);
      expect(shelf.isOwn, isFalse);

      await tester.tap(find.bySemanticsLabel('Remove Jammie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(_shown(tester), ['Results', 'Mail', 'Jammie', 'card']);
      expect(shelf.isOwn, isFalse);
      expect(reset().onPressed, isNull);

      // A tap by mistake costs nobody their pins.
      expect(find.text('Pins reset'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(_shown(tester), ['Results', 'Mail', 'card']);
      expect(shelf.isOwn, isTrue);
    });

    testWidgets('adds from the list, and finds what is not in it', (
      tester,
    ) async {
      final (store, _) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      await _pump(tester, store);
      await _edit(tester);
      expect(find.text('Your courses'), findsOneWidget);
      await tester.tap(find.text('Introduction to Philosophy'));
      await tester.pumpAndSettle();
      expect(shelf.pins.last.id, 'PHI1024F2026');

      await tester.enterText(find.byType(EditableText), 'obs');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Obs Square'));
      await tester.pumpAndSettle();
      expect(shelf.pins.last.kind, PinKind.route);

      // Once more takes it away again.
      await tester.tap(find.text('Obs Square').last);
      await tester.pumpAndSettle();
      expect(shelf.pins.last.id, 'PHI1024F2026');

      await tester.enterText(find.byType(EditableText), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('Nothing by that name'), findsOneWidget);
    });

    testWidgets('stops at ten', (tester) async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      await shelf.arrange(_ten);
      await _pump(tester, store);
      await _edit(tester);
      expect(
        find.text('Home is full. Remove a pin to add another.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(EditableText), 'focus');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Focus timer'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(shelf.pins, _ten);
    });

    testWidgets('moves a pin by dragging it', (tester) async {
      final (store, _) = await pinsStore();
      await _pump(tester, store);
      await _edit(tester);
      final from = _pin(tester, 'Student card'), to = _pin(tester, 'Results');
      final drag = await tester.startGesture(from);
      for (var step = 1; step <= 6; step++) {
        await tester.pump(const Duration(milliseconds: 60));
        await drag.moveTo(Offset.lerp(from, to, step / 6)!);
      }
      await tester.pump(const Duration(milliseconds: 400));
      // Nothing is saved while it is in the air.
      expect(TodayShelf.of(store).isOwn, isFalse);
      await drag.up();
      await tester.pumpAndSettle();
      expect(_shown(tester), ['card', 'Results', 'Mail', 'Jammie']);
      expect(TodayShelf.of(store).pins.first.id, 'card');
    });

    testWidgets('keeps courses among courses and pages among pages', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final (store, _) = await pinsStore(courses: pinCourses);
      await _pump(tester, store);
      await _edit(tester);
      const before = [
        'CSC2002S2026', 'MAM2000W2026', //
        'Mail', 'Results', 'Jammie', 'card',
      ];
      expect(_shown(tester), before);

      Future<void> drag(Offset from, Offset to) async {
        final finger = await tester.startGesture(from);
        for (var step = 1; step <= 6; step++) {
          await tester.pump(const Duration(milliseconds: 60));
          await finger.moveTo(Offset.lerp(from, to, step / 6)!);
        }
        await finger.up();
        await tester.pumpAndSettle();
      }

      final first = _place(tester, 'Computer Science 2B').center;
      final second = _place(tester, 'Mathematics 2').center;
      final mail = _place(tester, 'Mail').center;
      await drag(mail, first);
      expect(_shown(tester), before);
      await drag(first, second);
      expect(_shown(tester).take(3), ['MAM2000W2026', 'CSC2002S2026', 'Mail']);

      // The last course and the first page are not neighbours.
      final course = tester.getSemantics(
        find.bySemanticsLabel('Computer Science 2B, pin 2 of 6'),
      );
      expect(
        course,
        isSemantics(
          customActions: const [
            CustomSemanticsAction(label: 'Move left'),
            CustomSemanticsAction(label: 'Remove'),
          ],
        ),
      );
      await tester.tapAt(_place(tester, 'Mail').center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move left'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(_shown(tester)[2], 'Mail');
      await tester.tap(find.text('Move right'));
      await tester.pumpAndSettle();
      expect(_shown(tester)[3], 'Mail');
      handle.dispose();
    });

    testWidgets('moves a pin without dragging', (tester) async {
      final handle = tester.ensureSemantics();
      final (store, _) = await pinsStore();
      await _pump(tester, store);
      await _edit(tester);

      // Buttons.
      await tester.tapAt(_pin(tester, 'Mail'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move right'));
      await tester.pumpAndSettle();
      expect(_shown(tester), ['Results', 'Jammie', 'Mail', 'card']);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Move right'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(_shown(tester).last, 'Mail');
      }
      await tester.tap(find.text('Move left'));
      await tester.pumpAndSettle();
      expect(_shown(tester), ['Results', 'Jammie', 'Mail', 'card']);

      // Keyboard.
      Focus.of(tester.element(_name('Jammie'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_shown(tester).first, 'Jammie');
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(_shown(tester), ['Results', 'Mail', 'card']);

      // Screen reader.
      const right = CustomSemanticsAction(label: 'Move right');
      final results = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Course results, pin 1 of 3')),
      );
      expect(
        results,
        isSemantics(
          customActions: const [
            right,
            CustomSemanticsAction(label: 'Remove'),
          ],
        ),
      );
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.customAction,
          viewId: tester.view.viewId,
          nodeId: results.id,
          arguments: CustomSemanticsAction.getIdentifier(right),
        ),
      );
      await tester.pumpAndSettle();
      expect(_shown(tester), ['Mail', 'Results', 'card']);
      handle.dispose();
    });

    testWidgets('says up and down where pins stand below each other', (
      tester,
    ) async {
      final (store, _) = await pinsStore();
      await _pump(tester, store, size: const Size(320, 900), text: 2);
      await _edit(tester);
      await tester.ensureVisible(_name('Mail'));
      await tester.pumpAndSettle();
      await tester.tap(_name('Mail'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Move up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move up'));
      await tester.pumpAndSettle();
      expect(_shown(tester).first, 'Mail');
      expect(find.text('Move left'), findsNothing);
    });

    testWidgets('tells about pins that lead nowhere, and can remove them', (
      tester,
    ) async {
      final (store, _) = await pinsStore();
      final shelf = TodayShelf.of(store);
      await shelf.arrange(const [
        _mail,
        TodayPin.page('service:12', title: 'Old service'),
      ]);
      await _pump(tester, store);
      expect(_shown(tester), ['Mail']);
      await _edit(tester);
      expect(
        find.textContaining('Ridge can’t find Old service right now.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove pin'));
      await tester.pumpAndSettle();
      expect(shelf.pins, const [_mail]);
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('follows whoever signs in meanwhile', (tester) async {
      final (store, portal) = await pinsStore(courses: pinCourses);
      await _pump(tester, store);
      await _edit(tester);
      expect(_shown(tester).first, 'CSC2002S2026');
      portal.become(null);
      store.personal.signedOut();
      await forgetAmathuba();
      await tester.pumpAndSettle();
      expect(_shown(tester).first, 'Jammie');
      expect(find.text('Your courses'), findsNothing);
    });
  });

  group('On every size', () {
    for (final (name, size) in const [
      ('320 px', Size(320, 640)),
      ('360 px', Size(360, 780)),
      ('on its side', Size(780, 360)),
      ('a tablet', Size(1280, 800)),
    ]) {
      for (final text in [1.0, 1.3, 2.0]) {
        testWidgets('$name with text at $text', (tester) async {
          final handle = tester.ensureSemantics();
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              FakeAccessibilityFeatures(disableAnimations: text == 2);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          final (store, portal) = await pinsStore(courses: pinCourses);
          setUnread(portal, 120);
          final shelf = TodayShelf.of(store);
          await shelf.arrange([
            for (final course in pinCourses.take(4)) shelf.courseOf(course),
            for (final id in [
              'Mail', 'campus-protection', 'wellness-gym', 'booking', //
              'academic-dates', 'Results',
            ])
              TodayPin.page(id),
          ]);
          await _pump(tester, store, size: size, text: text);
          expect(tester.takeException(), isNull);
          expect(_shown(tester), hasLength(10));
          _expectWhole(tester);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          await _edit(tester);
          expect(tester.takeException(), isNull);
          _expectWhole(tester);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          handle.dispose();
        });
      }
    }
  });

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('Ridge’s choice is readable at $width px', (tester) async {
      for (final courses in [<AmathubaCourse>[], pinCourses]) {
        for (final text in [1.0, 1.3, 1.5, 2.0]) {
          final (store, _) = await pinsStore(courses: courses);
          await _pump(tester, store, size: Size(width, 900), text: text);
          _expectWhole(tester);
          expect(_shown(tester).last, 'card');
          // On one line or on two, but never "Stude-nt".
          expect(
            _lines(tester, 'Student card').join(' '),
            'Student card',
            reason: '$text',
          );
          final name = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: _name('Student card'),
              matching: find.byType(RichText),
            ),
          );
          for (final (start, end) in [(0, 7), (8, 12)]) {
            expect(
              name.getBoxesForSelection(
                TextSelection(baseOffset: start, extentOffset: end),
              ),
              hasLength(1),
              reason: '$text',
            );
          }
        }
      }
    });
  }

  group('Pin to Home', () {
    Future<void> button(
      WidgetTester tester,
      CampusStore store,
      AmathubaCourse course,
    ) => _pump(
      tester,
      store,
      child: PinCourseToToday(store: store, course: course),
    );

    testWidgets('puts a course on Home, and the way back', (tester) async {
      final (store, _) = await pinsStore(courses: pinCourses);
      final shelf = TodayShelf.of(store);
      final pin = shelf.courseOf(pinCourses[2]);
      await button(tester, store, pinCourses[2]);
      await tester.tap(find.text('Pin to Home'));
      await tester.pumpAndSettle();
      expect(shelf.contains(pin), isTrue);
      expect(find.text('Pinned to Home'), findsOneWidget);
      expect(find.text('On Home'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(shelf.contains(pin), isFalse);
      expect(find.text('Pin to Home'), findsOneWidget);
    });

    testWidgets('says that Ridge put it there already', (tester) async {
      final handle = tester.ensureSemantics();
      final (store, _) = await pinsStore(courses: pinCourses);
      await button(tester, store, pinCourses.first);
      expect(find.text('On Home'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove from Home'), findsOneWidget);
      await tester.tap(find.text('On Home'));
      await tester.pumpAndSettle();
      expect(find.text('Removed from Home'), findsOneWidget);
      expect(TodayShelf.of(store).pins.first.id, 'MAM2000W2026');
      handle.dispose();
    });

    testWidgets('leads to the pins when every place is taken', (tester) async {
      final (store, _) = await pinsStore(courses: pinCourses);
      await TodayShelf.of(store).arrange(_ten);
      await button(tester, store, pinCourses.first);
      await tester.tap(find.text('Pin to Home'));
      await tester.pumpAndSettle();
      expect(TodayShelf.of(store).pins, _ten);
      await tester.tap(find.text('Edit pins'));
      await tester.pumpAndSettle();
      expect(
        find.text('Home is full. Remove a pin to add another.'),
        findsOneWidget,
      );
    });

    testWidgets('has room on the course page of a small phone', (tester) async {
      final (store, _) = await pinsStore(courses: pinCourses);
      tester.view
        ..physicalSize = const Size(320, 640) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: AmathubaCoursePage(course: pinCourses[3], store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Pin to Home'));
      await tester.pumpAndSettle();
      expect(TodayShelf.of(store).pins.last.id, 'ACC2012W2026');
      // Amathuba's own pin is another matter.
      expect(find.text('Pinned to the top.'), findsNothing);
    });
  });
}
