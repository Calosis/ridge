import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/app/campus_store.dart';
import 'package:ridge/features/personal/personal_notice.dart';
import 'package:ridge/features/personal/personal_sheets.dart';
import 'package:ridge/features/personal/tasks_page.dart';

import '../support/personal_fixture.dart';
import 'gallery.dart';

/// The student's own entries and tasks. Synthetic data only.
void main() {
  setUpAll(loadGalleryFonts);

  void deviceTest(
    String name,
    Future<CampusStore> Function() open,
    Widget Function(CampusStore store) page,
    Future<void> Function(
      WidgetTester tester,
      BuildContext context,
      CampusStore store,
      String device,
    )
    visit,
  ) {
    for (final MapEntry(key: device, value: spec) in galleryDevices.entries) {
      galleryTest('$name on $device', (tester, brightness, look) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: spec.text > 1);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final store = await open();
        await pumpGallery(
          tester,
          page(store),
          brightness: brightness,
          size: spec.size,
          insets: spec.insets,
          textScale: spec.text,
          builder: clockAt(personalNow),
        );
        final host = tester.element(find.byType(Scaffold).first);
        await visit(tester, host, store, device);
        await tester.pumpAndSettle();
        await shoot(tester, '$name-$device-$look');
      });
    }
  }

  Widget blank(CampusStore _) => const Scaffold(body: SizedBox.expand());

  deviceTest('personal-add', personalStore, blank, (
    tester,
    context,
    store,
    device,
  ) async {
    addPersonalItem(
      context,
      store,
      start: DateTime.utc(2026, 10, 22, 13),
      end: DateTime.utc(2026, 10, 22, 14),
    );
    await tester.pumpAndSettle();
  });

  deviceTest('personal-add-filled', personalStore, blank, (
    tester,
    context,
    store,
    device,
  ) async {
    await store.personal.saveEntry(studyGroup);
    addPersonalItem(
      context,
      store,
      title: 'Shift at the bookshop',
      start: DateTime.utc(2026, 10, 22, 16),
      end: DateTime.utc(2026, 10, 22, 18),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Work'));
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Repeat every week'));
    await tester.tap(find.text('Repeat every week'));
    await tester.pumpAndSettle();
    if (device == 'phone') return;
    await tester.ensureVisible(find.text('Add a reminder'));
  });

  deviceTest('personal-task', personalStore, blank, (
    tester,
    context,
    store,
    device,
  ) async {
    addPersonalItem(
      context,
      store,
      task: true,
      title: 'Read chapter 7 before the lab',
      day: DateTime.utc(2026, 10, 22),
    );
    await tester.pumpAndSettle();
  });

  deviceTest(
    'personal-detail',
    () async {
      final store = await personalStore();
      await store.personal.saveEntries([workShift, studyGroup]);
      return store;
    },
    blank,
    (tester, context, store, device) async {
      openPersonalItem(
        context,
        store,
        device == 'phone' ? 'group@2026-10-22' : 'shift@2026-10-21',
      );
      await tester.pumpAndSettle();
    },
  );

  deviceTest(
    'personal-tasks',
    () async {
      final store = await personalStore();
      await addTasks(store);
      publishCoursework();
      return store;
    },
    (store) => TasksPage(store: store),
    (tester, context, store, device) async {},
  );

  deviceTest(
    'personal-tasks-empty',
    () => personalStore(student: null),
    (store) => TasksPage(store: store),
    (tester, context, store, device) async {
      if (device != 'phone') return;
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();
    },
  );

  deviceTest(
    'personal-notice',
    () async {
      final portal = PersonalPortal();
      final store = await personalStore(portal: portal);
      await store.personal.saveEntries([workShift, studyGroup]);
      await addTasks(store);
      portal.signIn('student-1');
      return store;
    },
    (store) => Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: PersonalNotice(store),
        ),
      ),
    ),
    (tester, context, store, device) async {},
  );

  deviceTest(
    'personal-place',
    () async {
      final store = await personalStore();
      await store.personal.saveEntries([workShift, studyGroup]);
      return store;
    },
    blank,
    (tester, context, store, device) async {
      addPersonalItem(context, store, start: DateTime.utc(2026, 10, 22, 13));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add a place'));
      await tester.tap(find.text('Add a place'));
      await tester.pumpAndSettle();
      if (device == 'small' || device == 'phone') return;
      await tester.enterText(find.byType(EditableText).last, 'li');
      await tester.pumpAndSettle();
    },
  );
}
