import 'dart:convert';
import 'dart:ui' show CheckedState;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/calendar_reminders.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart' show uctTime;
import 'package:ridge/data/schedule/schedule_calendar.dart';
import 'package:ridge/features/personal/personal_detail.dart';
import 'package:ridge/features/personal/personal_notice.dart';
import 'package:ridge/features/personal/personal_sheets.dart';
import 'package:ridge/features/personal/tasks_page.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/personal_fixture.dart';

void main() {
  setUpAll(loadGalleryFonts);

  Future<BuildContext> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 892) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: clockAt(personalNow),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
    return tester.element(find.byType(Scaffold).first);
  }

  Future<BuildContext> blank(WidgetTester tester) =>
      show(tester, const Scaffold(body: SizedBox.expand()));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder label(String text) => find.bySemanticsLabel(text);

  testWidgets('adding from an empty slot, and taking it back', (tester) async {
    final store = await personalStore();
    final context = await blank(tester);
    PersonalOccurrence? added;
    addPersonalItem(
      context,
      store,
      start: DateTime.utc(2026, 10, 22, 12),
      end: DateTime.utc(2026, 10, 22, 13),
    ).then((item) => added = item);
    await tester.pumpAndSettle();
    expect(find.text('Thursday 22 October'), findsOneWidget);
    expect(find.text('Nothing else is on then.'), findsOneWidget);

    // Without a name it asks for one instead of closing.
    await tap(tester, find.text('Add to Thursday'));
    expect(find.text('Give it a name first'), findsOneWidget);
    expect(store.personal.isEmpty, isTrue);

    await tester.enterText(find.byType(EditableText), 'Lunch with Sam');
    await tap(tester, find.text('Add to Thursday'));
    expect(find.text('Added tomorrow'), findsOneWidget);
    expect(added!.title, 'Lunch with Sam');
    expect((added!.entry.from, added!.entry.to), (720, 780));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.personal.isEmpty, isTrue);
  });

  testWidgets('a clash informs and does not stop', (tester) async {
    final store = await personalStore();
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 16));
    await tester.pumpAndSettle();
    expect(find.text('Overlaps CSC2042S lab, 14:00 to 17:00.'), findsOneWidget);
    await tap(tester, find.text('Work'));
    // A shift is a shift, also without a name.
    await tap(tester, find.text('Add to Thursday'));
    expect(store.personal.entries.single.title, 'Work shift');
  });

  testWidgets('says when classes could not be checked', (tester) async {
    final portal = PersonalPortal(student: 'student-1')..fails = true;
    final store = await personalStore(portal: portal);
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 16));
    await tester.pumpAndSettle();
    expect(find.textContaining('they may be missing here'), findsOneWidget);
    expect(find.text('Nothing else is on then.'), findsNothing);

    portal.fails = false;
    await tap(tester, find.text('Try again'));
    expect(find.textContaining('Overlaps CSC2042S lab'), findsOneWidget);
  });

  testWidgets('without a signal it says that classes are not checked', (
    tester,
  ) async {
    final portal = PersonalPortal()..startOffline('student-1');
    final store = await personalStore(portal: portal);
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 16));
    await tester.pumpAndSettle();
    expect(find.textContaining('they may be missing here'), findsOneWidget);
    expect(portal.requests, 0);
  });

  testWidgets('without a signal it checks the classes that were saved', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final portal = PersonalPortal(student: 'student-1');
    final store = await personalStore(portal: portal);
    // Only weeks around the real present are kept on the phone.
    final monday = ScheduleCalendar.weekOf(uctTime(DateTime.now()))
        .add(const Duration(days: 7));
    await store.classes.fetch(monday);
    await store.classes.open();
    portal.startOffline('student-1');

    final context = await blank(tester);
    addPersonalItem(
      context,
      store,
      start: monday.add(const Duration(days: 3, hours: 16)),
      // A page may show what was saved too, but only the store knows its age.
      events: (_) => const [],
    );
    await tester.pumpAndSettle();
    expect(find.text('Overlaps CSC2042S lab, 14:00 to 17:00.'), findsOneWidget);
    // Saved just now, so there is nothing to say about their age.
    expect(find.textContaining('last updated'), findsNothing);
    expect(portal.requests, 1);

    portal.expire();
    await tester.pumpAndSettle();
    expect(find.textContaining('Overlaps'), findsNothing);
    expect(
      find.text('Sign in again to see your classes here.'),
      findsOneWidget,
    );
  });

  testWidgets('says how old the classes are that a page already shows', (
    tester,
  ) async {
    final monday = ScheduleCalendar.weekOf(uctTime(DateTime.now()));
    final asked = DateTime.now().toUtc().subtract(const Duration(days: 3));
    FlutterSecureStorage.setMockInitialValues({
      'uct.timetable.v1': jsonEncode({
        'owner': 'student-1',
        'weeks': {
          monday.toIso8601String(): {
            'calendars': {
              'Tests': {
                'at': asked.toIso8601String(),
                'whole': true,
                'events': <Object>[],
              },
            },
            'missing': <String>[],
          },
        },
      }),
    });
    final portal = PersonalPortal(student: 'student-1');
    final store = await personalStore(portal: portal);
    await store.classes.open();
    final context = await blank(tester);
    addPersonalItem(
      context,
      store,
      start: monday.add(const Duration(days: 3, hours: 16)),
      events: (_) => const [],
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('classes here were last updated'),
      findsOneWidget,
    );
    expect(portal.requests, 0);
  });

  testWidgets('half a calendar does not make a free afternoon', (tester) async {
    final portal = PersonalPortal(student: 'student-1')..testsFail = true;
    final store = await personalStore(portal: portal);
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 18));
    await tester.pumpAndSettle();
    expect(find.text('Nothing else is on then.'), findsNothing);
    expect(find.textContaining('they may be missing here'), findsOneWidget);

    portal.testsFail = false;
    await tap(tester, find.text('Try again'));
    expect(find.text('Nothing else is on then.'), findsOneWidget);
  });

  testWidgets('uses what the page knows instead of asking UCT', (tester) async {
    final portal = PersonalPortal(student: 'student-1');
    final store = await personalStore(portal: portal);
    final context = await blank(tester);
    addPersonalItem(
      context,
      store,
      start: DateTime.utc(2026, 10, 22, 16),
      events: (day) => const [],
    );
    await tester.pumpAndSettle();
    expect(portal.requests, 0);
  });

  testWidgets('a visitor can add, and UCT is never asked', (tester) async {
    final portal = PersonalPortal();
    final store = await personalStore(portal: portal);
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 16));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Braai');
    await tap(tester, find.text('Add to Thursday'));
    expect(store.personal.entries.single.title, 'Braai');
    expect(portal.requests, 0);
  });

  testWidgets('repeating on more days', (tester) async {
    final store = await personalStore();
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 18));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Sport'));
    await tap(tester, find.text('Repeat every week'));
    await tap(tester, label('Tuesday'));
    expect(find.text('Every Tuesday and Thursday'), findsOneWidget);
    expect(find.textContaining('Until 7 January 2027'), findsOneWidget);
    await tap(tester, find.textContaining('Add all'));
    final entry = store.personal.entries.single;
    expect(entry.repeat!.weekdays, {2, 4});
    expect(entry.day, DateTime.utc(2026, 10, 22));
  });

  testWidgets('changing one day of a repeat', (tester) async {
    final store = await personalStore();
    await store.personal.saveEntry(workShift);
    final context = await blank(tester);
    openPersonalItem(context, store, 'shift@2026-10-28');
    await tester.pumpAndSettle();
    expect(find.text('Work shift, added by you'), findsOneWidget);
    await tap(tester, find.text('Change'));
    await tester.enterText(find.byType(EditableText).first, 'Stocktake');
    await tap(tester, find.text('Save changes'));
    await tap(tester, find.text('Only Wednesday 28 October'));
    expect(find.text('Changed'), findsOneWidget);
    expect(
      store.personal.on(DateTime.utc(2026, 10, 28)).single.title,
      'Stocktake',
    );
    expect(
      store.personal.on(DateTime.utc(2026, 10, 31)).single.title,
      'Shift at the bookshop',
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.personal.entries, hasLength(1));
  });

  testWidgets('deleting the rest of a repeat, and undoing it', (tester) async {
    final store = await personalStore();
    await store.personal.saveEntry(workShift);
    final context = await blank(tester);
    openPersonalItem(context, store, 'shift@2026-10-28');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('This day and all that follow'));
    expect(find.text('Deleted'), findsOneWidget);
    expect(find.byType(PersonalDetail), findsNothing);
    expect(store.personal.occurrence('shift@2026-10-28'), isNull);
    expect(store.personal.occurrence('shift@2026-10-24'), isNotNull);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.personal.occurrence('shift@2026-11-28'), isNotNull);
  });

  testWidgets('a panel follows an entry that got an id of its own', (
    tester,
  ) async {
    final store = await personalStore();
    await store.personal.saveEntry(workShift);
    await show(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: PersonalDetail(id: 'shift@2026-10-28', store: store),
        ),
      ),
    );
    await tap(tester, find.text('Change'));
    await tester.enterText(find.byType(EditableText).first, 'Stocktake');
    await tap(tester, find.text('Save changes'));
    await tap(tester, find.text('Only Wednesday 28 October'));
    expect(find.text('Stocktake'), findsOneWidget);
    expect(find.text('Changed for this day only'), findsOneWidget);
    await store.personal.removeOccurrence(
      workShift.nextOn(workShift.day)!,
      scope: PersonalScope.thisAndFollowing,
    );
    await tester.pumpAndSettle();
    expect(find.text('Change'), findsNothing);
  });

  testWidgets('the way there is offered only for a place on the map', (
    tester,
  ) async {
    final store = await personalStore();
    await store.personal.saveEntries([workShift, studyGroup]);
    final context = await blank(tester);
    openPersonalItem(context, store, 'shift@2026-10-21');
    await tester.pumpAndSettle();
    expect(find.text('Main Road, Rondebosch'), findsOneWidget);
    expect(find.text('Find the venue'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    openPersonalItem(context, store, 'group@2026-10-22');
    await tester.pumpAndSettle();
    expect(find.text('Find the venue'), findsOneWidget);
  });

  testWidgets('a campus place is kept with its id, any other as typed', (
    tester,
  ) async {
    final store = await personalStore();
    final context = await blank(tester);
    addPersonalItem(
      context,
      store,
      title: 'Meet',
      start: DateTime.utc(2026, 10, 24, 12),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Add a place'));
    await tester.enterText(find.byType(EditableText).last, 'jagg');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Jagger Library'));
    expect(find.text('Where is it?'), findsNothing);
    await tap(tester, find.text('Add to Saturday'));
    final campus = store.personal.entries.single;
    expect((campus.place, campus.placeId), ('Jagger Library', 'jagger'));

    editPersonalEntry(
      context,
      store,
      campus.nextOn(DateTime.utc(2026, 10, 24))!,
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Jagger Library'));
    await tester.enterText(find.byType(EditableText).last, 'Sam’s place');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Use “Sam’s place”'));
    await tap(tester, find.text('Save changes'));
    final typed = store.personal.entries.single;
    expect((typed.place, typed.placeId), ('Sam’s place', null));
  });

  testWidgets('an accidental close loses nothing', (tester) async {
    final store = await personalStore();
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 24, 12));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Half written');
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Not added'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Half written'), findsOneWidget);
    await tap(tester, find.text('Add to Saturday'));
    expect(store.personal.entries.single.title, 'Half written');
  });

  testWidgets('a phone that refuses notifications is mentioned', (
    tester,
  ) async {
    final store = await personalStore();
    NotificationPermission.instance = FakePermission(false);
    final context = await blank(tester);
    addPersonalItem(
      context,
      store,
      title: 'Call',
      start: DateTime.utc(2026, 10, 24, 12),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Add a reminder'));
    await tap(tester, find.text('30 min before'));
    expect(
      find.textContaining('Notifications for Ridge are off'),
      findsOneWidget,
    );
    await tap(tester, find.text('Add to Saturday'));
    expect(store.personal.entries.single.remind, 30);
  });

  testWidgets('an event that turns out to be a task keeps its name', (
    tester,
  ) async {
    final store = await personalStore();
    final context = await blank(tester);
    addPersonalItem(context, store, start: DateTime.utc(2026, 10, 24, 12));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Buy a lab coat');
    await tap(tester, find.text('Task'));
    expect(find.text('Buy a lab coat'), findsOneWidget);
    await tap(tester, find.text('Add task'));
    final added = store.personal.tasks.single;
    expect(added.title, 'Buy a lab coat');
    expect(added.dueDay, DateTime.utc(2026, 10, 24));
  });

  testWidgets('something that was deleted says so', (tester) async {
    final store = await personalStore();
    final context = await blank(tester);
    openPersonalItem(context, store, 'gone@2026-10-21');
    await tester.pump();
    expect(find.text('That is no longer in your calendar'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  group('the task page', () {
    Future<CampusStore> open(WidgetTester tester) async {
      final store = await personalStore();
      await addTasks(store);
      publishCoursework();
      await show(tester, TasksPage(store: store));
      return store;
    }

    testWidgets('ticks with a way back', (tester) async {
      final store = await open(tester);
      await tester.tap(label('Return the calculator to the lab, done'));
      await tester.pump(const Duration(milliseconds: 300));
      // It stays in place for a moment.
      expect(find.text('Return the calculator to the lab'), findsOneWidget);
      expect(store.personal.task('late')!.isDone, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Return the calculator to the lab'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(store.personal.task('late')!.isDone, isFalse);
      expect(find.text('Return the calculator to the lab'), findsOneWidget);
    });

    testWidgets('coursework has nothing to tick', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(find.text('Quiz 5'), findsOneWidget);
      final node = tester.getSemantics(find.text('Quiz 5'));
      expect(node.label, contains('Opens Amathuba'));
      expect(node.flagsCollection.isChecked, CheckedState.none);
      expect(label('Quiz 5, done'), findsNothing);
      semantics.dispose();
    });

    testWidgets('writes one task after another', (tester) async {
      final store = await personalStore(student: null);
      await show(tester, TasksPage(store: store));
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tomorrow'));
      for (final title in ['Wash up', 'Phone home']) {
        await tester.enterText(find.byType(EditableText), title);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }
      expect(store.personal.tasks.map((task) => task.title), [
        'Wash up',
        'Phone home',
      ]);
      expect(store.personal.tasks.map((task) => task.dueDay).toSet(), {
        DateTime.utc(2026, 10, 22),
      });
    });

    testWidgets('deletes from the sheet, with a way back', (tester) async {
      final store = await open(tester);
      await tester.tap(find.text('Read chapter 7 before the lab'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete task'));
      await tester.pumpAndSettle();
      expect(store.personal.task('read'), isNull);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(store.personal.task('read'), isNotNull);
    });
  });

  testWidgets('a visitor’s things come along when asked', (tester) async {
    final portal = PersonalPortal();
    final store = await personalStore(portal: portal);
    await store.personal.saveEntry(workShift);
    await show(tester, Scaffold(body: PersonalNotice(store)));
    expect(find.textContaining('before you signed in'), findsNothing);
    portal.signIn('student-1');
    await tester.pumpAndSettle();
    expect(find.text('You added this before you signed in'), findsOneWidget);
    await tester.tap(find.text('Bring it along'));
    await tester.pumpAndSettle();
    expect(store.personal.entries.single.title, 'Shift at the bookshop');
    expect(find.textContaining('before you signed in'), findsNothing);
  });

  testWidgets('a damaged calendar is reported', (tester) async {
    final store = await personalStore(
      student: null,
      saved: {'personal.v1.visitor': 'nonsense'},
    );
    await show(tester, Scaffold(body: PersonalNotice(store)));
    expect(find.text('Your entries and tasks won’t open'), findsOneWidget);
    await tester.tap(find.byTooltip('Close message'));
    await tester.pumpAndSettle();
    expect(find.text('Your entries and tasks won’t open'), findsNothing);
  });
}
