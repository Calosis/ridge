import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/student_card/student_card.dart';
import 'package:ridge/features/student_card/student_card_page.dart';
import 'package:ridge/features/student_card/student_card_small.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/student_card_fixtures.dart';
import 'gallery.dart';

void main() {
  late SharedPreferences preferences;
  late CardPortal portal;
  late FakeCardSources sources;
  late CampusStore store;
  CampusStore? opened;

  setUpAll(loadGalleryFonts);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    CardVault().install();
    portal = CardPortal();
    sources = FakeCardSources(portal);
    opened = null;
  });
  tearDown(() => opened?.dispose());

  /// Made inside the test: what waits for the phone's storage only goes on in
  /// the time of the test it began in.
  void open() {
    store = opened = CampusStore(
      preferences,
      portal: portal,
      card: StudentCard(
        preferences,
        portal,
        sources: sources,
        now: () => DateTime.utc(2027, 3, 1, 8),
      ),
    );
  }

  void signedIn({String name = 'Thandiwe Example', String person = '14'}) {
    portal.open(person, name: name);
    open();
  }

  Widget page() {
    if (opened == null) open();
    return StudentCardPage(store: store);
  }

  galleryDeviceTest('student_card-page', () {
    signedIn();
    return page();
  });

  /// The small card on a page of its own, as wide as Today makes it.
  Widget small(double width) {
    if (opened == null) open();
    return Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.rc.canvas,
        body: Align(
          alignment: const Alignment(0, -.35),
          child: SizedBox(
            width: width,
            child: StudentCardSmall(store: store),
          ),
        ),
      ),
    );
  }

  galleryTest('small', (tester, brightness, look) async {
    signedIn();
    await pumpGallery(tester, small(380), brightness: brightness);
    await shoot(tester, 'student_card-small-$look');
    await tester.tap(find.byType(StudentCardSmall));
    await tester.pump();
    for (final step in [1, 2, 3]) {
      await tester.pump(const Duration(milliseconds: 60));
      await shoot(tester, 'student_card-flight$step-$look');
    }
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-landed-$look');
  });

  galleryTest('small, narrow and large', (tester, brightness, look) async {
    signedIn(name: 'Nomathemba van der Westhuizen-Example', person: '5');
    await pumpGallery(
      tester,
      small(288),
      brightness: brightness,
      size: smallPhone,
    );
    await shoot(tester, 'student_card-small-narrow-$look');
    await pumpGallery(
      tester,
      small(288),
      brightness: brightness,
      size: smallPhone,
      textScale: 2,
    );
    await shoot(tester, 'student_card-small-large-$look');
  });

  galleryTest('with a photo', (tester, brightness, look) async {
    signedIn(name: 'Nomathemba van der Westhuizen-Example', person: '8');
    sources.fees = () async => {};
    await pumpGallery(tester, page(), brightness: brightness);
    final picture = await tester.runAsync(portrait);
    final saved = store.card.setPhoto(picture);
    // Decoding takes several turns outside the time of the test.
    while (store.card.photo == null) {
      await tester.runAsync(() => Future.delayed(Durations.short1));
      await tester.pump();
    }
    await saved;
    await store.card.setNumber(StudentNumber.peopleSoft, peopleSoftId);
    await tester.runAsync(
      () => precacheImage(
        MemoryImage(store.card.photo!),
        tester.element(find.byType(StudentCardPage)),
      ),
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-photo-$look');
  });

  galleryTest('nothing found', (tester, brightness, look) async {
    signedIn(person: '5');
    sources
      ..mail = (() async => throw const MailConnectionRequired())
      ..fees = () async => throw const PortalException('Down.');
    await pumpGallery(tester, page(), brightness: brightness);
    await shoot(tester, 'student_card-missing-$look');
    await pumpGallery(
      tester,
      page(),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'student_card-missing-small-$look');
  });

  galleryDeviceTest('student_card-one', () {
    signedIn(person: '3');
    sources.fees = () async => {};
    return page();
  });

  galleryTest('as narrow and large as it gets', (
    tester,
    brightness,
    look,
  ) async {
    signedIn(name: 'Nomathemba van der Westhuizen-Example', person: '5');
    sources.fees = () async => {};
    for (final typed in [false, true]) {
      await pumpGallery(
        tester,
        page(),
        brightness: brightness,
        // High enough for the whole card.
        size: const Size(320, 1100),
        textScale: 2,
      );
      if (typed) {
        await store.card.setNumber(StudentNumber.peopleSoft, peopleSoftId);
        await tester.pumpAndSettle();
        // The student number is fitted to the width. Only real type tells
        // whether it is still the larger one.
        double height(String number) =>
            tester.getRect(find.text(number)).height;
        expect(height(peopleSoftId), lessThan(height(studentNumber)));
      }
      await shoot(tester, 'student_card-320-${typed ? 'typed' : 'one'}-$look');
    }
  });

  galleryTest('one number, to and from the small card', (
    tester,
    brightness,
    look,
  ) async {
    signedIn(person: '3');
    sources.fees = () async => {};
    await pumpGallery(
      tester,
      small(328),
      brightness: brightness,
      size: const Size(360, 780),
    );
    await tester.tap(find.byType(StudentCardSmall));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await shoot(tester, 'student_card-one-flight-$look');
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-one-360-$look');
    await tester.tap(find.byTooltip('Change the card'));
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-one-menu-$look');
    await tester.tap(find.text('Add your PeopleSoft ID'));
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-one-type-$look');
  });

  galleryTest('two numbers and typing', (tester, brightness, look) async {
    signedIn(person: '6');
    sources.amathuba = () async =>
        (userName: 'XMPTHA002', name: 'Thandiwe Example');
    await pumpGallery(tester, page(), brightness: brightness);
    await shoot(tester, 'student_card-disputed-$look');
    await tester.tap(find.text('Choose yours'));
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-choose-$look');
    await tester.tap(find.text('Neither, type it in'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'xmptha1');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-type-$look');
  });

  galleryTest('looking it up', (tester, brightness, look) async {
    signedIn(person: '9');
    sources
      ..mail = (() => Future.delayed(const Duration(minutes: 1), () => ''))
      ..fees = () => Future.delayed(const Duration(minutes: 1), () => {});
    await pumpGallery(tester, page(), brightness: brightness, settle: false);
    await shoot(tester, 'student_card-loading-$look');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  });

  galleryTest('without a connection', (tester, brightness, look) async {
    signedIn();
    await pumpGallery(tester, page(), brightness: brightness);
    portal.unconfirmed('14');
    await tester.pumpAndSettle();
    await shoot(tester, 'student_card-offline-$look');
  });

  galleryTest('without an account', (tester, brightness, look) async {
    await pumpGallery(tester, page(), brightness: brightness);
    await shoot(tester, 'student_card-visitor-$look');
  });
}

/// A drawn face, so that no real person is in a picture.
Future<Uint8List> portrait() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  Paint fill(int color) => Paint()..color = Color(color);
  canvas
    ..drawColor(const Color(0xFFD9B98A), BlendMode.src)
    ..drawCircle(const Offset(300, 270), 190, fill(0xFF2B1D18))
    ..drawOval(const Rect.fromLTWH(60, 560, 480, 500), fill(0xFF336B4D))
    ..drawRect(const Rect.fromLTWH(250, 430, 100, 170), fill(0xFF7A4B34))
    ..drawOval(const Rect.fromLTWH(185, 180, 230, 310), fill(0xFF8D5A3F))
    ..drawCircle(const Offset(255, 325), 12, fill(0xFF2B1D18))
    ..drawCircle(const Offset(345, 325), 12, fill(0xFF2B1D18))
    ..drawArc(
      const Rect.fromLTWH(250, 370, 100, 60),
      .3,
      2.5,
      false,
      fill(0xFF2B1D18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );
  final image = await recorder.endRecording().toImage(600, 800);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
