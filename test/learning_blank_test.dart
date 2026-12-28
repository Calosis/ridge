import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/features/amathuba/learning_blank.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/places/place_scene.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget blank, {
    double text = 1,
  }) async {
    tester.view
      ..physicalSize = const Size(320, 700)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(body: SingleChildScrollView(child: blank)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('Every place is drawn, and only its words are read out', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final place in LearningPlace.values) {
      await show(
        tester,
        LearningBlank(
          title: 'Nothing here yet',
          message: 'It shows up here later.',
          place: place,
        ),
        text: 2,
      );
      expect(tester.widget<PlaceScene>(find.byType(PlaceScene)).place, place);
      expect(
        find.descendant(
          of: find.byType(PlaceScene),
          matching: find.bySemanticsLabel(RegExp('.')),
        ),
        findsNothing,
      );
      expect(find.text('Nothing here yet'), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('A page that didn’t load is no empty page', (tester) async {
    var tries = 0;
    await show(
      tester,
      LearningBlank.failed(
        'Amathuba isn’t answering right now.',
        onRetry: () => tries++,
      ),
    );
    expect(
      tester.widget<PlaceScene>(find.byType(PlaceScene)).place,
      LearningPlace.failed,
    );
    await tester.tap(find.text('Try again'));
    expect(tries, 1);
  });

  testWidgets('An icon that has a place gets it, and no wrong one is guessed', (
    tester,
  ) async {
    Widget blank(IconData? icon) => LearningBlank(
      title: 'No courses match',
      message: 'Try another word.',
      icon: icon,
    );
    await show(tester, blank(PhosphorIconsRegular.magnifyingGlass));
    expect(
      tester.widget<PlaceScene>(find.byType(PlaceScene)).place,
      LearningPlace.search,
    );
    await show(tester, blank(null));
    expect(find.byType(PlaceScene), findsNothing);
  });
}
