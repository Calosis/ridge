import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

void main() {
  testWidgets('The action bar lines up with the page beside a camera', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(700, 412)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(left: 60, right: 60);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: const RidgePage(
          title: 'Reply',
          bottomBar: RidgeActionBar(
            child: SizedBox(key: Key('bar'), height: 48),
          ),
          children: [
            SizedBox(key: Key('page'), width: double.infinity, height: 48),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byKey(const Key('bar')));
    final page = tester.getRect(find.byKey(const Key('page')));
    expect((bar.left, bar.right), (page.left, page.right));
  });
}
