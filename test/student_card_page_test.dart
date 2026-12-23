import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/student_card/student_card.dart';
import 'package:ridge/features/student_card/card_faces.dart';
import 'package:ridge/features/search/campus_destinations.dart';
import 'package:ridge/features/student_card/student_card_page.dart';
import 'package:ridge/features/student_card/student_card_small.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mail_fixture.dart' show FakeFile, FakeFilePicker;
import 'support/student_card_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;
  late CardVault vault;
  late CardPortal portal;
  late FakeCardSources sources;
  late CampusStore store;
  late List<String> copied;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    vault = CardVault()..install();
    portal = CardPortal();
    sources = FakeCardSources(portal);
    copied = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  });

  // Inside the test, so that everything runs in the time of the test.
  void open() {
    store = CampusStore(
      preferences,
      portal: portal,
      secondarySignOut: () async {},
      card: StudentCard(preferences, portal, sources: sources),
    );
    addTearDown(store.dispose);
  }

  Future<void> show(
    WidgetTester tester, {
    bool still = false,
    Widget Function()? home,
  }) async {
    tester.view
      ..physicalSize = const Size(412, 892)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    open();
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: home?.call() ?? StudentCardPage(store: store),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// On the card itself.
  Finder front(String text) =>
      find.descendant(of: find.byType(CardFront), matching: find.text(text));

  /// Opens the sheet for a PeopleSoft ID that UCT does not send.
  Future<void> add(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Change the card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add your PeopleSoft ID'));
    await tester.pumpAndSettle();
  }

  const peopleSoftLabel = 'PeopleSoft ID (EmplID), 1 2 3 4 5 6 7. Copy';

  testWidgets('one tap copies a number as UCT writes it', (tester) async {
    portal.open('1');
    await show(tester);
    await tester.tap(front(peopleSoftId));
    await tester.pump(const Duration(milliseconds: 400));
    expect(copied, [peopleSoftId]);
    expect(find.text('PeopleSoft ID copied'), findsOneWidget);

    await tester.tap(front(studentNumber));
    await tester.pumpAndSettle();
    expect(copied.last, studentNumber);
    expect(find.text('Student number copied'), findsOneWidget);
  });

  testWidgets('a screen reader spells the numbers', (tester) async {
    final semantics = tester.ensureSemantics();
    portal.open('1');
    await show(tester);
    expect(find.bySemanticsLabel(peopleSoftLabel), findsOneWidget);
    expect(
      find.bySemanticsLabel('Student number, X M P T H A 0 0 1. Copy'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('the card has one side', (tester) async {
    portal.open('1');
    await show(tester);
    await tester.drag(front(studentNumber), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(copied, isEmpty);
    expect(front(studentNumber), findsOneWidget);
    expect(find.text(studentNumber), findsOneWidget);
    expect(find.byTooltip('Turn the card over'), findsNothing);
  });

  testWidgets('the student number is the largest thing on the card', (
    tester,
  ) async {
    portal.open('1');
    await show(tester);
    double size(Finder text) => tester.widget<Text>(text).style!.fontSize!;
    final sizes = [
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(CardFront),
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && widget.data != studentNumber,
          ),
        ),
      ))
        // The initial in the sky stands for a photo.
        if (text.data != 'T') text.style!.fontSize!,
    ];
    expect(sizes, isNotEmpty);
    expect(sizes, everyElement(lessThan(size(front(studentNumber)))));
    expect(
      tester.getTopLeft(front(peopleSoftId)).dy,
      greaterThan(tester.getBottomLeft(front(studentNumber)).dy),
    );
  });

  testWidgets('a number that UCT does not give is typed once', (tester) async {
    portal.open('1');
    sources.fees = () async => {};
    await show(tester);
    expect(find.textContaining('PeopleSoft'), findsNothing);
    await add(tester);
    await tester.enterText(find.byType(EditableText), '123');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget, reason: 'too short to be one');

    await tester.enterText(find.byType(EditableText), '12345678');
    await tester.pump();
    expect(find.textContaining('Most have seven digits'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), peopleSoftId);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(front(peopleSoftId), findsOneWidget);
    expect(find.text('You typed this'), findsOneWidget);

    await tester.tap(find.byTooltip('Change the card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Correct the PeopleSoft ID'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take it off the card'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PeopleSoft'), findsNothing);
  });

  testWidgets('without a PeopleSoft ID the card does not speak of one', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    portal.open('1');
    sources.fees = () async => throw const PortalException('Down.');
    await show(tester);
    expect(front(studentNumber), findsOneWidget);
    expect(find.textContaining(RegExp('PeopleSoft|EmplID')), findsNothing);
    expect(find.text('Type it in'), findsNothing);
    expect(find.text('Try again'), findsNothing);

    semantics.dispose();
  });

  testWidgets('what the phone does not save stays in the field', (
    tester,
  ) async {
    portal.open('1');
    sources.fees = () async => {};
    await show(tester);
    await add(tester);
    vault.refusesWrites = true;
    await tester.enterText(find.byType(EditableText), peopleSoftId);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('didn’t save'), findsOneWidget);
    expect(find.byType(EditableText), findsOneWidget);
  });

  testWidgets('no answer is not the same as no number', (tester) async {
    portal.open('1');
    sources.offline();
    await show(tester);
    expect(find.text('UCT isn’t answering right now.'), findsOneWidget);

    sources.mail = () async => '$studentNumber@myuct.ac.za';
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(front(studentNumber), findsOneWidget);
  });

  testWidgets('without a connection the saved card is simply there', (
    tester,
  ) async {
    portal.open('1');
    await show(tester);
    portal.unconfirmed('1');
    await tester.pumpAndSettle();
    expect(front(peopleSoftId), findsOneWidget);
    expect(find.textContaining('pdated '), findsNothing);
    expect(find.textContaining('onnection'), findsNothing);
    expect(find.text('Sign in again'), findsNothing);
  });

  testWidgets('without a connection or a copy, trying again finds them', (
    tester,
  ) async {
    portal.unconfirmed('1');
    await show(tester);
    expect(find.text('Ridge can’t reach UCT right now.'), findsOneWidget);
    expect(find.text('Sign in again'), findsNothing);
    portal.onRestore = () => portal.open('1');
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(front(peopleSoftId), findsOneWidget);
    expect(front(studentNumber), findsOneWidget);
  });

  testWidgets('an ended session asks to sign in for what is missing', (
    tester,
  ) async {
    portal.open('1');
    sources.mail = () async => throw const MailConnectionRequired();
    await show(tester);
    portal.end();
    await tester.pumpAndSettle();
    expect(front(peopleSoftId), findsOneWidget);
    expect(find.text('Sign in again'), findsOneWidget);
  });

  testWidgets('two different numbers are never shown as certain', (
    tester,
  ) async {
    portal.open('1');
    sources.amathuba = () async =>
        (userName: 'XMPTHA002', name: 'Thandiwe Example');
    await show(tester);
    expect(find.text(studentNumber), findsNothing);
    expect(find.text('XMPTHA002'), findsNothing);

    await tester.tap(find.text('Choose yours'));
    await tester.pumpAndSettle();
    expect(find.text('From Amathuba'), findsOneWidget);
    expect(find.text('From your UCT mail address'), findsOneWidget);
    await tester.tap(find.text(studentNumber));
    await tester.pumpAndSettle();
    expect(front(studentNumber), findsOneWidget);
    expect(find.text('Choose yours'), findsNothing);
  });

  testWidgets('the name on the card can be another one', (tester) async {
    portal.open('1');
    await show(tester);
    await tester.tap(find.byTooltip('Change the card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change the name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Thandi');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Thandi'), findsOneWidget);
    expect(portal.displayName, 'Thandiwe Example');
  });

  testWidgets('a visitor is asked to sign in', (tester) async {
    await show(tester);
    expect(find.text('Sign in with UCT'), findsOneWidget);
    expect(find.text('PeopleSoft ID'), findsNothing);
    expect(sources.asked, 0);
  });

  testWidgets('signing out empties the open page', (tester) async {
    portal.open('1');
    await show(tester);
    expect(find.text(peopleSoftId), findsWidgets);
    final done = store.card.signedOut();
    await tester.pump();
    for (final secret in [peopleSoftId, studentNumber, 'Thandiwe Example']) {
      expect(find.text(secret), findsNothing);
    }
    portal.leave();
    await tester.pumpAndSettle();
    await done;
    expect(find.text('Sign in with UCT'), findsOneWidget);
    expect(vault.values, isEmpty);
  });

  testWidgets('a sheet left open does not save to another account', (
    tester,
  ) async {
    portal.open('1');
    sources.fees = () async => {};
    await show(tester);
    await add(tester);
    await tester.enterText(find.byType(EditableText), peopleSoftId);
    await tester.pump();
    portal.open('2', name: 'Sipho Other');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(find.text(peopleSoftId), findsNothing);
    expect(await store.card.find('2'), isEmpty);
  });

  testWidgets('a file that is not a picture changes nothing', (tester) async {
    portal.open('1');
    final picker = FakeFilePicker([FakeFile('notes.png', 3)]);
    FilePickerPlatform.instance = picker;
    await show(tester);
    await tester.tap(find.bySemanticsLabel('Add a photo'));
    for (var turn = 0; turn < 10; turn++) {
      await tester.runAsync(() => Future.delayed(Durations.short1));
      await tester.pump();
    }
    expect(find.textContaining('can’t open that picture'), findsOneWidget);
    expect(store.card.photo, isNull);
    expect(picker.cleared, 1);
    await tester.pumpAndSettle();
  });

  test('CampusStore.signOut leaves nothing of UCT on the phone', () async {
    portal.open('1');
    open();
    await store.card.refresh();
    expect(vault.values, isNotEmpty);
    await store.signOut();
    expect(store.card.exists, isFalse);
    expect(vault.values.keys.where((key) => key.startsWith('studentCard')), [
      // Nothing.
    ]);
  });

  testWidgets('pulling down in vain says so once', (tester) async {
    portal.open('1');
    await show(tester);
    portal.unconfirmed('1');
    await tester.pumpAndSettle();
    await tester.fling(
      find.text('Student card').first,
      const Offset(0, 500),
      1200,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Not updated'), findsOneWidget);
    expect(front(peopleSoftId), findsOneWidget);
  });

  group('the small card', () {
    Widget home() => Scaffold(
      body: Center(
        child: SizedBox(width: 380, child: StudentCardSmall(store: store)),
      ),
    );
    final small = find.byType(StudentCardSmall);

    for (final still in [false, true]) {
      testWidgets('opens the full one, ${still ? 'without' : 'with'} motion', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        portal.open('1');
        await show(tester, still: still, home: home);
        expect(find.text('Thandiwe Example'), findsOneWidget);
        expect(tester.getSize(small).height, inInclusiveRange(72, 96));

        await tester.tap(small);
        await tester.pump();
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 30));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
        expect(front(studentNumber), findsOneWidget);
        expect(front(peopleSoftId), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Back').first);
        await tester.pumpAndSettle();
        expect(find.byType(StudentCardPage), findsNothing);
        expect(small, findsOneWidget);
        semantics.dispose();
      });
    }

    testWidgets('has no numbers on it, also not for a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      portal.open('1');
      await show(tester);
      await tester.pumpWidget(
        MaterialApp(theme: ridgeTheme(Brightness.light), home: home()),
      );
      await tester.pumpAndSettle();
      expect(store.card.facts(StudentNumber.student).value, studentNumber);
      for (final number in [studentNumber, peopleSoftId]) {
        expect(find.textContaining(number), findsNothing);
        expect(
          find.semantics.byLabel(RegExp(number.split('').join(' ?'))),
          findsNothing,
        );
      }
      expect(
        find.semantics.byLabel(
          'Student card, Thandiwe Example. Shows your student number',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('takes no room for a visitor or after signing out', (
      tester,
    ) async {
      await show(tester, home: home);
      expect(StudentCardSmall.shows(store), isFalse);
      expect(tester.getSize(small).height, 0);

      portal.open('1');
      await tester.pumpAndSettle();
      expect(StudentCardSmall.shows(store), isTrue);
      expect(tester.getSize(small).height, greaterThan(70));

      final done = store.card.signedOut();
      portal.leave();
      await done;
      await tester.pumpAndSettle();
      expect(tester.getSize(small).height, 0);
    });
  });

  testWidgets('search finds the card by every name for it', (tester) async {
    portal.open('1');
    await show(tester);
    for (final words in ['student card', 'student number', 'campus id']) {
      final found = searchDestinations(store, words);
      expect(
        found.map((ranked) => ranked.$2.title),
        contains('Student card'),
        reason: words,
      );
    }
    expect(
      searchDestinations(store, 'peoplesoft').map((found) => found.$2.title),
      isNot(contains('Student card')),
    );
  });
}
