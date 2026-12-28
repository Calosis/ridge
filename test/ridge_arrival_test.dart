import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_skeleton.dart';

const _old = Color(0xffff0000), _new = Color(0xff0000ff);

Widget _box(Color color, double height, [Key? key]) =>
    Container(key: key, height: height, color: color);

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget Function() build, {
    bool still = false,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          disableAnimations: still,
        ),
        child: Material(child: build()),
      ),
    ),
  );

  Widget page(Object? stamp, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeArrival(stamp: stamp, child: child),
      const SizedBox(key: Key('below'), height: 10),
    ],
  );

  double below(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const Key('below'))).dy;

  testWidgets('what is below moves along instead of jumping', (tester) async {
    await pump(tester, () => page(null, _box(_old, 100)));
    expect(below(tester), 100);

    await pump(tester, () => page('a', _box(_new, 300)));
    expect(below(tester), 100, reason: 'nothing jumps in the first frame');

    var last = 100.0;
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      expect(below(tester), greaterThan(last));
      expect(below(tester), lessThan(300));
      last = below(tester);
    }
    await tester.pumpAndSettle();
    expect(below(tester), 300);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the same stamp changes in place', (tester) async {
    await pump(tester, () => page('a', _box(_old, 100)));
    await pump(tester, () => page('a', _box(_new, 300)));
    expect(below(tester), 300);
  });

  testWidgets('without motion nothing travels', (tester) async {
    await pump(tester, () => page(null, _box(_old, 100)), still: true);
    await pump(tester, () => page('a', _box(_new, 300)), still: true);
    expect(below(tester), 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tab in the background has nothing to show', (tester) async {
    Widget hidden(Object? stamp, Widget child) =>
        TickerMode(enabled: false, child: page(stamp, child));
    await pump(tester, () => hidden(null, _box(_old, 100)));
    await pump(tester, () => hidden('a', _box(_new, 300)));
    expect(below(tester), 300);
  });

  testWidgets('it can change again on the way and be thrown away', (
    tester,
  ) async {
    const key = ValueKey('same row');
    await pump(tester, () => page(null, _box(_old, 100, key)));
    await pump(tester, () => page('a', _box(_new, 300, key)));
    await tester.pump(const Duration(milliseconds: 100));
    await pump(tester, () => page('b', _box(_old, 50, key)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(key), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('a placeholder in a page fades into the content', (tester) async {
    Widget list(List<Widget> children) =>
        ListView(children: ridgeCascade(children));
    await pump(
      tester,
      () => list(const [RidgeSkeleton(child: SkeletonBlock(height: 200))]),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await pump(tester, () => list([const Text('one'), const Text('two')]));

    final slot = find.ancestor(
      of: find.text('one'),
      matching: find.byType(RidgeArrival),
    );
    // Its own height at once: the rest of the page comes in with it.
    expect(tester.getSize(slot).height, lessThan(100));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('two'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
