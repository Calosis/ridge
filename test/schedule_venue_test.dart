import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/schedule/schedule_event_sheet.dart';
import 'package:ridge/features/schedule/venue_sheet.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart' show loadGalleryFonts;
import 'support/personal_fixture.dart';

void main() {
  setUpAll(loadGalleryFonts);

  late CampusStore store;

  /// Wednesday 21 October 2026. UCT gives no venue for the lecture at 9:00.
  final lecture = lesson(
    'CSC2002S',
    'LEC',
    DateTime.utc(2026, 10, 21, 9),
    DateTime.utc(2026, 10, 21, 9, 45),
    venue: '',
  );

  /// Opens the sheet of [event] in an app of its own.
  Future<void> open(
    WidgetTester tester,
    StudentEvent event, {
    bool fresh = true,
  }) async {
    if (fresh) {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({});
      store = await personalStore(now: () => campusInstant(personalNow));
      // The weeks the student has looked at, with this lecture twice in each.
      await store.classes.fetch(DateTime.utc(2026, 10, 19), weeks: 2);
      await store.classes.open();
    }
    final clock = CampusClock()..value = personalNow;
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => ClockScope(clock: clock, child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showEventDetail(context, event, store: store),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Finder button(String label) =>
      find.descendant(of: find.byType(RidgeButton), matching: find.text(label));

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(EditableText), text);
    await tester.pumpAndSettle();
  }

  testWidgets('a venue is added for every week, and taken back', (
    tester,
  ) async {
    await open(tester, lecture);
    expect(find.text('No venue listed'), findsOneWidget);
    expect(button('Find the venue'), findsNothing);
    await tap(tester, find.text('Add venue'));

    expect(find.text('CSC2002S lecture, Wednesday 09:00'), findsOneWidget);
    await type(tester, ' LT  2 ');
    await tap(tester, button('Add venue'));

    final saved = store.personal.venues.values.single;
    expect(saved.name, 'LT 2');
    expect(saved.day, isNull);
    expect(saved.slots, {(weekday: DateTime.wednesday, minute: 9 * 60)});
    expect(find.byType(RidgeSheet), findsNothing);
    await tap(tester, find.text('Undo'));
    expect(store.personal.venues, isEmpty);
  });

  testWidgets('or only for one day, or for all lectures', (tester) async {
    await open(tester, lecture);
    await tap(tester, find.text('Add venue'));
    // They are on Wednesday and Thursday, and UCT gives neither a venue.
    expect(find.text('Wednesday and Thursday'), findsNothing);
    await type(tester, 'LT 2');
    await tap(tester, find.text('Only this one'));
    await tap(tester, button('Add venue'));
    expect(store.personal.venues.values.single.day, DateTime.utc(2026, 10, 21));
  });

  testWidgets('UCT’s venue link has the arrow only when it leaves Ridge', (
    tester,
  ) async {
    for (final (link, icon) in [
      (
        'https://www.google.com/maps/search/?api=1&query=0,0',
        PhosphorIconsRegular.arrowUpRight,
      ),
      ('https://www.uct.ac.za/map', PhosphorIconsRegular.globeSimple),
      ('https://www.uct.ac.za/files/map.pdf', PhosphorIconsRegular.fileText),
    ]) {
      await open(
        tester,
        StudentEvent.fromJson({
          'description1': 'CSC2002S',
          'courseCode': 'CSC2002S',
          'locationDescription': 'Snape Building',
          'locationURL': link,
          'start': '2026-10-21T09:00:00+02:00',
          'end': '2026-10-21T09:45:00+02:00',
        }, calendar: 'Timetable'),
      );
      final button = tester.widget<RidgeButton>(
        find.widgetWithText(RidgeButton, 'Open UCT’s venue page'),
      );
      expect(button.icon, icon, reason: link);
    }
  });

  testWidgets('places are suggested, those of the student first', (
    tester,
  ) async {
    await open(tester, lecture);
    await tap(tester, find.text('Add venue'));
    // From the other classes.
    expect(find.text('Menzies 10'), findsOneWidget);
    await type(tester, 'snape');
    expect(find.text('Menzies 10'), findsNothing);
    await tap(tester, find.text('Snape Building'));
    // Nothing is left to suggest, and the student can still add to it.
    expect(find.text('Snape Building'), findsOneWidget);
    await tap(tester, button('Add venue'));
    expect(store.personal.venues.values.single.name, 'Snape Building');
  });

  testWidgets('it is marked as the student’s, changed and removed', (
    tester,
  ) async {
    await open(tester, lecture);
    await store.personal.placeClass(
      ClassVenue.forClass(
        ClassKey.of(lecture)!,
        id: 'venue',
        name: 'Leslie Social 2A',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('You added this'), findsOneWidget);
    expect(find.text('Add venue'), findsNothing);

    await tap(tester, find.text('Change').first);
    await type(tester, 'LT 5');
    await tap(tester, button('Save'));
    expect(store.personal.venues.values.single.name, 'LT 5');
    await tap(tester, find.text('Undo'));
    expect(store.personal.venues.values.single.name, 'Leslie Social 2A');

    await tap(tester, find.text('Open'));
    expect(button('Find the venue'), findsOneWidget);
    await tap(tester, find.text('Change').first);
    await tap(tester, button('Remove venue'));
    expect(store.personal.venues, isEmpty);
    await tap(tester, find.text('Undo'));
    expect(store.personal.venues, hasLength(1));
  });

  testWidgets('UCT’s own venue is said once, and the student may keep theirs', (
    tester,
  ) async {
    final given = lesson(
      'CSC2002S',
      'LEC',
      DateTime.utc(2026, 10, 21, 9),
      DateTime.utc(2026, 10, 21, 9, 45),
      venue: 'Menzies 10',
    );
    await open(tester, lecture);
    await store.personal.placeClass(
      ClassVenue.forClass(ClassKey.of(lecture)!, id: 'venue', name: 'LT 2'),
    );

    const news = 'UCT now says Menzies 10. You added LT 2.';
    await open(tester, given, fresh: false);
    expect(find.text(news), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));

    await tap(tester, find.text('Open'));
    expect(find.text(news), findsNothing);
    expect(find.text('Menzies 10'), findsOneWidget);
    await tap(tester, find.text('Use mine'));
    expect(find.text('LT 2'), findsOneWidget);
    expect(find.text('You added this'), findsOneWidget);
    expect(find.text('UCT says Menzies 10'), findsOneWidget);
    await tap(tester, find.text('Use UCT’s'));
    expect(find.text('You added LT 2'), findsOneWidget);
  });

  test('not for an exam, the student’s own entries or a whole day', () {
    StudentEvent event(Map<String, Object> data, String calendar) =>
        StudentEvent.fromJson(data, calendar: calendar);
    const start = '2026-10-21T09:00:00+02:00';
    expect(takesOwnVenue(lecture), isTrue);
    expect(
      takesOwnVenue(event({'desc1': 'CSC2002S', 'start': start}, 'Exams')),
      isFalse,
    );
    expect(
      takesOwnVenue(event({'desc1': 'CSC2002S/EXAM', 'start': start}, 'PI')),
      isFalse,
    );
    expect(
      takesOwnVenue(
        event({'desc1': 'Open day', 'start': start, 'isAllDay': true}, 'PI'),
      ),
      isFalse,
    );
    expect(takesOwnVenue(event({'desc1': 'Open day'}, 'PI')), isFalse);
  });
}
