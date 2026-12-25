import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/api/maps/map_service.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/core/campus_clock.dart';
import 'package:ridge/data/campus/building_source.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/campus/campus_choices.dart';
import 'package:ridge/features/campus/campus_kind.dart';
import 'package:ridge/features/campus/campus_map_toolbar.dart';
import 'package:ridge/features/campus/campus_marker_layer.dart';
import 'package:ridge/features/campus/campus_place_browser.dart';
import 'package:ridge/features/campus/campus_place_details.dart';
import 'package:ridge/features/campus/campus_place_line.dart';
import 'package:ridge/features/campus/live_campus_page.dart';
import 'package:ridge/features/campus/places_page.dart';
import 'package:ridge/features/campus_info/library_hours_page.dart';
import 'package:ridge/features/exams/exam_widgets.dart';
import 'package:ridge/features/practical/parking_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gallery/campus_fixture.dart' show SessionPortal, campusLive;
import 'support/campus_snapshots.dart';

const upright = Size(390, 844);
const side = Size(844, 390);

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '/tmp/campus-map-test-cache',
        );
    // The app's own letters, so heights and wrapping are what students see.
    for (final font in [RidgeType.family, RidgeType.serif]) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
    }
  });
  Future<CampusStore> load(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
    String? initial,
    bool dock = false,
    bool reducedMotion = false,
    bool accessibleNavigation = false,
    EdgeInsets padding = EdgeInsets.zero,
    LiveData? live,
    StudentSession? session,
    Widget Function(CampusStore)? page,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      live: live ?? campusLive(),
      portal: SessionPortal(
        session,
        client: MockClient((_) async => http.Response('', 503)),
        cookieReader: () async => '',
      ),
    );
    await tester.runAsync(store.load);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
            padding: padding,
            disableAnimations: reducedMotion,
            accessibleNavigation: accessibleNavigation,
          ),
          child:
              page?.call(store) ??
              Scaffold(
                body: dock
                    ? RidgeDockLayout(
                        index: 2,
                        onSelect: (_) {},
                        onSearch: () {},
                        child: LiveCampusPage(
                          store: store,
                          initialPosition: initial,
                        ),
                      )
                    : LiveCampusPage(store: store, initialPosition: initial),
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> close(WidgetTester tester, CampusStore store) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  }

  /// Puts two Jammie stops on Upper Campus, as a category of the directory.
  void addStops(CampusStore store) {
    final [upper, ...others] = store.content.maps;
    store.content
      ..maps = [
        UctMap.fromJson({
          'code': upper.id,
          'desc': upper.name,
          'locations': [
            for (final category in upper.categories)
              {
                'code': category.id,
                'desc': category.name,
                'positions': category.positionIds.toList(),
              },
            {
              'code': 'stops',
              'desc': 'Shuttle stops',
              'positions': ['stop-north', 'stop-corner'],
            },
          ],
        }),
        ...others,
      ]
      ..positions = {
        ...store.content.positions,
        for (final (id, name, latitude) in [
          ('stop-north', 'Upper Campus North', '-33.9535'),
          ('stop-corner', 'Sample Corner', '-33.9575'),
        ])
          id: CampusPosition.fromJson(id, {
            'desc': name,
            'latitude': latitude,
            'longitude': '18.4585',
          }),
      };
  }

  /// The map in the dock, on a device that can be turned.
  Future<(CampusStore, Future<void> Function(Size))> loadTurning(
    WidgetTester tester, {
    String? initial,
    bool stops = false,
  }) async {
    final window = ValueNotifier(const Size(390, 844));
    addTearDown(window.dispose);
    final store = await load(
      tester,
      page: (store) {
        if (stops) addStops(store);
        return ValueListenableBuilder(
          valueListenable: window,
          builder: (context, size, _) => MediaQuery(
            data: MediaQueryData(size: size),
            child: Scaffold(
              body: RidgeDockLayout(
                index: 2,
                onSelect: (_) {},
                onSearch: () {},
                child: LiveCampusPage(store: store, initialPosition: initial),
              ),
            ),
          ),
        );
      },
    );
    return (
      store,
      (Size size) async {
        tester.view.physicalSize = size;
        window.value = size;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  /// The places that have a pin on the map now.
  Set<String> pins(WidgetTester tester) => {
    for (final place
        in tester
            .widget<CampusMarkerLayer>(find.byType(CampusMarkerLayer))
            .places)
      place.id,
  };

  /// Taps a filter, which may first have to be brought into view.
  Future<void> filter(WidgetTester tester, String name) async {
    final chip = find.descendant(
      of: find.byType(CampusFilterStrip),
      matching: find.text(name),
    );
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  /// The filter that is on: marked as such, and in view.
  void expectFilter(WidgetTester tester, String name) {
    final chip = find.descendant(
      of: find.byType(CampusFilterStrip),
      matching: find.text(name),
    );
    expect(chip.hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: chip,
                  matching: find.byWidgetPredicate(
                    (w) => w is Semantics && w.properties.selected != null,
                  ),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('RIDGE_SCREENSHOTS')) return;

    await tester.runAsync(() async {
      final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary),
      );
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/tmp/campus-$name.png')
          .writeAsBytes(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final (venue, position) in [
    ('Sarah Baartman Hall', 'sample-hall'),
    ('Unlisted exam venue', null),
  ]) {
    testWidgets('exam venue opens the campus map for $venue', (tester) async {
      final date = DateTime.utc(2026, 11, 10);
      final event = StudentEvent.fromJson({
        'description1': 'CSC2002S Exam',
        'description3': 'Computer Science 2002\n$venue\nSeat#: 125',
        'start': '2026-11-10T08:00:00+02:00',
        'end': '2026-11-10T11:10:00+02:00',
      }, calendar: 'Examinations');
      final store = await load(
        tester,
        page: (store) => Scaffold(
          body: ScheduleTimeline(
            events: [event],
            date: date,
            now: date,
            store: store,
          ),
        ),
      );
      await tester.tap(find.text('CSC2002S'));
      await tester.pumpAndSettle();
      final detail = find.byType(ExamDetailSheet);
      expect(
        find.descendant(of: detail, matching: find.text('125')),
        findsOneWidget,
      );
      final venueRow = find.descendant(of: detail, matching: find.text(venue));
      await tester.ensureVisible(venueRow);
      await tester.tap(venueRow);
      await tester.pumpAndSettle();

      final map = tester.widget<LiveCampusPage>(find.byType(LiveCampusPage));
      expect(map.initialPosition, position);
      if (position != null) {
        final preview = find.byKey(const ValueKey('campus-place-peek'));
        expect(
          find.descendant(of: preview, matching: find.text(venue)),
          findsOneWidget,
        );
      } else {
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          venue,
        );
      }
      await close(tester, store);
    });
  }

  testWidgets(
    'map starts clear; cross-campus search selects, saves and dismisses a compact preview',
    (tester) async {
      final store = await load(tester);
      final browse = find.byKey(const ValueKey('campus-explore-peek'));
      expect(find.byKey(const ValueKey('campus-place-peek')), findsNothing);
      expect(
        find.descendant(of: browse, matching: find.textContaining('places on')),
        findsOneWidget,
      );
      await screenshot(tester, 'overview');
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Breakwater Lodge');
      await tester.pumpAndSettle();
      // The search reaches past the chosen campus, and says how to narrow it.
      expect(find.text('Show only Upper Campus'), findsOneWidget);
      final result = find.widgetWithText(RidgeRow, 'Breakwater Lodge');
      expect(result, findsOneWidget);
      await tester.tap(result);
      await tester.pumpAndSettle();
      final peek = find.byKey(const ValueKey('campus-place-peek'));
      expect(peek, findsOneWidget);
      expect(
        find.descendant(
          of: peek,
          matching: find.textContaining('Breakwater Campus'),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(peek).height, lessThan(190));
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      final id = store.content.positions.values
          .firstWhere((p) => p.name == 'Breakwater Lodge')
          .id;
      expect(store.isFavorite('position:$id'), isTrue);
      expect(store.preferences.getStringList('campusRecentPlaces'), [id]);
      await screenshot(tester, 'selected');

      // Pulling the sheet up shows the rest, and it goes back down.
      final copy = find.text('Copy the name and a map link');
      expect(copy.hitTestable(), findsNothing);
      await tester.tap(find.text('Breakwater Lodge'));
      await tester.pumpAndSettle();
      expect(copy.hitTestable(), findsOneWidget);
      // The open sheet has not slid over the pin.
      final camera = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!
          .camera;
      final lodge = store.content.positions[id]!;
      expect(
        camera
            .latLngToScreenOffset(LatLng(lodge.latitude!, lodge.longitude!))
            .dy,
        lessThan(tester.getTopLeft(peek).dy),
      );
      await tester.tap(find.text('Breakwater Lodge'));
      await tester.pumpAndSettle();
      expect(copy.hitTestable(), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(browse, findsOneWidget);
      await tester.tap(find.text('Saved'));
      await tester.pumpAndSettle();
      expect(result, findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets(
    'map zoom frames, panning and rotation keep cluster counts and anchors stable',
    (tester) async {
      final store = await load(tester);
      final controller = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      final center = controller.camera.center;
      controller.move(center, 16.3);
      await tester.pump();

      MarkerLayer layer() =>
          tester.widget<MarkerLayer>(find.byType(MarkerLayer).last);
      final before = layer();
      expect(before.markers.length, greaterThan(1));
      for (final zoom in [16.4, 16.7, 16.99, 17.02, 16.9]) {
        controller.move(center, zoom);
        await tester.pump();
        expect(layer(), same(before));
      }
      controller.move(const LatLng(-33.950, 18.470), 16.9);
      controller.rotate(35);
      await tester.pump();
      expect(layer(), same(before));

      controller.move(center, 18.0);
      await tester.pump();
      expect(layer(), isNot(same(before)));
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets(
    'cluster taps reveal an area rather than selecting an arbitrary place',
    (tester) async {
      final store = await load(tester);
      final map = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      final before = map.camera.zoom;
      final group = find
          .byWidgetPredicate(
            (w) =>
                w is Tooltip &&
                RegExp(r'^\d+ places$').hasMatch(w.message ?? ''),
          )
          .hitTestable()
          .first;
      expect(group, findsOneWidget);
      await tester.tap(group);
      await tester.pumpAndSettle();
      expect(map.camera.zoom, greaterThan(before));
      expect(find.byKey(const ValueKey('campus-place-peek')), findsNothing);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets(
    'panning condenses overlays and dock; restoring keeps the selected place',
    (tester) async {
      final store = await load(tester, initial: 'sample-menzies', dock: true);
      final selectedName = store.content.positions['sample-menzies']!.name;
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      final peek = find.byKey(const ValueKey('campus-place-peek'));
      final expandedTop = tester.getTopLeft(peek).dy;
      final campus = find.text('Upper Campus').hitTestable();
      bool compact() =>
          tester.widget<RidgeDock>(find.byType(RidgeDock)).compact;

      // Camera changes made by UI actions must keep controls open.
      map.mapController!.move(map.mapController!.camera.center, 17);
      await tester.pumpAndSettle();
      expect(compact(), isFalse);
      expect(campus, findsOneWidget);
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pumpAndSettle();
      expect(map.mapController!.camera.zoom, moreOrLessEquals(16));
      expect(compact(), isFalse);

      final gesture = await tester.startGesture(const Offset(35, 320));
      await gesture.moveBy(const Offset(70, 45));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // No stale outgoing control can receive a tap during the transition.
      expect(campus, findsNothing);
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
      // The place is still named, in less room, and its actions step back.
      expect(find.text(selectedName).hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(peek).dy, greaterThan(expandedTop));
      expect(find.text('Walk there').hitTestable(), findsNothing);
      expect(compact(), isTrue);
      await screenshot(tester, 'exploring');
      // Staying still doesn't unexpectedly reopen cards over the map.
      await tester.pump(const Duration(seconds: 5));
      expect(compact(), isTrue);
      await tester.tap(find.text(selectedName));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(peek).dy, moreOrLessEquals(expandedTop));
      expect(find.text('Walk there').hitTestable(), findsOneWidget);
      expect(compact(), isFalse);

      // A bare-map tap also toggles the overlays without losing selection.
      Future<void> tapMap() async {
        await tester.tapAt(const Offset(30, 250));
        await tester.pump(); // The map's asynchronous double-tap stream.
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
      }

      await tapMap();
      expect(compact(), isTrue);
      expect(find.text(selectedName), findsOneWidget);
      await tapMap();
      expect(compact(), isFalse);
      expect(find.text(selectedName), findsOneWidget);
      expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets('search works while exploring and restores place actions', (
    tester,
  ) async {
    final store = await load(tester, dock: true);
    await tester.dragFrom(const Offset(35, 320), const Offset(70, 45));
    await tester.pumpAndSettle();
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isTrue);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Breakwater Lodge');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RidgeRow, 'Breakwater Lodge'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('campus-place-peek')), findsOneWidget);
    expect(find.text('Walk there').hitTestable(), findsOneWidget);
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('attribution is never covered, clipped or under a camera', (
    tester,
  ) async {
    for (final size in [
      const Size(320, 568),
      const Size(844, 390),
      const Size(1903, 911),
    ]) {
      final store = await load(
        tester,
        size: size,
        scale: 1.5,
        dock: true,
        padding: const EdgeInsets.only(bottom: 34, left: 12),
      );
      final credit = find.byKey(const ValueKey('campus-map-attribution'));
      void check(String when) {
        final rect = tester.getRect(credit);
        final reason = '$size $when';
        expect(credit.hitTestable(), findsOneWidget, reason: reason);
        final report = find.text('Report a map issue').hitTestable();
        expect(report, findsOneWidget, reason: reason);
        expect(
          tester.getRect(report).right,
          lessThanOrEqualTo(size.width),
          reason: reason,
        );
        expect(rect.left, greaterThanOrEqualTo(12), reason: reason);
        expect(rect.right, lessThanOrEqualTo(size.width), reason: reason);
        final dock = tester.getRect(find.byType(BackdropFilter).first);
        expect(rect.overlaps(dock), isFalse, reason: reason);
        final sheet = tester.getRect(
          find.byKey(const ValueKey('campus-explore-peek')),
        );
        expect(rect.overlaps(sheet), isFalse, reason: reason);
      }

      check('at rest');
      final wide = size.width > 600;
      await tester.dragFrom(
        wide ? Offset(size.width * .8, 150) : const Offset(200, 160),
        const Offset(30, 30),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<RidgeDock>(find.byType(RidgeDock)).compact,
        isTrue,
        reason: '$size',
      );
      check('exploring');
      expect(tester.takeException(), isNull);
      await close(tester, store);
    }
  });

  testWidgets('motion preferences and rapid reversal keep controls usable', (
    tester,
  ) async {
    for (final accessible in [false, true]) {
      final store = await load(
        tester,
        dock: true,
        reducedMotion: true,
        accessibleNavigation: accessible,
      );
      await tester.dragFrom(const Offset(35, 320), const Offset(70, 45));
      await tester.pump();
      expect(
        find.text('Saved').hitTestable(),
        accessible ? findsOneWidget : findsNothing,
      );
      expect(
        tester.widget<RidgeDock>(find.byType(RidgeDock)).compact,
        !accessible,
      );
      expect(tester.takeException(), isNull);
      await close(tester, store);
    }
    final store = await load(
      tester,
      size: const Size(320, 568),
      scale: 1.5,
      initial: 'sample-menzies',
    );
    for (var i = 0; i < 6; i++) {
      await tester.drag(
        find.byKey(const ValueKey('campus-place-peek')),
        Offset(0, i.isEven ? 160 : -160),
        warnIfMissed: false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets(
    'nearby requires an explicit location action and then sorts by real distance',
    (tester) async {
      final store = await load(tester);
      store.content.positions = {
        'far': CampusPosition.fromJson('far', {
          'desc': 'A far place',
          'latitude': '-34.0',
          'longitude': '18.5',
        }),
        'near': CampusPosition.fromJson('near', {
          'desc': 'Z close place',
          'latitude': '-33.9576',
          'longitude': '18.4607',
        }),
        'none': CampusPosition.fromJson('none', {'desc': 'No coordinates'}),
      };
      var requests = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.dark),
          home: Scaffold(
            body: CampusPlaceBrowser(
              store: store,
              onSelect: (_) {},
              onLocate: () async {
                requests++;
                return const LatLng(-33.9576, 18.4607);
              },
              location: null,
              collection: PlaceCollection.nearby,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, 0);
      expect(find.text('Use my location'), findsOneWidget);
      await tester.tap(find.text('Use my location'));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.text('No coordinates'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Z close place')).dy,
        lessThan(tester.getTopLeft(find.text('A far place')).dy),
      );
      expect(find.textContaining('0 m away'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets(
    'campus changes stay unselected; category counts and recent places work',
    (tester) async {
      final store = await load(tester);
      await tester.tap(find.text('Upper Campus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hiddingh Campus'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campus-place-peek')), findsNothing);
      await tester.tap(find.text('Buildings'));
      await tester.pumpAndSettle();
      final headline = find.textContaining('1 building on Hiddingh Campus');
      await tester.tap(headline);
      await tester.pumpAndSettle();
      // The list stays with the campus until asked for more.
      expect(find.text('Show all campuses'), findsOneWidget);
      await tester.tap(find.text('Recent'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing opened yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets(
    'a pushed map stands alone: back button, no dock clearance, place open',
    (tester) async {
      final store = await load(
        tester,
        padding: const EdgeInsets.only(top: 30, bottom: 20),
        page: (store) => Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: GestureDetector(
                onTap: () => ridgePush<void>(
                  context,
                  LiveCampusPage(
                    store: store,
                    initialPosition: 'sample-menzies',
                  ),
                ),
                child: const Text('Open the map'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open the map'));
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('campus-place-peek'));
      expect(
        find.descendant(of: preview, matching: find.text('Menzies Building')),
        findsOneWidget,
      );
      expect(find.byType(RidgeDock), findsNothing);
      expect(
        tester.getRect(preview).bottom,
        greaterThan(844 - RidgeDock.contentClearance),
      );
      final back = find.byTooltip('Back');
      expect(back.hitTestable(), findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(LiveCampusPage), findsNothing);
      expect(find.text('Open the map'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets('a building opens its sheet and leads to the map', (
    tester,
  ) async {
    final store = await load(tester, page: (store) => PlacesPage(store: store));
    expect(find.textContaining('25 places'), findsOneWidget);
    // Another campus is a tap away, and nothing found is not "not loaded".
    await tester.tap(find.text('Breakwater Campus').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('1 place on UCT’s campus map'), findsOneWidget);
    expect(find.text('Menzies Building'), findsNothing);
    await tester.tap(find.text('All campuses'));
    await tester.enterText(find.byType(TextField), 'nowhere');
    await tester.pumpAndSettle();
    expect(find.text('No match'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'f4');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('${OfficialPage.buildings.publisher}, '),
      findsOneWidget,
    );
    await tester.tap(find.text('Menzies Building'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Look for F4'), findsOneWidget);
    await tester.tap(find.text('Show on the map'));
    await tester.pumpAndSettle();
    final map = tester.widget<LiveCampusPage>(find.byType(LiveCampusPage));
    expect(map.initialPosition, 'sample-menzies');
    expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('buildings that were not read are never "no match"', (
    tester,
  ) async {
    var online = false;
    final store = await load(
      tester,
      live: campusLive(online: () => online),
      page: (store) => PlacesPage(store: store),
    );
    expect(find.text('Couldn’t load buildings'), findsOneWidget);
    expect(find.text('No match'), findsNothing);
    expect(find.byType(TextField), findsNothing);

    online = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Baxter Theatre'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Barnard Fuller Building')).dy,
      lessThan(tester.getTopLeft(find.text('Baxter Theatre')).dy),
      reason: 'an index goes by the alphabet',
    );

    // A copy stays when the next attempt fails, and says how old it is.
    online = false;
    await tester.runAsync(store.live.feed(buildingDirectory).refresh);
    await tester.pumpAndSettle();
    expect(find.text('Baxter Theatre'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining(', last updated ', findRichText: true),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('turning the device keeps the place, the view and the search', (
    tester,
  ) async {
    final (store, turn) = await loadTurning(tester, initial: 'sample-menzies');
    final place = store.content.positions['sample-menzies']!;
    final point = LatLng(place.latitude!, place.longitude!);
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    // Clear of the panel, the search field and the dock.
    void visible() {
      final at = map.camera.latLngToScreenOffset(point);
      final peek = tester.getRect(
        find.byKey(const ValueKey('campus-place-peek')),
      );
      expect(peek.contains(at), isFalse);
      expect(at.dx, inInclusiveRange(0, map.camera.nonRotatedSize.width));
      expect(at.dy, inInclusiveRange(0, map.camera.nonRotatedSize.height - 70));
      expect(find.text('Walk there').hitTestable(), findsOneWidget);
    }

    visible();
    await turn(side);
    visible();
    expect(
      map.camera.latLngToScreenOffset(point).dx,
      greaterThan(
        tester.getRect(find.byKey(const ValueKey('campus-place-peek'))).right,
      ),
    );

    // A view the student chose stays theirs.
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pumpAndSettle();
    final zoom = map.camera.zoom;
    await turn(upright);
    visible();
    expect(map.camera.zoom, moreOrLessEquals(zoom));

    await tester.enterText(find.byType(TextField), 'Menzies');
    await tester.pumpAndSettle();
    await turn(side);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Menzies',
    );
    expect(find.widgetWithText(RidgeRow, 'Menzies Building'), findsOneWidget);
    await close(tester, store);
  });

  testWidgets('a filter that is on stays on when the device turns', (
    tester,
  ) async {
    final (store, turn) = await loadTurning(tester);
    final all = pins(tester);
    final headline = find.text('3 buildings on Upper Campus');

    await filter(tester, 'Buildings');
    for (final size in [upright, side, upright]) {
      await turn(size);
      expect(headline.hitTestable(), findsOneWidget, reason: '$size');
      expectFilter(tester, 'Buildings');
      expect(pins(tester), {'sample-menzies', 'sample-arts', 'sample-hall'});
    }

    // So does a view of the list, and the wider reach the student asked for.
    await tester.tap(headline);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show all campuses'));
    await tester.pumpAndSettle();
    await turn(side);
    expect(find.text('5 buildings across UCT'), findsOneWidget);
    expect(find.text('Show only Upper Campus'), findsOneWidget);
    expectFilter(tester, 'Buildings');
    await turn(upright);
    expect(find.text('5 buildings across UCT'), findsOneWidget);

    // Turned on while the panel is beside the map, and off when it is not.
    await turn(side);
    await filter(tester, 'Computer labs');
    await turn(upright);
    expect(find.text('1 computer lab on Upper Campus'), findsOneWidget);
    expectFilter(tester, 'Computer labs');
    expect(pins(tester), {'sample-lab'});
    await filter(tester, 'Computer labs');
    await turn(side);
    expect(pins(tester), all);
    await close(tester, store);
  });

  testWidgets('stops that UCT publishes have one pin, one filter and a sheet', (
    tester,
  ) async {
    final store = await load(
      tester,
      page: (store) {
        addStops(store);
        return LiveCampusPage(store: store);
      },
    );
    // Listed with the places, but on the map only as a stop.
    expect(find.text('6 places on Upper Campus'), findsOneWidget);
    expect(pins(tester), isNot(contains('stop-north')));
    expect(find.text('Shuttle stops'), findsNothing);
    expect(find.text('Jammie stops'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'campus north');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(RidgeRow, 'Upper Campus North'));
    await tester.pumpAndSettle();
    expect(find.byType(CampusStopSheet), findsOneWidget);
    expect(find.byType(CampusPlaceSheet), findsNothing);
    // The timetable calls it UC NORTH, and still belongs to it.
    expect(
      find.text('Next from here', skipOffstage: false).evaluate().length +
          find.textContaining('Next on', skipOffstage: false).evaluate().length,
      1,
    );
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('without published stops there is no filter for them', (
    tester,
  ) async {
    final store = await load(tester);
    expect(find.text('Jammie stops'), findsNothing);
    expect(find.byType(CampusStopLayer), findsNothing);

    // They come with a newer directory, and go with one that has none.
    final before = store.content.maps;
    addStops(store);
    await store.content.setGridView(true);
    await tester.pumpAndSettle();
    await filter(tester, 'Jammie stops');
    expect(find.text('2 Jammie stops'), findsOneWidget);
    store.content.maps = before;
    await store.content.setGridView(false);
    await tester.pumpAndSettle();
    expect(find.text('Jammie stops'), findsNothing);
    expect(find.text('4 places on Upper Campus'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('Jammie stops stay on when the device turns', (tester) async {
    final (store, turn) = await loadTurning(tester, stops: true);
    await filter(tester, 'Jammie stops');
    for (final size in [side, upright]) {
      await turn(size);
      expect(
        find.textContaining(RegExp(r'^\d+ Jammie stops?$')),
        findsOneWidget,
      );
      expectFilter(tester, 'Jammie stops');
      expect(pins(tester), isEmpty);
    }
    await close(tester, store);
  });

  testWidgets('the map opens on one kind of place, on a campus that has it', (
    tester,
  ) async {
    late UctMap hiddingh;
    final store = await load(
      tester,
      page: (store) {
        // The first campus has no parking, the last one does.
        hiddingh = UctMap.fromJson({
          'code': 'example-hiddingh',
          'desc': 'Hiddingh Campus',
          'locations': [
            {
              'code': 'parking-of-its-own',
              'desc': 'Parking',
              'positions': ['sample-studio'],
            },
          ],
        });
        store.content.maps = [...store.content.maps.take(2), hiddingh];
        return LiveCampusPage(store: store, initialKind: CampusKind.parking);
      },
    );
    expect(find.text('1 parking area on Hiddingh Campus'), findsOneWidget);
    expectFilter(tester, 'Parking');
    expect(pins(tester), {'sample-studio'});
    final camera = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!
        .camera;
    final studio = store.content.positions['sample-studio']!;
    expect(
      camera.visibleBounds.contains(
        LatLng(studio.latitude!, studio.longitude!),
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('a kind asked for before the places load is shown once they do', (
    tester,
  ) async {
    late List<UctMap> maps;
    late Map<String, CampusPosition> positions;
    final store = await load(
      tester,
      session: StudentSession.unconfirmed,
      page: (store) {
        maps = store.content.maps;
        positions = store.content.positions;
        store.content
          ..maps = []
          ..positions = {};
        return LiveCampusPage(store: store, initialKind: CampusKind.lab);
      },
    );
    expect(find.text('Couldn’t load campus places'), findsOneWidget);
    store.content
      ..maps = maps
      ..positions = positions;
    // Tells the page, as a refresh would.
    await store.content.setGridView(false);
    await tester.pumpAndSettle();
    expect(find.text('1 computer lab on Upper Campus'), findsOneWidget);
    expectFilter(tester, 'Computer labs');
    expect(pins(tester), {'sample-lab'});

    // Taken off, it does not come back with the next refresh.
    await filter(tester, 'Computer labs');
    await store.content.setGridView(true);
    await tester.pumpAndSettle();
    expect(find.text('4 places on Upper Campus'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('without an account the sheet has UCT’s list of buildings', (
    tester,
  ) async {
    final store = await load(
      tester,
      session: StudentSession.visitor,
      page: (store) {
        store.content
          ..maps = []
          ..positions = {};
        return LiveCampusPage(store: store);
      },
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load campus places'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Sign in with UCT'), findsOneWidget);
    expect(find.textContaining('buildings and offices'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'menzies');
    await tester.pumpAndSettle();
    expect(find.text('1 match'), findsOneWidget);
    expect(find.text('Menzies Building'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'swimming');
    await tester.pumpAndSettle();
    expect(find.text('No building by that name'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('a kind UCT does not list opens the search for it', (
    tester,
  ) async {
    final store = await load(
      tester,
      page: (store) =>
          LiveCampusPage(store: store, initialKind: CampusKind.parking),
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Parking',
    );
    expect(find.text('No place called that'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('another campus keeps the filter where it has one', (
    tester,
  ) async {
    final store = await load(tester);
    Future<void> go(String from, String to) async {
      await tester.tap(find.text(from).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).hitTestable());
      await tester.pumpAndSettle();
    }

    await filter(tester, 'Computer labs');
    await go('Upper Campus', 'Breakwater Campus');
    expect(find.text('1 computer lab at Breakwater Campus'), findsNothing);
    expect(find.text('1 computer lab on Breakwater Campus'), findsOneWidget);
    expectFilter(tester, 'Computer labs');
    await go('Breakwater Campus', 'Hiddingh Campus');
    expect(find.text('1 place on Hiddingh Campus'), findsOneWidget);
    expect(pins(tester), {'sample-studio'});
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  for (final (name, id, position) in [
    ('Kept under another name', 'sample-arts', 'sample-arts'),
    ('Menzies Building', 'no-longer-listed', 'sample-menzies'),
    ('A place that is gone', 'no-longer-listed', null),
  ]) {
    testWidgets('a kept place opens the map: $name', (tester) async {
      final store = await load(
        tester,
        page: (store) => Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: GestureDetector(
                onTap: () => showPlace(context, store, name: name, id: id),
                child: const Text('Open the place'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open the place'));
      await tester.pumpAndSettle();
      final map = tester.widget<LiveCampusPage>(find.byType(LiveCampusPage));
      expect(map.initialPosition, position);
      expect(map.initialSearch, position == null ? name : null);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    });
  }

  group('under the name of a place', () {
    /// Opens one place at a campus time.
    Future<CampusStore> open(
      WidgetTester tester,
      String name, {
      required LiveData live,
      DateTime? at,
      String category = 'Buildings',
    }) async {
      final clock = CampusClock()
        ..value = at ?? DateTime.utc(2026, 10, 21, 9, 41);
      addTearDown(clock.dispose);
      return load(
        tester,
        live: live,
        page: (store) {
          store.content
            ..maps = [
              UctMap.fromJson({
                'code': 'one',
                'desc': 'Upper Campus',
                'locations': [
                  {
                    'code': 'some',
                    'desc': category,
                    'positions': ['place'],
                  },
                ],
              }),
            ]
            ..positions = {
              'place': CampusPosition.fromJson('place', {
                'desc': name,
                'latitude': '-33.955',
                'longitude': '18.459',
              }),
            };
          return ClockScope(
            clock: clock,
            child: LiveCampusPage(store: store, initialPosition: 'place'),
          );
        },
      );
    }

    const library = 'Chancellor Oppenheimer Library';

    testWidgets('a library says until when it is open, and who says so', (
      tester,
    ) async {
      final store = await open(tester, library, live: campusLive());
      expect(find.text('Open until 22:00'), findsOneWidget);
      expect(find.text('UCT Libraries, updated 09:30'), findsOneWidget);
      await tester.tap(find.text('Open until 22:00'));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryWeekPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    });

    testWidgets('an old copy of the hours is never "open"', (tester) async {
      final store = await open(
        tester,
        library,
        live: campusLive(),
        // Read the day before, more than a day ago.
        at: DateTime.utc(2026, 10, 22, 15),
      );
      expect(find.text('Open until 22:00'), findsNothing);
      expect(find.text('Last known: open until 22:00'), findsOneWidget);
      expect(
        find.text('UCT Libraries, last updated yesterday'),
        findsOneWidget,
      );
      await close(tester, store);
    });

    testWidgets('hours that did not load say so', (tester) async {
      final store = await open(
        tester,
        library,
        live: campusLive(online: () => false),
      );
      expect(find.text('Couldn’t load opening hours'), findsOneWidget);
      expect(find.textContaining('Open until'), findsNothing);
      await close(tester, store);
    });

    testWidgets('another library gets no hours, another building no request', (
      tester,
    ) async {
      var store = await open(tester, 'Sample Library', live: campusLive());
      expect(find.byType(LibraryHoursLine), findsOneWidget);
      expect(find.byType(PlaceLine), findsNothing);
      await close(tester, store);

      final asked = <Uri>[];
      store = await open(
        tester,
        'Menzies Building',
        live: campusLive(asked: asked.add),
      );
      expect(find.byType(LibraryHoursLine), findsNothing);
      // The page itself looks up which map to use, and nothing else.
      expect(asked, everyElement(mapService.uri));
      await close(tester, store);
    });

    testWidgets('a parking area leads to the rules, and quotes its own', (
      tester,
    ) async {
      var store = await open(
        tester,
        'Sample Parking P4',
        category: 'Parking',
        live: campusLive(),
      );
      const rule = 'Sample students may use the P4 parking area after 16:00.';
      expect(find.textContaining(rule, findRichText: true), findsOneWidget);
      await tester.tap(find.text('Which parking disc you need'));
      await tester.pumpAndSettle();
      expect(find.byType(ParkingGuidePage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);

      // UCT says nothing about this one, so neither does Ridge.
      final asked = <Uri>[];
      store = await open(
        tester,
        'Sample Parking',
        category: 'Parking',
        live: campusLive(asked: asked.add),
      );
      expect(find.text('Which parking disc you need'), findsOneWidget);
      expect(find.textContaining('P4', findRichText: true), findsNothing);
      // The page itself looks up which map to use, and nothing else.
      expect(asked, everyElement(mapService.uri));
      await close(tester, store);
    });
  });

  testWidgets('zoom buttons add up and stop at the limits', (tester) async {
    final store = await load(tester);
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    map.move(map.camera.center, 15);
    await tester.pump();
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(map.camera.zoom, moreOrLessEquals(17));
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Zoom in'));
    }
    await tester.pumpAndSettle();
    expect(map.camera.zoom, moreOrLessEquals(19));
    await tester.tap(find.byTooltip('Centre the map'));
    await tester.pumpAndSettle();
    expect(map.camera.zoom, lessThan(18));
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets(
    'small, landscape and large-text screens keep controls usable with a keyboard',
    (tester) async {
      for (final size in [const Size(320, 568), const Size(844, 390)]) {
        final store = await load(
          tester,
          size: size,
          scale: 1.5,
          initial: 'sample-menzies',
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Menzies');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await close(tester, store);
      }
    },
  );
}
