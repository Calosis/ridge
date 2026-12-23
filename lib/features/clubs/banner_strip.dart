import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/clubs/club_directory.dart';
import '../../data/clubs/club_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'club_banner.dart';
import 'club_look.dart';

/// UCT's groups as banners on one line. The chosen one hangs lower and the
/// others step back; it is a filter, and works like one for a screen reader.
class BannerStrip extends StatefulWidget {
  const BannerStrip({
    super.key,
    required this.directory,
    required this.value,
    required this.onChanged,
    required this.gutters,
  });

  final ClubDirectory directory;

  /// Null shows everybody.
  final ClubGroup? value;
  final ValueChanged<ClubGroup?> onChanged;
  final EdgeInsets gutters;

  @override
  State<BannerStrip> createState() => _BannerStripState();
}

class _BannerStripState extends State<BannerStrip> {
  static const _sag = 9.0, _drop = 14.0, _banner = 56.0;

  final _keys = <ClubGroup?, GlobalKey>{};

  @override
  void didUpdateWidget(BannerStrip old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[widget.value]?.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.of(target).position.ensureVisible(
        target.findRenderObject()!,
        alignment: .5,
        duration: target.reduceMotion ? Duration.zero : RidgeMotion.standard,
        curve: RidgeMotion.curve,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final directory = widget.directory;
    final groups = <ClubGroup?>[null, ...directory.groups];
    final scale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
      1.0,
      1.7,
    );
    final cell = 78 * scale;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - widget.gutters.horizontal;
        // On a tablet the line is as long as the page is wide. Where it is
        // longer, the last banner in view is cut in half, so that it shows.
        final seen = box.maxWidth - widget.gutters.left;
        final each = cell * groups.length <= room
            ? room / groups.length
            : seen / (math.max(1, (seen / cell - .5).floor()) + .5);
        final width = each * groups.length + widget.gutters.horizontal;
        return SingleChildScrollView(
          key: const PageStorageKey('clubs-banners'),
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: CustomPaint(
            // From one edge of the screen to the other.
            painter: BannerLine(
              Color.lerp(context.rc.line, context.rc.ink3, .5)!,
              sag: _sag,
            ),
            child: Padding(
              padding: widget.gutters,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, group) in groups.indexed)
                    SizedBox(
                      key: _keys.putIfAbsent(group, GlobalKey.new),
                      width: each,
                      child: _item(
                        context,
                        group,
                        BannerLine.dip(
                          widget.gutters.left + (index + .5) * each,
                          width,
                          sag: _sag,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// The banner hangs [low] with the line. Number and name stand level.
  Widget _item(BuildContext context, ClubGroup? group, double low) {
    final c = context.rc;
    final chosen = widget.value == group;
    final everybody = widget.value == null;
    final count = group == null
        ? widget.directory.clubs.length
        : widget.directory.count(group);
    final name = group?.name ?? 'All';
    final paint = group == null
        ? RidgePaint(
            solid: c.primary,
            onSolid: c.onPrimary,
            tone: c.ink,
            wash: c.neutralFill,
          )
        : c.paint(clubHue(group.kind));
    final banner = ClubBanner(
      paint: paint,
      seed: group?.kind.name ?? 'everybody',
      glyph: group == null
          ? PhosphorIconsDuotone.flagPennant
          : kindGlyph(group.kind),
      width: _banner,
      length: _banner * 1.24 + (chosen ? _drop : 0),
      faded: !chosen && !everybody,
    );
    return Semantics(
      container: true,
      button: true,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      label: '$name, $count',
      excludeSemantics: true,
      onTap: () => widget.onChanged(group),
      child: RidgePress(
        haptic: true,
        onTap: () => widget.onChanged(chosen ? null : group),
        child: Column(
          children: [
            SizedBox(
              height: _sag + _banner * 1.24 + _drop,
              child: Padding(
                padding: EdgeInsets.only(top: low),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: RidgeResize(
                    alignment: Alignment.topCenter,
                    child: banner,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$count',
              style: context.type.micro.copyWith(
                color: c.ink3,
                fontWeight: FontWeight.w400,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                // A name such as "National/cultural" may break at its slash.
                name.replaceAll('/', '/\u200b'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.type.micro.copyWith(
                  color: chosen || everybody ? c.ink : c.ink2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
