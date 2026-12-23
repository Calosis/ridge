import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/campus/uct_content.dart';
import '../../theme/ridge_theme.dart';
import 'campus_explorer.dart';

/// What a place is. Each kind has one pigment and one glyph, shared by its
/// filter, its pin, its share of a cluster and its row in the list.
enum CampusKind {
  building(RidgeHue.atlantic, PhosphorIconsFill.buildings, 'Building'),
  lab(RidgeHue.erica, PhosphorIconsFill.desktop, 'Computer lab'),
  residence(RidgeHue.protea, PhosphorIconsFill.houseLine, 'Residence'),
  parking(RidgeHue.restio, null, 'Parking'),
  medical(RidgeHue.disa, PhosphorIconsFill.firstAid, 'Medical'),
  stop(RidgeHue.fynbos, PhosphorIconsFill.bus, 'Jammie stop'),
  other(RidgeHue.kelp, PhosphorIconsFill.mapPin, 'Place');

  const CampusKind(this.hue, this.icon, this.label);

  final RidgeHue hue;

  /// Parking has no icon: it is the letter P, as on every road sign.
  final IconData? icon;
  final String label;

  static CampusKind of(String? categories) {
    final text = (categories ?? '').toLowerCase();
    if (text.contains('shuttle') || text.contains('jammie')) return stop;
    if (text.contains('lab')) return lab;
    if (text.contains('parking')) return parking;
    if (text.contains('housing') || text.contains('residence')) {
      return residence;
    }
    if (text.contains('medical')) return medical;
    if (text.contains('building')) return building;
    return other;
  }
}

extension CampusKinds on CampusExplorer {
  CampusKind kindOf(CampusPosition place) =>
      CampusKind.of(categoriesOf(place).map((c) => c.name).join(' '));
}

extension CampusMapKinds on UctMap {
  /// The filter of this campus for [kind], where it has any such places.
  CampusCategory? categoryOf(CampusKind kind) => categories
      .where((c) => c.positionIds.isNotEmpty && CampusKind.of(c.name) == kind)
      .firstOrNull;

  /// The filter of this campus that shows what [other] shows on another one.
  CampusCategory? categoryLike(CampusCategory other) {
    final same = categories
        .where((c) => c.positionIds.isNotEmpty && c.name == other.name)
        .firstOrNull;
    final kind = CampusKind.of(other.name);
    return same ?? (kind == CampusKind.other ? null : categoryOf(kind));
  }
}

/// "Upper Campus". A place on no campus in particular stays "UCT campus".
String shortCampusName(String name) =>
    name == 'UCT campus' ? name : name.replaceFirst('UCT ', '');

String shortCategoryName(String name) => switch (name) {
  'Student Housing - Residences' => 'Residences',
  'Medical Facilities' => 'Medical',
  _ => name,
};

/// The white glyph of a kind, for use on its pigment.
class KindGlyph extends StatelessWidget {
  const KindGlyph(this.kind, {super.key, required this.size, this.color});

  final CampusKind kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.rc.paint(kind.hue).onSolid;
    return ExcludeSemantics(
      child: kind.icon == null
          ? SizedBox.square(
              dimension: size,
              child: FittedBox(
                child: Text(
                  'P',
                  textScaler: TextScaler.noScaling,
                  style: RidgeType.figure(16, color: color),
                ),
              ),
            )
          : Icon(kind.icon, size: size, color: color),
    );
  }
}

/// A pin without its map: the leading mark of rows, chips and the preview.
/// Places are round, transport is square, exactly as on the map.
class KindMark extends StatelessWidget {
  const KindMark(this.kind, {super.key, this.size = 34, this.hollow = false});

  final CampusKind kind;
  final double size;

  /// An approximate position rather than a published one.
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(kind.hue);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: hollow ? context.rc.raised : paint.solid,
        shape: ridgeShape(
          kind == CampusKind.stop ? size * .3 : size / 2,
          side: hollow
              ? BorderSide(color: paint.tone, width: size * .06)
              : BorderSide.none,
        ),
      ),
      child: KindGlyph(
        kind,
        size: size * .54,
        color: hollow ? paint.tone : null,
      ),
    );
  }
}
