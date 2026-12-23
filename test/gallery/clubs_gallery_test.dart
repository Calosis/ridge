import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/clubs/club_directory.dart';
import 'package:ridge/data/clubs/club_models.dart';
import 'package:ridge/data/clubs/club_sources.dart';
import 'package:ridge/features/clubs/club_details_page.dart';
import 'package:ridge/features/clubs/clubs_page.dart';

import '../support/campus_info_fixtures.dart' show StoppedClock;
import '../support/clubs_fixtures.dart';
import 'campus_fixture.dart';
import 'gallery.dart';

late CampusStore _store;
late CampusStore _open;
late CampusStore _offline;

Widget _at(Widget page) =>
    ClockScope(clock: StoppedClock(clubsNow), child: page);

Club _club(String id) {
  final live = _store.live;
  return ClubDirectory(
    sports: live.sports.value.valueOrNull,
    societies: live.societies.value.valueOrNull,
    agencies: live.agencies.value.valueOrNull,
  ).club(id)!;
}

Widget _details(String id, {CampusStore? store}) =>
    ClubDetailsPage(store: store ?? _store, club: _club(id));

final _pages = <String, Widget Function()>{
  'list': () => ClubsPage(store: _store),
  'club': () => _details('sport.archery'),
  'club-differs': () => _details('sport.tennis'),
  'club-table': () => _details('sport.fencing'),
  'club-teams': () => _details('sport.hockey'),
  'club-open': () => _details('sport.basketball', store: _open),
  'society': () => _details('society.boardgamersofgreenmile'),
};

/// A hall with a target at its end, for a club's own photograph.
Future<Uint8List> _photo() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  void rect(Rect rect, int color) =>
      canvas.drawRect(rect, Paint()..color = Color(color));
  rect(const Rect.fromLTWH(0, 0, 600, 400), 0xFFC9B48C);
  rect(const Rect.fromLTWH(0, 260, 600, 140), 0xFF8C6B45);
  rect(const Rect.fromLTWH(60, 40, 480, 90), 0xFFE9E2D2);
  for (final (radius, color) in const [
    (80.0, 0xFFF2F0EA),
    (62.0, 0xFF2B2B2B),
    (44.0, 0xFF3B78B8),
    (27.0, 0xFFC1443C),
    (11.0, 0xFFE7C04A),
  ]) {
    canvas.drawCircle(
      const Offset(300, 210),
      radius,
      Paint()..color = Color(color),
    );
  }
  final image = await recorder.endRecording().toImage(600, 400);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadGalleryFonts();
    _store = await campusStore(live: clubsLive(photo: await _photo()));
    await readClubs(_store.live);
    for (final id in ['society.eveningchoir', 'sport.yachting']) {
      await _store.followedClubs.set(id, followed: true);
    }
    _open = await campusStore(
      live: clubsLive(
        instead: {
          '${sportNoticesSource.uri}': () =>
              http.Response(sportNewsPage(closed: false), 200),
          '/basketball': () => http.Response('Not found', 404),
        },
      ),
    );
    await readClubs(_open.live);
    for (final id in [
      'sport.archery',
      'sport.tennis',
      'sport.fencing',
      'sport.hockey',
    ]) {
      final feed = _store.live.feed(clubPageSource(_club(id)));
      await feed.open();
      for (final photo in feed.value.valueOrNull?.photos ?? const <Uri>[]) {
        await _store.live.feed(clubPictureSource(photo)).open();
      }
    }
    _offline = await campusStore(
      live: clubsLive(
        instead: {
          for (final source in clubSources)
            '${source.uri}': () => throw http.ClientException('offline'),
        },
      ),
    );
    await readClubs(_offline.live);
  });
  tearDownAll(() {
    _store.dispose();
    _open.dispose();
    _offline.dispose();
  });

  for (final MapEntry(key: name, value: page) in _pages.entries) {
    galleryDeviceTest('clubs-$name', () => _at(page()));
  }

  galleryTest('further down', (tester, brightness, look) async {
    for (final name in _pages.keys) {
      await pumpGallery(
        tester,
        _at(_pages[name]!()),
        brightness: brightness,
        size: const Size(412, 2400),
      );
      await shoot(tester, 'clubs-$name-long-$look');
    }
  });

  galleryTest('filtered, searched and offline', (
    tester,
    brightness,
    look,
  ) async {
    await pumpGallery(
      tester,
      _at(ClubsPage(store: _store)),
      brightness: brightness,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Faith, ')));
    await tester.pumpAndSettle();
    await shoot(tester, 'clubs-filtered-$look');

    await tester.enterText(find.byType(EditableText), 'zebra');
    await tester.pumpAndSettle();
    await shoot(tester, 'clubs-nothing-$look');

    // Another page, not the one with a word in its search field.
    await tester.pumpWidget(const SizedBox());
    await pumpGallery(
      tester,
      _at(ClubsPage(store: _offline)),
      brightness: brightness,
    );
    await shoot(tester, 'clubs-offline-$look');
  });
}
