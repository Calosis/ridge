import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/features/campus/live_campus_page.dart';
import 'package:ridge/features/hub/hub_page.dart';
import 'package:ridge/features/schedule/schedule_page.dart';
import 'package:ridge/features/today/today_page.dart';
import 'package:ridge/main.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/ui/campus_landscape.dart' show RidgeLoader;
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

import 'support/campus_snapshots.dart';

/// A phone that takes its time to read what Ridge has saved.
class _SlowPreferences extends InMemorySharedPreferencesStore {
  _SlowPreferences(super.data) : super.withData();

  /// Made when it is first needed, so that it belongs to real time.
  late final read = Completer<void>();

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    await read.future;
    return super.getAllWithParameters(parameters);
  }
}

/// What Ridge does between a tap on its icon and the first page.
void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  useCampusSnapshots();
  setUp(() {
    for (final (name, reply) in const [
      ('ridge/session', null),
      ('plugins.flutter.io/path_provider', '/tmp/ridge-start-map-cache'),
    ]) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, (_) async => reply);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
  });

  testWidgets('the account and the preferences are read side by side', (
    tester,
  ) async {
    const storage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final asked = <Object?>[];
    messenger.setMockMethodCallHandler(storage, (call) async {
      asked.add((call.arguments as Map)['key']);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(storage, null));
    final saved = _SlowPreferences({'flutter.ridgeWelcomed': true});
    final before = SharedPreferencesStorePlatform.instance;
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = saved;
    addTearDown(() {
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = before;
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(const CampusBootstrap());
      await pumpEventQueue();
      expect(asked, contains('uct.account.v1'));
      expect(find.byType(RidgeApp), findsNothing);

      saved.read.complete();
      await tester
          .widget<FutureBuilder<CampusStore>>(
            find.byType(FutureBuilder<CampusStore>),
          )
          .future!;
    });
    await tester.pump();
    final store = tester.widget<RidgeApp>(find.byType(RidgeApp)).store;
    expect(asked.where((key) => key == 'uct.account.v1'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    await tester.pump(const Duration(minutes: 1));
  });

  group('the start screen of the phone', () {
    late _SlowPreferences saved;

    /// Opens Ridge as a phone does, before anything was drawn.
    Future<void> start(
      WidgetTester tester, {
      Size page = const Size(400, 900),
    }) {
      saved = _SlowPreferences({'flutter.ridgeWelcomed': true});
      final before = SharedPreferencesStorePlatform.instance;
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = saved;
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = page
        ..display.size = const Size(400, 900);
      addTearDown(() {
        tester.view
          ..reset()
          ..display.reset();
        SharedPreferences.resetStatic();
        SharedPreferencesStorePlatform.instance = before;
      });
      tester.binding.resetFirstFrameSent();
      return tester.runAsync(() async {
        await tester.pumpWidget(const CampusBootstrap());
        await pumpEventQueue();
      });
    }

    /// The preferences arrive, and Ridge opens.
    Future<void> open(WidgetTester tester) async {
      await tester.runAsync(() async {
        saved.read.complete();
        await tester
            .widget<FutureBuilder<CampusStore>>(
              find.byType(FutureBuilder<CampusStore>),
            )
            .future!;
      });
      await tester.pump();
    }

    /// Time passes on the phone, also for what reads a file.
    Future<void> wait(WidgetTester tester, int milliseconds) async {
      await tester.runAsync(
        () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
      );
      await tester.pump();
    }

    Future<void> close(WidgetTester tester) async {
      final store = tester.widget<RidgeApp>(find.byType(RidgeApp)).store;
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.pump(const Duration(minutes: 1));
    }

    testWidgets('stays until the first page is there', (tester) async {
      await start(tester);
      expect(tester.binding.sendFramesToEngine, isFalse);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(RidgeLoader), findsNothing);

      await open(tester);
      expect(tester.binding.sendFramesToEngine, isTrue);
      expect(find.byType(TodayPage), findsOneWidget);
      await close(tester);
    });

    testWidgets('hands its mark over when the start takes longer', (
      tester,
    ) async {
      await start(tester);
      await wait(tester, 1300);
      expect(tester.binding.sendFramesToEngine, isTrue);
      final mark = tester.getRect(find.byType(Image));
      expect(mark, const Rect.fromLTWH(120, 370, 160, 160));
      final picture = tester.widget<RawImage>(find.byType(RawImage)).image;
      expect(picture, isNotNull, reason: 'the mark must not blink');
      final line = tester.getRect(find.byType(RidgeLoader));
      expect(line.top, greaterThan(mark.bottom));
      expect(line.center.dx, mark.center.dx);

      await open(tester);
      expect(find.byType(TodayPage), findsOneWidget);
      await close(tester);
    });

    testWidgets('has its mark in the same place above a navigation bar', (
      tester,
    ) async {
      await start(tester, page: const Size(400, 852));
      await wait(tester, 1300);
      expect(tester.getCenter(find.byType(Image)), const Offset(200, 450));
      await open(tester);
      await close(tester);
    });
  });

  group('Today comes first', () {
    late CampusStore store;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'ridgeWelcomed': true});
      http.Client client() => MockClient((_) async => http.Response('', 503));
      store = CampusStore(
        await SharedPreferences.getInstance(),
        client: client(),
        live: LiveData(client: client(), storage: LiveStorage.memory()),
        portal: StudentPortal(client: client(), cookieReader: () async => ''),
      );
      await tester.runAsync(store.load);
      await tester.pumpWidget(RidgeApp(store: store));
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      await tester.pump(const Duration(minutes: 1));
    }

    Finder page(Type type) => find.byType(type, skipOffstage: false);

    testWidgets('and the pages behind it follow by themselves', (tester) async {
      await open(tester);
      expect(find.byType(TodayPage), findsOneWidget);
      expect(page(SchedulePage), findsNothing);
      expect(page(HubPage), findsNothing);
      expect(page(LiveCampusPage), findsNothing);

      // Also when something on Today never comes to rest.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(page(SchedulePage), findsOneWidget);
      expect(page(HubPage), findsOneWidget);
      expect(page(LiveCampusPage), findsOneWidget);
      expect(find.byType(TodayPage), findsOneWidget);
      await close(tester);
    });

    testWidgets('and whoever is quicker gets their page at once', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^Hub')).last);
      await tester.pump();
      expect(find.byType(HubPage), findsOneWidget);
      expect(page(LiveCampusPage), findsNothing);
      await close(tester);
    });
  });
}
