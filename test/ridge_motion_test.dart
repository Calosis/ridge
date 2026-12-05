import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/ui/ridge_motion.dart';
import 'package:ridge/theme/ridge_theme.dart';

void main() {
  double opacity(WidgetTester tester, String text) => tester
      .widget<Opacity>(
        find
            .ancestor(of: find.text(text), matching: find.byType(Opacity))
            .first,
      )
      .opacity;
  testWidgets(
    'Offstage entrances wait for activation and replay on tab return',
    (tester) async {
      final active = ValueNotifier(false);
      final revision = ValueNotifier(0);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: ValueListenableBuilder<bool>(
            valueListenable: active,
            builder: (context, value, _) => ValueListenableBuilder<int>(
              valueListenable: revision,
              builder: (context, entry, _) => RidgeMotionScope(
                active: value,
                revision: entry,
                child: const RidgeEntrance(child: Text('Content')),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(opacity(tester, 'Content'), 0);
      active.value = true;
      await tester.pump();
      expect(opacity(tester, 'Content'), 0);
      await tester.pump(const Duration(milliseconds: 180));
      expect(opacity(tester, 'Content'), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(opacity(tester, 'Content'), 1);
      active.value = false;
      await tester.pump();
      active.value = true;
      revision.value++;
      await tester.pump();
      expect(opacity(tester, 'Content'), 0);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      active.dispose();
      revision.dispose();
    },
  );
  testWidgets('Rows cascade with a 35 ms gap instead of appearing together', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: ridgeCascade([const Text('First'), const Text('Second')]),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(opacity(tester, 'First'), greaterThan(0));
    expect(opacity(tester, 'Second'), 0);
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacity(tester, 'Second'), greaterThan(0));
    await tester.pumpAndSettle();
  });
  testWidgets(
    'Reduced motion removes stagger and translation but keeps a short fade',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const RidgeEntrance(order: 7, child: Text('Reduced')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacity(tester, 'Reduced'), closeTo(.5, .05));
      final transform = tester.widget<Transform>(
        find
            .ancestor(
              of: find.text('Reduced'),
              matching: find.byType(Transform),
            )
            .first,
      );
      expect(transform.transform.getTranslation().y, 0);
      await tester.pumpAndSettle();
    },
  );
}
