import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery/gallery.dart';

const _long =
    'Search for parking in an unmarked parking bay on all campuses. Parking '
    'discs are only valid for the specific vehicle for which the disc has been '
    'purchased, except for student lift clubs. A controlled access area has '
    'been established on the Upper Campus by means of two sets of booms on the '
    'ring road.';

Widget _page(List<Widget> children) =>
    RidgePage(title: 'Park on campus', children: children);

void main() {
  setUpAll(loadGalleryFonts);

  final folds = RidgeFolds([
    const RidgeFold(
      title: 'Blue disc',
      summary: 'Students, except first-years',
      icon: PhosphorIconsDuotone.car,
      open: true,
      child: RidgeProse('Any unmarked bay.'),
    ),
    const RidgeFold(
      title: 'Green disc',
      summary: 'Residences on Upper Campus',
      icon: PhosphorIconsDuotone.car,
      child: RidgeProse('A numbered bay.'),
    ),
  ]);

  testWidgets('A fold opens and closes where it stands', (tester) async {
    await pumpGallery(tester, _page([folds]));
    expect(find.text('Any unmarked bay.'), findsOneWidget);
    expect(find.text('Students, except first-years'), findsNothing);
    expect(find.text('A numbered bay.'), findsNothing);

    await tester.tap(find.text('Green disc'));
    await tester.pumpAndSettle();
    expect(find.text('A numbered bay.'), findsOneWidget);
    expect(find.text('Any unmarked bay.'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Green disc')),
      isSemantics(isButton: true, isHeader: true, isExpanded: true),
    );

    await tester.tap(find.text('Blue disc'));
    await tester.pumpAndSettle();
    expect(find.text('Any unmarked bay.'), findsNothing);
    expect(find.text('Students, except first-years'), findsOneWidget);
  });

  testWidgets('Long text shows its beginning and the rest on request', (
    tester,
  ) async {
    await pumpGallery(
      tester,
      _page([
        RidgeReading(child: RidgeProse([_long, _long, _long].join('\n\n'))),
      ]),
    );
    final card = find.byType(RidgeCard);
    final short = tester.getSize(card).height;
    expect(short, lessThan(260));
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(tester.getSize(card).height, greaterThan(short * 1.6));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(tester.getSize(card).height, short);
  });

  testWidgets('Short text, and text somebody came for, has no button', (
    tester,
  ) async {
    await pumpGallery(
      tester,
      _page([
        const RidgeReading(child: RidgeProse('Any unmarked bay.')),
        RidgeReading(
          folds: false,
          child: RidgeProse([_long, _long].join('\n\n')),
        ),
      ]),
    );
    expect(find.text('Read more'), findsNothing);
  });

  testWidgets('A fact is read as one thing and can be tapped', (tester) async {
    var calls = 0;
    await pumpGallery(
      tester,
      _page([
        RidgeFacts([
          const RidgeFact(label: 'Cost', value: 'R120'),
          RidgeFact(
            label: 'Call',
            value: '021 000 0000',
            icon: PhosphorIconsDuotone.phone,
            onTap: () => calls++,
          ),
        ]),
      ]),
    );
    expect(
      tester.getSemantics(find.text('R120')),
      isSemantics(label: 'Cost\nR120'),
    );
    await tester.tap(find.text('021 000 0000'));
    expect(calls, 1);
  });

  testWidgets('A price stays in view, and a long fact gets the full width', (
    tester,
  ) async {
    await pumpGallery(
      tester,
      _page([
        const RidgeFacts([
          RidgeFact(label: 'Cost', value: 'R120'),
          RidgeFact(
            label: 'Open',
            value: 'Monday to Friday 08:30 to 16:00, Thursday from 09:30',
            wide: true,
          ),
          RidgeFact(label: 'Call', value: '021 000 0000'),
        ]),
        const RidgeFolds([
          RidgeFold(
            title: 'Lost card',
            value: 'R120',
            leading: SizedBox.square(dimension: 36, key: Key('disc')),
            child: RidgeProse('Pay first.'),
          ),
        ]),
      ]),
    );
    expect(
      tester.getTopLeft(find.text('Open')).dy,
      greaterThan(tester.getTopLeft(find.text('Call')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Call')).dy,
      tester.getTopLeft(find.text('Cost')).dy,
    );
    expect(find.byKey(const Key('disc')), findsOneWidget);
    expect(find.text('R120'), findsNWidgets(2));
    await tester.tap(find.text('Lost card'));
    await tester.pumpAndSettle();
    expect(find.text('R120'), findsNWidgets(2));
  });

  testWidgets('A long list stands on one surface and is built as it scrolls', (
    tester,
  ) async {
    final built = <int>{};
    await pumpGallery(
      tester,
      RidgePage(
        title: 'Services',
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: RidgeSliverGroup(
              itemCount: 400,
              itemBuilder: (_, index) {
                built.add(index);
                return RidgeRow(title: 'Row $index', subtitle: _long);
              },
            ),
          ),
        ],
      ),
    );
    expect(built.length, lessThan(40));
    expect(looseText(tester), isEmpty);
  });

  group('Rows of a long list', () {
    double shown(WidgetTester tester, String text) => tester
        .widgetList<Opacity>(
          find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
        )
        .fold(1, (all, one) => all * one.opacity);

    Widget list(List<String> names, {ScrollController? controller}) =>
        CustomScrollView(
          controller: controller,
          slivers: [
            RidgeSliverGroup(
              itemCount: names.length,
              findChildIndex: (key) =>
                  switch (names.indexOf((key as ValueKey<String>).value)) {
                    -1 => null,
                    final index => index,
                  },
              itemBuilder: (_, index) =>
                  _Counter(names[index], key: ValueKey(names[index])),
            ),
          ],
        );

    testWidgets('arrive once, not again after scrolling back', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final names = [for (var i = 0; i < 200; i++) 'Row $i'];
      await tester.pumpWidget(_bare(list(names, controller: controller)));
      expect(shown(tester, 'Row 0: 0'), 0);
      await tester.pumpAndSettle();
      expect(shown(tester, 'Row 0: 0'), 1);

      controller.jumpTo(5000);
      await tester.pump();
      expect(find.text('Row 0: 0'), findsNothing);
      controller.jumpTo(0);
      await tester.pump();
      expect(shown(tester, 'Row 0: 0'), 1);
    });

    testWidgets('keep their state when one is added above', (tester) async {
      await tester.pumpWidget(_bare(list(['a', 'b'])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('b: 0'));
      await tester.pump();
      expect(find.byKey(const ValueKey('b')), findsOneWidget);

      await tester.pumpWidget(_bare(list(['new', 'a', 'b'])));
      await tester.pump();
      expect(find.text('b: 1'), findsOneWidget);
      expect(find.text('new: 0'), findsOneWidget);
    });
  });

  testWidgets('Loose text is found on the page and not on a surface', (
    tester,
  ) async {
    await pumpGallery(
      tester,
      _page([
        const RidgeProse(_long),
        const RidgeReading(child: RidgeProse(_long)),
        const RidgeNote(_long),
      ]),
    );
    expect(looseText(tester), hasLength(1));
  });

  galleryDeviceTest(
    'guide-pieces',
    () => _page([
      RidgeFacts([
        const RidgeFact(
          label: 'Who',
          value: 'Second year and up',
          icon: PhosphorIconsDuotone.student,
        ),
        const RidgeFact(
          label: 'Cost',
          value: 'An annual fee',
          icon: PhosphorIconsDuotone.coins,
        ),
        RidgeFact(
          label: 'Where',
          value: 'Traffic Administration',
          icon: PhosphorIconsDuotone.mapPin,
          onTap: () {},
        ),
        RidgeFact(
          label: 'Call',
          value: '021 000 0000',
          icon: PhosphorIconsDuotone.phone,
          onTap: () {},
        ),
      ]),
      const RidgeSection('Which disc?'),
      folds,
      const RidgeSection('Good to know'),
      RidgeReading(child: RidgeProse([_long, _long].join('\n\n'))),
    ]),
  );
}

Widget _bare(Widget child) => MaterialApp(
  theme: ridgeTheme(Brightness.light),
  home: Scaffold(body: child),
);

/// A row with something to lose.
class _Counter extends StatefulWidget {
  const _Counter(this.name, {super.key});

  final String name;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => RidgeRow(
    title: '${widget.name}: $taps',
    onTap: () => setState(() => taps++),
  );
}
