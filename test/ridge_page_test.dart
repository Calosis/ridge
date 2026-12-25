import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/campus_landscape.dart';
import 'package:ridge/ui/landscape/landscape_clock.dart';
import 'package:ridge/ui/ridge_components.dart';

void main() {
  testWidgets('What is pinned under a tab header survives scrolling', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Material(
          child: RidgePage.tab(
            title: 'Hub',
            pinned: const TextField(),
            children: [for (var i = 0; i < 40; i++) Text('Row $i')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'library');
    final field = tester.state(find.byType(TextField));

    for (final offset in const [Offset(0, -500), Offset(0, 900)]) {
      await tester.drag(find.byType(CustomScrollView), offset);
      await tester.pumpAndSettle();
      expect(find.text('library'), findsOneWidget);
      expect(tester.state(find.byType(TextField)), same(field));
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode,
        isA<FocusNode>().having((node) => node.hasFocus, 'has focus', isTrue),
      );
    }
  });

  testWidgets('Chips start at the first one after a trip down the page', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: RidgePage(
          title: 'Updates',
          children: [
            RidgeChipBar<int>(
              value: 0,
              values: {for (var i = 0; i < 12; i++) i: 'Filter $i'},
              onChanged: (_) {},
            ),
            for (var i = 0; i < 60; i++)
              SizedBox(height: 60, child: Text('Row $i')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = tester.getTopLeft(find.text('Filter 0')).dx;
    final page = find.byType(CustomScrollView);
    for (var i = 0; i < 4; i++) {
      await tester.drag(page, const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(find.text('Filter 0'), findsNothing);
    // In small steps, so that the bar is built again before the page is back
    // at the top.
    for (var i = 0; i < 24; i++) {
      await tester.drag(page, const Offset(0, 120));
      await tester.pumpAndSettle();
    }
    expect(tester.getTopLeft(find.text('Filter 0')).dx, first);
  });

  testWidgets('A bar that appears after loading leaves the page alone', (
    tester,
  ) async {
    late StateSetter change;
    var loaded = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: StatefulBuilder(
          builder: (context, setState) {
            change = setState;
            return RidgePage(
              title: 'Message',
              bottomBar: loaded
                  ? const RidgeActionBar(child: Text('Reply'))
                  : null,
              children: const [TextField()],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'note');
    final field = tester.state(find.byType(TextField));

    change(() => loaded = true);
    await tester.pumpAndSettle();
    expect(find.text('Reply'), findsOneWidget);
    expect(tester.state(find.byType(TextField)), same(field));
  });

  testWidgets('A header can be drawn at any height between its two', (
    tester,
  ) async {
    late RidgeHeaderFold fold;
    var height = double.infinity;
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              fold = const RidgeHeader(
                title: 'Computer Science',
                subtitle: 'CSC2002S',
              ).foldOf(context);
              return Column(
                children: [
                  KeyedSubtree(
                    key: const Key('header'),
                    child: fold.at(context, height),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    double shown() => tester.getSize(find.byKey(const Key('header'))).height;
    expect(shown(), fold.open);
    expect(fold.folded, lessThan(fold.open));
    for (final (wanted, expected) in [
      ((fold.open + fold.folded) / 2, (fold.open + fold.folded) / 2),
      (0.0, fold.folded),
    ]) {
      change(() => height = wanted);
      await tester.pump();
      expect(shown(), expected);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Rows that know their width are not built again by scrolling', (
    tester,
  ) async {
    var built = 0;
    Widget page(double width) => MaterialApp(
      theme: ridgeTheme(Brightness.light),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: CustomScrollView(
            slivers: [
              RidgeSliverRoom(
                builder: (context, room) => SliverList.builder(
                  itemCount: 3,
                  itemBuilder: (context, i) {
                    built++;
                    return SizedBox(height: 400, child: Text('${room.width}'));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(300));
    expect(find.text('300.0'), findsWidgets);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(SizedBox).last).dy, isNot(800));
    expect(built, 3);

    await tester.pumpWidget(page(200));
    expect(find.text('300.0'), findsNothing);
    expect(find.text('200.0'), findsWidgets);
  });

  testWidgets('The landscape rests while a folded tab header covers it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ridgeTheme(Brightness.light),
        home: Material(
          child: RidgePage.tab(
            title: 'Hub',
            children: [for (var i = 0; i < 80; i++) Text('Row $i')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(LandscapeClock.instance.runs, isTrue);
    final landscape = tester.state(find.byType(CampusLandscape));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(LandscapeClock.instance.runs, isFalse);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(LandscapeClock.instance.runs, isTrue);
    expect(tester.state(find.byType(CampusLandscape)), same(landscape));
  });
}
