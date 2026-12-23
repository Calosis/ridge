import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_skeleton.dart';

import 'gallery.dart';

const _names = ['Naledi Example', 'UCT Libraries', 'Thandi Sample'];

class _Tab extends StatelessWidget {
  const _Tab();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: RidgePage.tab(
      title: 'Hub',
      maxWidth: RidgeSpace.maxWide,
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.magnifyingGlass,
          label: 'Search',
          glass: true,
          onTap: () {},
        ),
      ],
      children: [
        RidgeColumns(
          flow: true,
          gap: RidgeSpace.xl,
          runGap: 0,
          children: [
            for (final (title, rows) in [
              ('Study', 4),
              ('Money and careers', 2),
              ('Campus life', 3),
              ('Support', 3),
            ])
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RidgeSection(title),
                  RidgeGroup(
                    children: [
                      for (var i = 0; i < rows; i++)
                        RidgeRow(
                          title: 'Service ${i + 1}',
                          subtitle: 'What it is for',
                          onTap: () {},
                        ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ],
    ),
  );
}

class _Messages extends StatelessWidget {
  const _Messages();

  @override
  Widget build(BuildContext context) => RidgeListDetail(
    placeholder: const Center(
      child: RidgeEmpty(
        title: 'Nothing open',
        message: 'Choose a message to read it here.',
      ),
    ),
    list: Builder(
      builder: (context) => RidgePage(
        title: 'Inbox',
        children: [
          for (final name in _names)
            RidgeRow(
              title: name,
              subtitle: 'The practical test moves to the Scilab',
              selected: RidgeListDetail.selected(context) == name,
              onTap: () => RidgeListDetail.open(
                context,
                RidgePage(
                  title: 'The practical test moves to the Scilab',
                  longTitle: true,
                  paint: context.rc.coursePaint(name),
                  seed: name,
                  header: RidgeByline(name: name, detail: 'Friday, 09:12'),
                  children: const [
                    SizedBox(height: RidgeSpace.m),
                    RidgeProse(
                      'Bring your student card, and be there ten minutes '
                      'before the test starts.\n\nThe late Jammie leaves from '
                      'the North Stop.',
                    ),
                  ],
                ),
                id: name,
              ),
            ),
        ],
      ),
    ),
  );
}

void main() {
  setUpAll(loadGalleryFonts);

  galleryDeviceTest('adaptive-tab', () => const _Tab());
  galleryDeviceTest(
    'adaptive-messages',
    () => const _Messages(),
    visit: (tester, device) async {
      await tester.tap(find.text(_names.first));
      await tester.pumpAndSettle();
    },
  );

  galleryTest('two panes', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      const _Messages(),
      brightness: brightness,
      size: const Size(1100, 700),
    );
    await shoot(tester, 'adaptive-empty-pane-$look');
    await tester.tap(find.text(_names[1]));
    await tester.pumpAndSettle();
    showRidgeToast(
      tester.element(find.text(_names[1]).first),
      'Flagged',
      icon: PhosphorIconsFill.flag,
      action: 'Undo',
      onAction: () {},
    );
    await tester.pumpAndSettle();
    await shoot(tester, 'adaptive-toast-$look');
  });

  galleryTest('loading', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      const RidgePage(
        title: 'Loading',
        children: [
          RidgeSkeleton(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                SkeletonBlock(width: 180, height: 20),
                SkeletonBlock(height: 14),
                RidgeCard(child: SkeletonBlock(height: 60)),
              ],
            ),
          ),
        ],
      ),
      size: const Size(412, 420),
      brightness: brightness,
      // The shimmer runs for as long as something loads.
      settle: false,
    );
    await shoot(tester, 'adaptive-loading-$look');
  });
}
