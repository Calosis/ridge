import 'dart:io';
import 'dart:ui' as ui;

import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/data/campus/uct_content.dart';
import 'package:ridge/data/portal/student_models.dart';
import 'package:ridge/features/campus/campus_place_browser.dart';
import 'package:ridge/features/campus/live_campus_page.dart';
import 'package:ridge/features/exams/exam_widgets.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/theme/ridge_theme.dart';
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

import 'support/campus_snapshots.dart';

void main() {
  useCampusSnapshots();
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '/tmp/campus-map-test-cache',
        );
    if (const bool.fromEnvironment('RIDGE_SCREENSHOTS')) {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      for (final font in ['Geist', 'GeistMono', 'Fraunces']) {
        await (FontLoader(
          font,
        )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
      }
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
    Widget Function(CampusStore)? page,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = CampusStore(
      await SharedPreferences.getInstance(),
      portal: StudentPortal(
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
      expect(find.byKey(const ValueKey('campus-place-peek')), findsNothing);
      expect(find.text('Explore campus'), findsOneWidget);
      await screenshot(tester, 'overview');
      await tester.tap(find.text('Where do you need to go?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Breakwater Lodge');
      await tester.pumpAndSettle();
      expect(find.text('All campuses'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Breakwater Lodge'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'Breakwater Lodge'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campus-place-peek')), findsOneWidget);
      expect(find.text('Breakwater Campus'), findsWidgets);
      final peek = find.byKey(const ValueKey('campus-place-peek'));
      expect(tester.getSize(peek).height, lessThan(190));
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      final id = store.content.positions.values
          .firstWhere((p) => p.name == 'Breakwater Lodge')
          .id;
      expect(store.isFavorite('position:$id'), isTrue);
      expect(store.preferences.getStringList('campusRecentPlaces'), [id]);
      await screenshot(tester, 'selected');
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(find.text('Copy place & map link'), findsOneWidget);
      await tester.tap(find.byTooltip('Close place details'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Dismiss place'));
      await tester.pumpAndSettle();
      expect(find.text('Explore campus'), findsOneWidget);
      await tester.tap(find.byTooltip('Saved places'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Breakwater Lodge'), findsOneWidget);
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
      final attribution = find.byKey(const ValueKey('campus-map-attribution'));
      final attributionRect = tester.getRect(attribution);
      final expandedPeek = tester.getSize(
        find.byKey(const ValueKey('campus-place-peek')),
      );
      final expandedToolbar = tester.getSize(
        find.byKey(const ValueKey('campus-expanded-toolbar')),
      );
      // Camera changes made by UI actions must keep controls open.
      map.mapController!.move(map.mapController!.camera.center, 17);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Condense map controls'), findsOneWidget);

      final gesture = await tester.startGesture(const Offset(35, 320));
      await gesture.moveBy(const Offset(70, 45));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // The outgoing toolbar fades early as its container contracts, without
      // being cut off by the shrinking bounds.
      final outgoingToolbar = find.byKey(
        const ValueKey('campus-expanded-toolbar'),
      );
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: outgoingToolbar,
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(fade.opacity.value, lessThan(.5));
      final size = tester.widget<AnimatedSize>(
        find
            .ancestor(of: outgoingToolbar, matching: find.byType(AnimatedSize))
            .first,
      );
      expect(size.clipBehavior, Clip.none);
      // No stale outgoing control can receive a tap during the transition.
      expect(find.byTooltip('Dismiss place').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campus-place-peek')), findsNothing);
      expect(find.text(selectedName), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('campus-compact-peek')))
            .height,
        lessThan(expandedPeek.height),
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('campus-compact-toolbar')))
            .height,
        lessThan(expandedToolbar.height),
      );
      expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isTrue);
      expect(tester.getRect(attribution), attributionRect);
      await screenshot(tester, 'exploring');
      // Staying still doesn't unexpectedly reopen cards over the map.
      await tester.pump(const Duration(seconds: 5));
      expect(find.byTooltip('Expand map controls'), findsOneWidget);
      await tester.tap(find.byTooltip('Expand place preview'));
      await tester.pumpAndSettle();
      expect(find.text(selectedName), findsOneWidget);
      expect(find.byTooltip('Dismiss place'), findsOneWidget);
      expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
      // A bare-map tap also toggles the overlays without losing selection.
      await tester.tapAt(const Offset(195, 300));
      await tester.pump(); // Deliver the map's asynchronous double-tap stream.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand map controls'), findsOneWidget);
      await tester.tapAt(const Offset(195, 300));
      await tester.pump(); // Deliver the map's asynchronous double-tap stream.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text(selectedName), findsOneWidget);
      expect(find.byTooltip('Dismiss place'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

  testWidgets('compact search selects a place and restores its actions', (
    tester,
  ) async {
    final store = await load(tester, dock: true);
    await tester.tap(find.byTooltip('Condense map controls'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('campus-compact-toolbar')),
        matching: find.byIcon(Icons.search),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Breakwater Lodge');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Breakwater Lodge'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('campus-place-peek')), findsOneWidget);
    expect(find.text('Directions'), findsOneWidget);
    expect(tester.widget<RidgeDock>(find.byType(RidgeDock)).compact, isFalse);
    expect(tester.takeException(), isNull);
    await close(tester, store);
  });

  testWidgets('attribution stays at the safe bottom left beneath the dock', (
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
      final original = tester.getRect(credit);
      expect(original.left, 12);
      expect(original.bottom, size.height - 34);
      for (var i = 0; i < 2; i++) {
        final dock = tester.getRect(find.byType(BackdropFilter).first);
        expect(dock.bottom, greaterThan(original.top));
        await tester.tap(
          find.byTooltip(
            i == 0 ? 'Condense map controls' : 'Expand map controls',
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(credit), original);
        expect(tester.takeException(), isNull);
      }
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
        find.byTooltip('Expand map controls'),
        accessible ? findsNothing : findsOneWidget,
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
      await tester.tap(
        find
            .byTooltip(
              i.isEven ? 'Condense map controls' : 'Expand map controls',
            )
            .hitTestable(),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.byTooltip('Dismiss place').hitTestable(), findsOneWidget);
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
      await tester.tap(find.text('All places'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buildings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore campus'));
      await tester.pumpAndSettle();
      expect(find.text('This campus'), findsOneWidget);
      await tester.tap(find.text('Recent'));
      await tester.pumpAndSettle();
      expect(find.text('Start exploring'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester, store);
    },
  );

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
        await tester.tap(find.byTooltip('Dismiss place'));
        await tester.tap(find.text('Where do you need to go?'));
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
