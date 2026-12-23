import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ridge/features/personal/personal_look.dart';
import 'package:ridge/theme/ridge_theme.dart';

import 'gallery.dart';

/// Printed classes next to pencilled entries, at the sizes of the week grid.
void main() {
  setUpAll(loadGalleryFonts);

  galleryTest('Personal entries look pencilled in', (
    tester,
    brightness,
    look,
  ) async {
    await pumpGallery(tester, const _Swatches(), brightness: brightness);
    await shoot(tester, 'personal-look-$look');
  });
}

class _Swatches extends StatelessWidget {
  const _Swatches();

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget printed(RidgeHue hue, Size size, String title, String venue) =>
        Container(
          width: size.width,
          height: size.height,
          padding: const EdgeInsets.fromLTRB(9, 6, 6, 5),
          decoration: ShapeDecoration(
            color: c.paint(hue).solid,
            shape: ridgeShape(RidgeRadius.tile),
          ),
          child: Text(
            '$title\n$venue',
            overflow: TextOverflow.fade,
            style: context.type.micro.copyWith(color: c.paint(hue).onSolid),
          ),
        );
    Widget pencilled(
      RidgeHue hue,
      Size size,
      String title,
      String venue, {
      bool past = false,
    }) => Container(
      width: size.width,
      height: size.height,
      padding: const EdgeInsets.fromLTRB(9, 6, 6, 5),
      decoration: pencilBlock(context, c.paint(hue), past: past),
      child: Text(
        '$title\n$venue',
        overflow: TextOverflow.fade,
        style: context.type.micro.copyWith(color: past ? c.ink2 : c.ink),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              for (final (hue, title, venue) in const [
                (RidgeHue.atlantic, 'CSC2002S', 'Leslie 2A'),
                (RidgeHue.disa, 'Shift', 'Baxter'),
                (RidgeHue.fynbos, 'Hockey', 'Green Mile'),
                (RidgeHue.restio, 'Study', 'Library'),
              ])
                Row(
                  spacing: 10,
                  children: [
                    printed(hue, const Size(110, 74), title, venue),
                    pencilled(hue, const Size(110, 74), title, venue),
                    pencilled(hue, const Size(56, 74), title, venue),
                    pencilled(hue, const Size(36, 34), title, ''),
                  ],
                ),
              Row(
                spacing: 10,
                children: [
                  pencilled(
                    RidgeHue.protea,
                    const Size(110, 74),
                    'Past entry',
                    'Baxter',
                    past: true,
                  ),
                  pencilled(
                    RidgeHue.protea,
                    const Size(220, 40),
                    'Long and flat',
                    '',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
