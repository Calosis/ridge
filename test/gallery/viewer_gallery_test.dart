import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/documents/public_documents.dart';
import 'package:ridge/core/paper_reader.dart';
import 'package:ridge/data/documents/ridge_document.dart';
import 'package:ridge/data/trouble.dart';
import 'package:ridge/ui/ridge_viewer.dart';
import 'package:ridge/ui/uct_page.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart'
    show WebResourceErrorType;

import '../support/page_web_view.dart';
import '../support/paper_fixtures.dart';
import 'gallery.dart';

void main() {
  galleryTest('a page of UCT', (tester, brightness, look) async {
    FakePageWebView.install();
    final address = Uri.parse(
      'https://www.uct.ac.za/students/fees-funding-fees/payment-methods',
    );
    for (final state in ['slow', 'open', 'next', 'failed']) {
      await pumpGallery(
        tester,
        UctPage(key: ValueKey(state), address: address, title: 'How to pay'),
        brightness: brightness,
        settle: false,
      );
      final site = FakePageWebView.last!;
      switch (state) {
        case 'slow':
          await tester.pump(const Duration(seconds: 7));
        case 'failed':
          site.fails(WebResourceErrorType.timeout);
        default:
          site.arrives('$address', title: 'Payment methods | UCT');
          await tester.pump(const Duration(seconds: 2));
          if (state == 'next') await site.goes('https://uct.ac.za/contacts');
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await shoot(tester, 'page-$state-$look');
    }
    await tester.pumpWidget(const SizedBox());
  });

  setUpAll(loadGalleryFonts);

  late PaperReader before;
  setUp(() => before = PaperReader.instance);
  tearDown(() => PaperReader.instance = before);

  Widget viewer({
    FakePaperReader? phone,
    Future<RidgeDocument> Function()? load,
    String title = 'Route 0: North Stop to South Stop',
    String? host = 'uct.ac.za',
    DownloadProgress? progress,
    VoidCallback? onPage,
    Future<bool> Function()? onSignIn,
    String who = 'UCT',
  }) {
    PaperReader.instance =
        phone ?? FakePaperReader(pages: 4, paint: paintTimetable);
    final now = ValueNotifier<DownloadProgress>((here: 0, all: null));
    return RidgeViewer(
      title: title,
      host: host,
      who: who,
      progress: now,
      onPage: onPage,
      onSignIn: onSignIn,
      load:
          load ??
          () async {
            if (progress != null) {
              scheduleMicrotask(() => now.value = progress);
              return Completer<RidgeDocument>().future;
            }
            return RidgeDocument(bytes: pdfFile(), name: 'timetable.pdf');
          },
    );
  }

  galleryTest('a document', (tester, brightness, look) async {
    await pumpGallery(tester, viewer(), brightness: brightness);
    await shoot(tester, 'viewer-page-$look');

    await tester.tap(find.bySemanticsLabel('Bigger'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Bigger'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await shoot(tester, 'viewer-zoomed-$look');
  });

  galleryTest('one page and a picture', (tester, brightness, look) async {
    // Wider than high, as a photo or a map is.
    await pumpGallery(
      tester,
      viewer(
        title: 'Upper Campus map.jpg',
        phone: FakePaperReader(size: const ui.Size(900, 620), paint: _paintMap),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'viewer-picture-$look');
  });

  galleryTest('on its way, and not', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      viewer(
        title: 'Handbook 3: General rules and policies',
        progress: (here: 3100000, all: 12400000),
      ),
      brightness: brightness,
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, 'viewer-loading-$look');

    for (final (name, trouble) in [
      ('broken', PaperTrouble.broken),
      ('sealed', PaperTrouble.sealed),
      ('password', PaperTrouble.locked),
      ('wrong-password', PaperTrouble.wrongPassword),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(
        tester,
        viewer(
          title: 'Fee statement.pdf',
          host: null,
          phone: FakePaperReader(trouble: trouble),
        ),
        brightness: brightness,
      );
      await shoot(tester, 'viewer-$name-$look');
    }

    for (final (name, trouble) in [
      ('offline', Trouble.offline),
      ('gone', Trouble.gone),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await pumpGallery(
        tester,
        viewer(load: () async => throw trouble, onPage: () {}),
        brightness: brightness,
      );
      await shoot(tester, 'viewer-$name-$look');
    }
    await tester.pumpWidget(const SizedBox());
    await pumpGallery(
      tester,
      viewer(
        title: 'Week 3 slides.pdf',
        host: null,
        who: 'Amathuba',
        load: () async => throw Trouble.signIn,
        onSignIn: () async => false,
      ),
      brightness: brightness,
    );
    await shoot(tester, 'viewer-signed-out-$look');
  });

  galleryDeviceTest('viewer', viewer);
  galleryDeviceTest(
    'viewer-password',
    () => viewer(
      title: 'Fee statement.pdf',
      host: null,
      phone: FakePaperReader(trouble: PaperTrouble.wrongPassword),
    ),
  );
}

void _paintMap(ui.Canvas canvas, ui.Size size, int page) {
  final paint = ui.Paint()..color = const ui.Color(0xffe9e2cf);
  canvas.drawRect(ui.Offset.zero & size, paint);
  paint.color = const ui.Color(0xffb7cfae);
  canvas.drawOval(const ui.Rect.fromLTWH(60, 40, 420, 230), paint);
  paint.color = const ui.Color(0xffa58b6f);
  for (var i = 0; i < 9; i++) {
    canvas.drawRect(
      ui.Rect.fromLTWH(90 + i % 3 * 270, 300 + i ~/ 3 * 100, 170, 62),
      paint,
    );
  }
  paint
    ..color = const ui.Color(0xffffffff)
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = 16;
  canvas.drawPath(
    ui.Path()
      ..moveTo(0, 280)
      ..cubicTo(300, 220, 500, 340, 900, 250),
    paint,
  );
}
