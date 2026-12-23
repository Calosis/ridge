import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';

void resize(WidgetTester tester, Size size, {double left = 0}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = FakeViewPadding(left: left);
  addTearDown(tester.view.reset);
}

Widget app(Widget home) =>
    MaterialApp(theme: ridgeTheme(Brightness.light), home: home);

class Counter extends StatefulWidget {
  const Counter(this.name, {super.key, this.height = 40});

  final String name;
  final double height;

  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => taps++),
    child: ColoredBox(
      color: context.rc.surface,
      child: SizedBox(
        height: widget.height,
        child: Text('${widget.name} $taps'),
      ),
    ),
  );
}

class DetailPage extends StatelessWidget {
  const DetailPage(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => RidgePage(
    title: name,
    children: [
      const TextField(),
      const Counter('taps'),
      TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RidgePage(title: '$name more'),
          ),
        ),
        child: const Text('More'),
      ),
    ],
  );
}

class ListPage extends StatelessWidget {
  const ListPage({super.key});

  @override
  Widget build(BuildContext context) => RidgeListDetail(
    placeholder: const RidgeEmpty(
      title: 'Choose a message',
      message: 'It opens here.',
    ),
    list: Builder(
      builder: (context) => RidgePage(
        title: 'Messages',
        children: [
          for (final name in ['First', 'Second'])
            RidgeRow(
              title: name,
              selected: RidgeListDetail.selected(context) == name,
              subtitle: RidgeListDetail.selected(context) == name
                  ? 'open'
                  : 'closed',
              onTap: () =>
                  RidgeListDetail.open(context, DetailPage(name), id: name),
            ),
        ],
      ),
    ),
  );
}

void main() {
  const phone = Size(400, 860);
  const tablet = Size(1180, 820);

  group('RidgeColumns', () {
    testWidgets('A stretched row grows with an item that gets longer', (
      tester,
    ) async {
      final tall = ValueNotifier(false);
      addTearDown(tall.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ridgeTheme(Brightness.light),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 700,
                child: RidgeColumns(
                  minWidth: 300,
                  stretch: true,
                  children: [
                    ColoredBox(
                      key: const Key('grows'),
                      color: Colors.red,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ValueListenableBuilder(
                            valueListenable: tall,
                            builder: (_, tall, _) =>
                                SizedBox(height: tall ? 200 : 40),
                          ),
                        ],
                      ),
                    ),
                    const ColoredBox(
                      key: Key('beside'),
                      color: Colors.blue,
                      child: SizedBox(height: 80, width: double.infinity),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      double height(String key) => tester.getSize(find.byKey(Key(key))).height;
      expect((height('grows'), height('beside')), (80, 80));
      // Only the inside of one item changes, as when a reply arrives.
      tall.value = true;
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect((height('grows'), height('beside')), (200, 200));
      tall.value = false;
      await tester.pump();
      expect((height('grows'), height('beside')), (80, 80));
    });

    Widget columns({bool flow = false, double text = 1}) => app(
      Scaffold(
        body: SingleChildScrollView(
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(text)),
              child: RidgeColumns(
                flow: flow,
                gap: 10,
                children: const [
                  Counter('a', height: 100),
                  Counter('b'),
                  Counter('c'),
                  Counter('d'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Rect rect(WidgetTester tester, String name) => tester.getRect(
      find.byWidgetPredicate((w) => w is Counter && w.name == name),
    );

    testWidgets('uses as many columns as fit and keeps state', (tester) async {
      resize(tester, phone);
      await tester.pumpWidget(columns());
      expect(rect(tester, 'b').top, 110);
      expect(rect(tester, 'b').width, 400);
      await tester.tap(find.text('b 0'));
      await tester.pump();

      resize(tester, const Size(640, 800));
      await tester.pump();
      expect(rect(tester, 'b').left, 325);
      expect(rect(tester, 'b').height, 100, reason: 'rows share a height');
      expect(rect(tester, 'c').topLeft, const Offset(0, 110));
      expect(find.text('b 1'), findsOneWidget);

      resize(tester, tablet);
      await tester.pump();
      expect(rect(tester, 'c').top, 0);
      expect(rect(tester, 'd').top, 110);
      expect(find.text('b 1'), findsOneWidget);
    });

    testWidgets('fills the shortest column when flowing', (tester) async {
      resize(tester, const Size(640, 800));
      await tester.pumpWidget(columns(flow: true));
      expect(rect(tester, 'b').topLeft, const Offset(325, 0));
      expect(rect(tester, 'c').topLeft, const Offset(325, 50));
      expect(rect(tester, 'd').topLeft, const Offset(325, 100));
      expect(rect(tester, 'b').height, 40);
    });

    testWidgets('gives large text wider columns', (tester) async {
      resize(tester, const Size(640, 800));
      await tester.pumpWidget(columns(text: 1.6));
      expect(rect(tester, 'b').width, 640);
    });
  });

  group('RidgeListDetail', () {
    testWidgets('opens a page on a phone', (tester) async {
      resize(tester, phone);
      await tester.pumpWidget(app(const ListPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();
      expect(find.text('Messages').hitTestable(), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Messages').hitTestable(), findsWidgets);
      expect(find.text('open'), findsNothing);
    });

    testWidgets('opens beside the list on a tablet', (tester) async {
      resize(tester, tablet);
      await tester.pumpWidget(app(const ListPage()));
      await tester.pumpAndSettle();
      expect(find.text('Choose a message'), findsOneWidget);

      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a message'), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(find.text('Messages').hitTestable(), findsWidgets);
      expect(
        tester.getSize(find.byType(DetailPage)).width,
        lessThan(tablet.width - 299),
      );
      // Only the list, which was not pushed from inside the pane, has Back.
      expect(find.byTooltip('Back'), findsOneWidget);

      // Both sides are there for a screen reader, not only the newest route.
      final spoken = <String>[];
      void listen(SemanticsNode node) {
        spoken.add(node.getSemanticsData().label);
        node.visitChildren((child) {
          listen(child);
          return true;
        });
      }

      listen(tester.semantics.find(find.byType(MaterialApp)));
      expect(spoken, contains('Messages'));
      expect(spoken, contains('Back'));
      expect(spoken.any((label) => label.startsWith('Second')), isTrue);
      expect(spoken, contains('More'));

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('First more'), findsWidgets);
      expect(find.byTooltip('Back'), findsNWidgets(2));

      // The system Back leaves the page inside the pane first.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('First more'), findsNothing);
      expect(find.byType(DetailPage), findsOneWidget);

      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(DetailPage, 'More'), findsOneWidget);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('uses a custom transition for a tap on a phone only', (
      tester,
    ) async {
      var built = 0;
      final home = RidgeListDetail(
        placeholder: const SizedBox(),
        list: Builder(
          builder: (context) => TextButton(
            onPressed: () => RidgeListDetail.open(
              context,
              const DetailPage('Letter'),
              route: (builder) {
                built++;
                return PageRouteBuilder<void>(
                  pageBuilder: (context, _, _) => builder(context),
                );
              },
            ),
            child: const Text('Letter row'),
          ),
        ),
      );
      resize(tester, phone);
      await tester.pumpWidget(app(Scaffold(body: home)));
      await tester.tap(find.text('Letter row'));
      await tester.pumpAndSettle();
      expect(built, 1);
      expect(find.byType(DetailPage), findsOneWidget);

      // Moving between the page and the pane is not a tap.
      resize(tester, tablet);
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsOneWidget);
      resize(tester, phone);
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsOneWidget);
      expect(built, 1);
      resize(tester, tablet);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Letter row'));
      await tester.pumpAndSettle();
      expect(built, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the open item when the window changes', (tester) async {
      resize(tester, phone);
      await tester.pumpWidget(app(const ListPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Half an answer');
      await tester.tap(find.text('taps 0'));
      await tester.pump();

      void unchanged() {
        expect(find.text('Half an answer'), findsOneWidget);
        expect(find.text('taps 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      resize(tester, tablet);
      await tester.pumpAndSettle();
      unchanged();
      expect(find.byType(DetailPage), findsOneWidget);
      expect(find.text('Messages').hitTestable(), findsWidgets);
      expect(find.text('open'), findsOneWidget);
      // Choosing the open item again keeps it as it is.
      await tester.tap(find.text('Second').first);
      await tester.pumpAndSettle();
      unchanged();

      resize(tester, phone);
      await tester.pumpAndSettle();
      unchanged();
      // And straight back and forth, faster than the layout settles.
      resize(tester, tablet);
      await tester.pump();
      resize(tester, phone);
      await tester.pump();
      resize(tester, tablet);
      await tester.pump();
      resize(tester, phone);
      await tester.pumpAndSettle();
      unchanged();
      expect(find.byType(DetailPage), findsOneWidget);
      expect(find.text('Messages').hitTestable(), findsNothing);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsNothing);
      expect(find.text('Messages').hitTestable(), findsWidgets);

      resize(tester, tablet);
      await tester.pumpAndSettle();
      expect(find.text('Choose a message'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('A page opened from the item survives a new size too', (
    tester,
  ) async {
    resize(tester, tablet);
    await tester.pumpWidget(app(const ListPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Draft');
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    resize(tester, phone);
    await tester.pumpAndSettle();
    expect(find.text('First more').hitTestable(), findsWidgets);
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Draft').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Back').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Messages').hitTestable(), findsWidgets);
    expect(find.byType(DetailPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('An item can be closed, but only the one that was meant', (
    tester,
  ) async {
    for (final size in [phone, tablet]) {
      resize(tester, size);
      await tester.pumpWidget(app(const ListPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();
      final inside = tester.element(find.text('More'));

      RidgeListDetail.close(inside, id: 'Second');
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsOneWidget, reason: '$size');

      RidgeListDetail.close(inside, id: 'First');
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsNothing, reason: '$size');
      expect(find.text('Messages').hitTestable(), findsWidgets);
      expect(find.text('open'), findsNothing);
      expect(
        find.text('Choose a message'),
        size == tablet ? findsOneWidget : findsNothing,
      );
      // The list still answers after an item was closed over it.
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('An item over the list hides it from a screen reader', (
    tester,
  ) async {
    List<String> spoken() {
      final labels = <String>[];
      void listen(SemanticsNode node) {
        labels.add(node.getSemanticsData().label);
        node.visitChildren((child) {
          listen(child);
          return true;
        });
      }

      listen(tester.semantics.find(find.byType(MaterialApp)));
      return labels;
    }

    resize(tester, phone);
    await tester.pumpWidget(app(const ListPage()));
    await tester.pumpAndSettle();
    expect(spoken(), contains('Messages'));
    await tester.tap(find.text('First'));
    await tester.pumpAndSettle();
    expect(spoken(), isNot(contains('Messages')));
    expect(spoken(), contains('More'));
  });

  testWidgets('An item opened from the placeholder works at every size', (
    tester,
  ) async {
    resize(tester, tablet);
    await tester.pumpWidget(
      app(
        RidgeListDetail(
          list: const RidgePage(title: 'Course', children: [Text('Topics')]),
          placeholder: Builder(
            builder: (context) => RidgePage(
              title: 'Updates',
              children: [
                RidgeButton(
                  label: 'Read',
                  onPressed: () => RidgeListDetail.open(
                    context,
                    const DetailPage('First'),
                    id: 'First',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final size in [tablet, phone]) {
      resize(tester, tablet);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      resize(tester, size);
      await tester.pumpAndSettle();
      await tester.tap(find.text('More').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('First more').hitTestable(), findsWidgets);
      await tester.tap(find.byTooltip('Back').hitTestable().last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back').hitTestable().last);
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsNothing, reason: '$size');
      expect(find.text('Topics').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('A page pushed from the placeholder takes touches on a phone', (
    tester,
  ) async {
    resize(tester, tablet);
    await tester.pumpWidget(
      app(
        RidgeListDetail(
          list: const RidgePage(title: 'Jammie', children: [Text('Routes')]),
          placeholder: Builder(
            builder: (context) => RidgePage(
              title: 'Route 1',
              children: [
                RidgeButton(
                  label: 'Timetable',
                  onPressed: () =>
                      ridgePush<void>(context, const DetailPage('Timetable')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Timetable'));
    await tester.pumpAndSettle();
    resize(tester, phone);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back').hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.byType(DetailPage), findsNothing);
    expect(find.text('Routes').hitTestable(), findsOneWidget);
  });

  testWidgets('A toast shows once over two panes, centred', (tester) async {
    for (final (size, width) in [(phone, 360.0), (tablet, 480.0)]) {
      resize(tester, size);
      await tester.pumpWidget(app(const ListPage()));
      await tester.pumpAndSettle();
      if (size == tablet) {
        await tester.tap(find.text('First'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailPage), findsOneWidget);
      }
      showRidgeToast(tester.element(find.text('Second')), 'Flagged');
      await tester.pumpAndSettle();
      expect(find.text('Flagged'), findsOneWidget, reason: '$size');
      final toast = tester.getRect(
        find
            .descendant(
              of: find.byType(SnackBar),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(toast.center.dx, size.width / 2);
      expect(toast.width, width);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Page content clears a camera cutout on the side', (
    tester,
  ) async {
    resize(tester, const Size(860, 400), left: 130);
    await tester.pumpWidget(
      app(const RidgePage(title: 'Title', children: [Text('Body')])),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Body')).dx, 142);
  });

  testWidgets('Sheets fill a phone and float on a tablet', (tester) async {
    for (final (size, width, gap) in [
      (phone, 400.0, 0.0),
      (tablet, 600.0, 24.0),
    ]) {
      resize(tester, size);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showRidgeSheet<void>(
                  context,
                  title: 'Sheet',
                  builder: (_) => const Text('Inside'),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(RidgeSheet));
      expect(sheet.width, width);
      expect(sheet.center.dx, size.width / 2);
      expect(size.height - sheet.bottom, gap);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(RidgeSheet), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
