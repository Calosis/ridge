import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/ridge_components.dart';
import 'package:ridge/ui/ridge_navigation.dart';

import 'gallery.dart';

void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('components', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      Builder(
        builder: (context) {
          final c = context.rc;
          return RidgePage(
            title: 'Components',
            subtitle: 'Everything a page is made of',
            actions: [
              RidgeRoundButton(
                icon: PhosphorIconsRegular.export,
                label: 'Share',
                onTap: () {},
              ),
            ],
            pinned: RidgeChipBar<int>(
              value: 0,
              values: const {
                0: 'All',
                1: 'Classes',
                2: 'Exams',
                3: 'Tests',
                4: 'Events',
              },
              counts: const {0: 12, 2: 3},
              onChanged: (_) {},
            ),
            children: [
              RidgeCard(
                paint: c.coursePaint('CSC2002S'),
                onTap: () {},
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const RidgeTag('Now', now: true),
                    const SizedBox(height: 14),
                    Text(
                      'Parallel programming',
                      style: context.type.heading.copyWith(
                        color: c.coursePaint('CSC2002S').onSolid,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('10:00', style: RidgeType.figure(38)),
                  ],
                ),
              ),
              RidgeSection('Study', action: 'See all', onAction: () {}),
              RidgeGroup(
                children: [
                  RidgeRow(
                    title: 'Course results',
                    subtitle: 'Marks and transcripts',
                    icon: PhosphorIconsDuotone.exam,
                    color: c.erica,
                    onTap: () {},
                  ),
                  RidgeRow(
                    title: 'Libraries',
                    subtitle: 'Books and study spaces',
                    icon: PhosphorIconsDuotone.books,
                    color: c.kelp,
                    value: '3 loans',
                    onTap: () {},
                  ),
                  RidgeSwitchRow(
                    title: 'Class reminders',
                    subtitle: 'Ten minutes before',
                    icon: PhosphorIconsDuotone.bell,
                    color: c.disa,
                    value: true,
                    onChanged: (_) {},
                  ),
                ],
              ),
              const SizedBox(height: 16),
              RidgeNote(
                'Exam times have not been checked for two days.',
                tone: RidgeTone.caution,
                action: 'Check again',
                onAction: () {},
              ),
              const SizedBox(height: 16),
              RidgeSegment<int>(
                value: 0,
                values: const {0: 'Day', 1: 'Week', 2: 'Month'},
                onChanged: (_) {},
              ),
              const SizedBox(height: 16),
              const RidgeSearchField(hint: 'Route or stop'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  RidgeButton(label: 'Open map', onPressed: () {}),
                  RidgeButton(
                    label: 'Save',
                    icon: PhosphorIconsRegular.bookmarkSimple,
                    variant: RidgeButtonStyle.tonal,
                    onPressed: () {},
                  ),
                  RidgeButton(
                    label: 'Outline',
                    variant: RidgeButtonStyle.outline,
                    onPressed: () {},
                  ),
                  RidgeButton(
                    label: 'Leave group',
                    variant: RidgeButtonStyle.danger,
                    small: true,
                    onPressed: () {},
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final hue in RidgeHue.values)
                    RidgeTag(hue.name, color: c.paint(hue).tone),
                ],
              ),
              const RidgeEmpty(
                title: 'No saved routes',
                message: 'Save a route and it stays at the top of the list.',
              ),
            ],
          );
        },
      ),
      brightness: brightness,
    );
    await shoot(tester, 'components-top-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -60));
    await tester.pumpAndSettle();
    await shoot(tester, 'components-fold-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    await shoot(tester, 'components-scrolled-$look');
  });

  galleryTest('tab header', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      Scaffold(
        body: RidgeDockLayout(
          index: 1,
          onSelect: (_) {},
          onSearch: () {},
          child: RidgePage.tab(
            title: 'Hub',
            subtitle: 'Everything else, in its place',
            actions: [
              RidgeRoundButton(
                icon: PhosphorIconsRegular.pushPin,
                label: 'Edit pins',
                glass: true,
                onTap: () {},
              ),
            ],
            children: [
              for (var i = 0; i < 8; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RidgeCard(
                    child: Text('Card $i', style: context0(tester)),
                  ),
                ),
            ],
          ),
        ),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'components-tab-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await shoot(tester, 'components-tab-folded-$look');
  });

  galleryTest('title control, long title and web frame', (
    tester,
    brightness,
    look,
  ) async {
    var taps = 0;
    await pumpGallery(
      tester,
      RidgePage(
        title: 'Inbox',
        titleTapLabel: 'Inbox, change folder',
        onTitleTap: () => taps++,
        children: [for (var i = 0; i < 20; i++) RidgeRow(title: 'Message $i')],
      ),
      brightness: brightness,
    );
    await tester.tap(find.bySemanticsLabel('Inbox, change folder'));
    expect(taps, 1);
    await shoot(tester, 'components-title-tap-$look');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inbox').last);
    expect(taps, 2);

    const subject =
        'Reminder: the CSC2002S practical test moves to the Scilab on Friday '
        'at 14:00, and everyone who signed up for the early slot must confirm '
        'their attendance before Thursday';
    await pumpGallery(
      tester,
      const RidgePage(
        title: subject,
        longTitle: true,
        children: [Text('Body')],
      ),
      brightness: brightness,
    );
    await shoot(
      tester,
      'components-long-title-$look',
      loose: 'The title of a mail stands on the page, however long it is',
    );

    await pumpGallery(
      tester,
      RidgeWebPage(
        title: 'Sign in to UCT',
        host: 'login.uct.ac.za',
        progress: .4,
        onReload: () {},
        child: const RidgeEmpty(
          title: 'This page did not load',
          message: 'Check your connection, then try again.',
        ),
      ),
      brightness: brightness,
    );
    await shoot(tester, 'components-web-$look');
  });

  galleryTest('tab title control', (tester, brightness, look) async {
    var taps = 0;
    var month = 'September';
    late StateSetter rebuild;
    Widget page() => StatefulBuilder(
      builder: (context, setState) {
        rebuild = setState;
        return RidgePage.tab(
          title: month,
          scrollKey: 'schedule',
          onTitleTap: () => taps++,
          titleTapLabel: '$month, choose a date',
          actions: [
            for (final (icon, label) in [
              (PhosphorIconsRegular.calendarBlank, 'Calendar'),
              (PhosphorIconsRegular.bell, 'Reminders'),
              (PhosphorIconsRegular.exam, 'Exams'),
            ])
              RidgeRoundButton(
                icon: icon,
                label: label,
                glass: true,
                onTap: () {},
              ),
          ],
          children: [for (var i = 0; i < 24; i++) RidgeRow(title: 'Class $i')],
        );
      },
    );
    for (final (name, width) in [('narrow', 320.0), ('phone', 412.0)]) {
      await pumpGallery(
        tester,
        Scaffold(body: page()),
        size: Size(width, 700),
        brightness: brightness,
      );
      await shoot(tester, 'components-tab-title-$name-$look');
      final title = tester.getRect(find.text(month));
      final action = tester.getRect(find.byTooltip('Calendar'));
      expect(title.right, lessThan(action.left), reason: name);
      expect(title.center.dy, closeTo(action.center.dy, 1.5), reason: name);
    }
    await tester.tap(find.text('September'));
    expect(taps, 1);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await shoot(tester, 'components-tab-title-folded-$look');
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));
    final folded = tester.getRect(find.text('September'));
    await tester.tapAt(folded.topLeft + const Offset(8, -6));
    expect(taps, 2, reason: 'the bar above the small title is tappable');

    rebuild(() => month = 'October');
    await tester.pumpAndSettle();
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .pixels,
      offset,
      reason: 'a new month keeps the scroll position',
    );
  });

  galleryTest('sheet', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: RidgeButton(
              label: 'Open',
              onPressed: () => showRidgeSheet<void>(
                context,
                title: 'Parallel programming',
                subtitle: 'CSC2002S · Lecture',
                footer: (context) => RidgeButton(
                  label: 'Find the venue',
                  expand: true,
                  onPressed: () {},
                ),
                builder: (context) => Text(
                  'Wednesday 21 October, 10:00 to 10:45.',
                  style: context.type.body,
                ),
              ),
            ),
          ),
        ),
      ),
      brightness: brightness,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await shoot(tester, 'components-sheet-$look');
  });
}

TextStyle context0(WidgetTester tester) => RidgeType.body;
