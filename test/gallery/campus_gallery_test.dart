import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/features/campus/campus_kind.dart';
import 'package:ridge/features/campus/live_campus_page.dart';
import 'package:ridge/features/campus/places_page.dart';
import 'package:ridge/ui/ridge_navigation.dart';

import 'campus_fixture.dart';
import 'gallery.dart';

void main() {
  setUpAll(loadGalleryFonts);

  Widget docked(CampusStore store, {bool offline = false}) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: _Morning(
      RidgeDockLayout(
        index: 2,
        onSelect: (_) {},
        onSearch: () {},
        child: LiveCampusPage(
          store: store,
          tileProvider: offline ? OfflineTiles() : SyntheticTiles(),
        ),
      ),
    ),
  );

  Future<void> close(WidgetTester tester, CampusStore store) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  }

  Finder pin(String name) =>
      find.byWidgetPredicate((w) => w is Tooltip && w.message == name);

  galleryTest('campus at rest, exploring and filtered', (
    tester,
    brightness,
    look,
  ) async {
    final store = await campusStore(saved: ['upper-2', 'upper-13']);
    await pumpGallery(tester, docked(store), brightness: brightness);
    await shoot(tester, 'campus-rest-$look');

    await tester.dragFrom(const Offset(90, 420), const Offset(60, 70));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-exploring-$look');
    await tester.tap(find.byTooltip('Centre the map'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Computer labs'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-labs-$look');
    await tester.tap(find.text('Computer labs'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Upper Campus').hitTestable());
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-choose-$look');
    await close(tester, store);
  });

  galleryTest('campus list and collections', (tester, brightness, look) async {
    final store = await campusStore(
      saved: ['upper-2', 'upper-13', 'hiddingh-1'],
    );
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.tap(find.textContaining('places on'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-half-$look');
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-saved-$look');
    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-recent-empty-$look');
    await close(tester, store);
  });

  galleryTest('campus search', (tester, brightness, look) async {
    final store = await campusStore();
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'leslie');
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-search-$look');
    await tester.enterText(find.byType(TextField), 'swimming');
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-search-empty-$look');
    await tester.enterText(find.byType(TextField), 'library');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-search-map-$look');
    await close(tester, store);
  });

  galleryTest('campus place and stop', (tester, brightness, look) async {
    final store = await campusStore();
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.enterText(find.byType(TextField), 'oppenheimer');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chancellor Oppenheimer Library'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-place-$look');
    await tester.tap(find.text('Chancellor Oppenheimer Library'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-place-open-$look');
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Jammie stops'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jammie stops'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-stops-$look');
    await tester.tap(pin('Upper Campus North · Jammie stop'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-stop-$look');
    await tester.tap(find.text('Upper Campus North').last);
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-stop-open-$look');
    await close(tester, store);
  });

  galleryTest('campus location', (tester, brightness, look) async {
    final real = GeolocatorPlatform.instance;
    final device = _Device();
    GeolocatorPlatform.instance = device;
    final store = await campusStore();
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.tap(find.text('Nearby'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-nearby-ask-$look');
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-nearby-denied-$look');
    device.allowed = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-nearby-$look');
    await close(tester, store);
    GeolocatorPlatform.instance = real;
  });

  galleryTest('campus without the network', (tester, brightness, look) async {
    var store = await campusStore();
    await pumpGallery(
      tester,
      docked(store, offline: true),
      brightness: brightness,
    );
    await shoot(tester, 'campus-offline-$look');
    await close(tester, store);
    store = await campusStore(
      places: false,
      session: StudentSession.unconfirmed,
    );
    await pumpGallery(tester, docked(store), brightness: brightness);
    await shoot(tester, 'campus-unloaded-$look');
    await close(tester, store);
  });

  galleryTest('campus without an account', (tester, brightness, look) async {
    var store = await campusStore(session: StudentSession.visitor);
    await pumpGallery(tester, docked(store), brightness: brightness);
    await shoot(tester, 'campus-visitor-$look');
    await tester.tap(find.textContaining('buildings and offices'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-visitor-list-$look');
    await tester.enterText(find.byType(TextField), 'swimming');
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-visitor-no-match-$look');
    await close(tester, store);

    store = await campusStore(
      session: StudentSession.visitor,
      live: campusLive(online: () => false),
    );
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.tap(find.text('UCT’s buildings and offices'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-visitor-offline-$look');
    await close(tester, store);
  });

  galleryTest('campus place with a long text', (
    tester,
    brightness,
    look,
  ) async {
    final store = await campusStore();
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.enterText(find.byType(TextField), 'wellness');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Student Wellness Service'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Student Wellness Service'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-place-long-$look');
    await close(tester, store);
  });

  galleryTest('campus pushed, small and wide', (
    tester,
    brightness,
    look,
  ) async {
    var store = await campusStore();
    await pumpGallery(
      tester,
      Builder(
        builder: (context) => GestureDetector(
          onTap: () => ridgePush<void>(
            context,
            LiveCampusPage(
              store: store,
              initialPosition: placeId(store, 'Hoerikwaggo Building'),
              tileProvider: SyntheticTiles(),
            ),
          ),
          child: const Center(child: Text('Open')),
        ),
      ),
      brightness: brightness,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-pushed-$look');
    await close(tester, store);

    store = await campusStore();
    await pumpGallery(
      tester,
      docked(store),
      brightness: brightness,
      size: smallPhone,
      textScale: 1.5,
    );
    await shoot(tester, 'campus-small-$look');
    await tester.enterText(find.byType(TextField), 'orientation');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Orientation Lab'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-small-place-$look');
    await close(tester, store);

    store = await campusStore();
    await pumpGallery(
      tester,
      docked(store),
      brightness: brightness,
      size: tablet,
    );
    await shoot(tester, 'campus-tablet-$look');
    await close(tester, store);
  });

  // Every kind of screen.
  galleryDeviceTest(
    'campus-devices-rest',
    () => _Hosted((store) => docked(store)),
  );
  galleryDeviceTest(
    'campus-devices-place',
    () => _Hosted((store) => docked(store)),
    visit: (tester, device) async {
      await tester.enterText(find.byType(TextField), 'oppenheimer');
      await tester.pumpAndSettle();
      final result = find.text('Chancellor Oppenheimer Library').hitTestable();
      await tester.tap(result);
      await tester.pumpAndSettle();
    },
  );
  galleryDeviceTest(
    'campus-devices-visitor',
    () => _Hosted((store) => docked(store), session: StudentSession.visitor),
  );
  galleryDeviceTest(
    'campus-devices-search',
    () => _Hosted((store) => docked(store)),
    visit: (tester, device) async {
      await tester.enterText(find.byType(TextField), 'leslie');
      await tester.pumpAndSettle();
    },
  );
  // As the parking guide opens it.
  galleryDeviceTest(
    'campus-devices-parking',
    () => _Hosted(
      (store) => _Morning(
        LiveCampusPage(
          store: store,
          initialKind: CampusKind.parking,
          tileProvider: SyntheticTiles(),
        ),
      ),
    ),
  );
  galleryDeviceTest(
    'campus-devices-buildings',
    () => _Hosted((store) => _Morning(PlacesPage(store: store))),
  );

  galleryTest('campus turned and unfolded', (tester, brightness, look) async {
    final store = await campusStore();
    await pumpGallery(tester, docked(store), brightness: brightness);
    await tester.enterText(find.byType(TextField), 'oppenheimer');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chancellor Oppenheimer Library'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(FlutterMap), const Offset(-60, 40));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(892, 412) * 2;
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-turned-$look');
    tester.view.physicalSize = phone * 2;
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-turned-back-$look');
    await close(tester, store);
  });

  galleryTest('campus parking', (tester, brightness, look) async {
    final store = await campusStore();
    await pumpGallery(
      tester,
      Builder(
        builder: (context) => GestureDetector(
          onTap: () => ridgePush<void>(
            context,
            LiveCampusPage(
              store: store,
              initialKind: CampusKind.parking,
              tileProvider: SyntheticTiles(),
            ),
          ),
          child: const Center(child: Text('Open')),
        ),
      ),
      brightness: brightness,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-parking-$look');
    await tester.tap(find.textContaining('parking areas on'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-parking-list-$look');
    await tester.tap(find.text('Rugby Fields Parking P4').hitTestable());
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-parking-place-$look');
    await close(tester, store);
  });

  galleryTest('published buildings', (tester, brightness, look) async {
    var store = await campusStore(live: campusLive(online: () => false));
    await pumpGallery(
      tester,
      _Morning(PlacesPage(store: store)),
      brightness: brightness,
    );
    await shoot(tester, 'campus-buildings-offline-$look');
    await close(tester, store);

    store = await campusStore();
    await pumpGallery(
      tester,
      _Morning(PlacesPage(store: store)),
      brightness: brightness,
    );
    await shoot(tester, 'campus-buildings-$look');
    await tester.scrollUntilVisible(
      find.text('Menzies Building'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Menzies Building'));
    await tester.pumpAndSettle();
    await shoot(tester, 'campus-building-$look');
    await close(tester, store);
  });
}

/// The same Wednesday morning in every picture.
class _Morning extends StatefulWidget {
  const _Morning(this.child);

  final Widget child;

  @override
  State<_Morning> createState() => _MorningState();
}

class _MorningState extends State<_Morning> {
  final clock = CampusClock()..value = DateTime.utc(2026, 10, 21, 9, 41);

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ClockScope(clock: clock, child: widget.child);
}

/// Loads the synthetic campus and hands it to a page.
class _Hosted extends StatefulWidget {
  const _Hosted(this.page, {this.session});

  final StudentSession? session;
  final Widget Function(CampusStore store) page;

  @override
  State<_Hosted> createState() => _HostedState();
}

class _HostedState extends State<_Hosted> {
  CampusStore? store;

  @override
  void initState() {
    super.initState();
    campusStore(saved: ['upper-2'], session: widget.session).then((value) {
      if (mounted) setState(() => store = value);
    });
  }

  @override
  void dispose() {
    store?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      store == null ? const SizedBox() : widget.page(store!);
}

/// A phone that first refuses to share its location.
class _Device extends GeolocatorPlatform {
  bool allowed = false;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      allowed ? LocationPermission.whileInUse : LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() => checkPermission();

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: nearLibrary().latitude,
    longitude: nearLibrary().longitude,
    timestamp: DateTime(2026, 10, 21, 10),
    accuracy: 8,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}
