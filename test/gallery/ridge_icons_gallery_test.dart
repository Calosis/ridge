import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:ridge/theme/ridge_theme.dart';
import 'package:ridge/ui/landscape/icons/icon_painter.dart';
import 'package:ridge/ui/ridge_components.dart';

import 'gallery.dart';

/// One for each picture, under the first icon that it stands for.
final _icons = {
  for (final MapEntry(key: icon, value: painting)
      in paintedIcons.entries.toList().reversed)
    painting: icon,
}.values.toList().reversed.toList();

void main() {
  setUpAll(loadGalleryFonts);

  for (final (name, size, solid) in const [
    ('small', 38.0, false),
    ('small-solid', 38.0, true),
    ('large', 84.0, false),
    ('large-solid', 84.0, true),
  ]) {
    galleryTest('every painted icon, $name', (tester, brightness, look) async {
      await pumpGallery(
        tester,
        Builder(
          builder: (context) => Scaffold(
            backgroundColor: context.rc.surface,
            body: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Wrap(
                spacing: size * .25,
                runSpacing: size * .25,
                children: [
                  for (final (i, icon) in _icons.indexed)
                    if (context.rc.paint(RidgeHue.values[i % 7])
                        case final paint)
                      RidgeGlyph(
                        icon,
                        size: size,
                        color: paint.tone,
                        solid: solid ? paint : null,
                      ),
                ],
              ),
            ),
          ),
        ),
        brightness: brightness,
        size: size > 50 ? const Size(1080, 1400) : const Size(560, 520),
      );
      await shoot(tester, 'icons-$name-$look');
    });
  }

  galleryTest('rows with painted icons', (tester, brightness, look) async {
    await pumpGallery(
      tester,
      Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.rc.canvas,
          body: ListView(
            padding: const EdgeInsets.all(RidgeSpace.l),
            children: [
              RidgeGroup(
                children: [
                  for (final (i, (icon, title, line)) in _rows.indexed)
                    RidgeRow(
                      icon: icon,
                      color: context.rc.paint(RidgeHue.values[i % 7]).tone,
                      title: title,
                      subtitle: line,
                      onTap: () {},
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      brightness: brightness,
      size: const Size(390, 920),
    );
    await shoot(tester, 'icons-rows-$look');
  });
}

/// A long page, to see whether twelve pictures under each other stay calm.
const _rows = [
  (PhosphorIconsDuotone.megaphoneSimple, 'Announcements', 'Two new'),
  (PhosphorIconsDuotone.files, 'Content', 'Notes and slides'),
  (PhosphorIconsDuotone.notePencil, 'Assignments', 'One to hand in'),
  (PhosphorIconsDuotone.chartBar, 'Grades', 'Class marks'),
  (PhosphorIconsDuotone.chatsCircle, 'Discussions', 'Three topics'),
  (PhosphorIconsDuotone.usersThree, 'Class list', 'Everybody'),
  (PhosphorIconsDuotone.calendarDots, 'Calendar', 'This week'),
  (PhosphorIconsDuotone.mapPin, 'Venue', 'Snape LT1'),
  (PhosphorIconsDuotone.filePdf, 'Course outline', 'PDF'),
  (PhosphorIconsDuotone.books, 'Reading list', 'At the library'),
  (PhosphorIconsDuotone.bell, 'Reminders', 'On'),
  (PhosphorIconsDuotone.lifebuoy, 'Help', 'Ask the convenor'),
];
