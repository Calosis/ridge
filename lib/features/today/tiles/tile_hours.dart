import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/library_scene.dart';
import '../../../ui/landscape/scene_light.dart';
import '../../../ui/ridge_components.dart';
import '../today_facts.dart';
import '../today_libraries.dart';
import 'tile_frame.dart';

/// The libraries, under a reading room whose lamps are lit while one of them is
/// open. They go on and off at that minute. The gym stands below them on its own.
class OpenNowTile extends StatelessWidget {
  const OpenNowTile({
    super.key,
    required this.libraries,
    required this.gym,
    required this.light,
    required this.books,
    required this.onLibraries,
    required this.onGym,
  });

  /// One of them is null while its page has not said anything usable.
  final LibrariesToday? libraries;

  /// Only while its usual hours are running.
  final GymToday? gym;
  final SceneLight light;

  /// The colours on the shelves.
  final List<Color> books;
  final VoidCallback onLibraries;
  final VoidCallback onGym;

  static const _name = 'Libraries';

  @override
  Widget build(BuildContext context) {
    final libraries = this.libraries;
    final gym = this.gym;
    if (libraries == null) {
      return SmallTile(
        name: 'Gym',
        spoken: 'Usually open ${gym!.until}',
        picture: RidgeGlyph(
          PhosphorIconsDuotone.barbell,
          size: SmallTile.glyph,
          color: context.rc.protea,
        ),
        onTap: onGym,
        child: TileWords('Usually open ${gym.until}'.trim()),
      );
    }
    final room = _Room(light, books, open: libraries.isOpen);
    final words = _Libraries(libraries);
    if (gym == null) {
      return TileFrame(
        name: _name,
        spoken: _spoken(libraries),
        onTap: onLibraries,
        above: room,
        child: words,
      );
    }
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TileTouch(
            child: RidgePress(
              onTap: onLibraries,
              depth: .985,
              label: '$_name. ${_spoken(libraries)}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TilePicture(child: room),
                  Padding(
                    padding: TileFrame.padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const TileLabel(_name, opens: true),
                        const SizedBox(height: TileFrame.under),
                        words,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: TileFrame.inside),
            child: Divider(height: 1, color: context.rc.line),
          ),
          RidgePress(
            onTap: onGym,
            depth: .985,
            label: 'Gym, usually open ${gym.until}',
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TileFrame.inside,
                vertical: RidgeSpace.l,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: RidgeSpace.m,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Gym', style: context.type.label),
                        Text(
                          'usually open ${gym.until}'.trim(),
                          style: context.type.meta,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: RidgeSpace.s),
                  const TileArrow(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _spoken(LibrariesToday libraries) => [
    libraries.title,
    libraries.detail,
    ?libraries.note,
    for (final (:time, :names) in libraries.others)
      '${_when(time)}: ${names.join(', ')}',
  ].join('. ');
}

/// The hour of a group, where there is room to say what it means.
String _when(String time) => switch (time) {
  '24 hours' => 'Open 24 hours',
  _ => 'Until $time',
};

/// The one that leads, and under it the others by the hour at which they close.
class _Libraries extends StatelessWidget {
  const _Libraries(this.libraries);

  final LibrariesToday libraries;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    // A name moves to the next line as a whole.
    Widget names(LibraryGroup group) => Wrap(
      spacing: 4,
      children: [
        for (final (i, name) in group.names.indexed)
          Text(
            i < group.names.length - 1 ? '$name,' : name,
            style: context.type.meta,
          ),
      ],
    );
    final groups = libraries.others;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TileWords(
          libraries.title,
          detail: libraries.detail,
          leads: true,
          strong: libraries.isOpen,
        ),
        if (libraries.note case final note?) ...[
          const SizedBox(height: TileFrame.under),
          Text(note, style: context.type.meta),
        ],
        if (groups.isNotEmpty) const SizedBox(height: TileFrame.below),
        if (large)
          for (final (i, group) in groups.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : RidgeSpace.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_when(group.time), style: context.type.label),
                  names(group),
                ],
              ),
            )
        else if (groups.isNotEmpty)
          Table(
            columnWidths: const {0: IntrinsicColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              for (final (i, group) in groups.indexed)
                TableRow(
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        right: RidgeSpace.l,
                        top: i == 0 ? 0 : RidgeSpace.s,
                      ),
                      child: Text(group.time, style: context.type.label),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : RidgeSpace.s),
                      child: names(group),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

class _Room extends StatelessWidget {
  const _Room(this.light, this.books, {required this.open});

  final SceneLight light;
  final List<Color> books;
  final bool open;

  static const _warmUp = Duration(milliseconds: 1400);

  @override
  Widget build(BuildContext context) {
    Widget room(bool open) => RepaintBoundary(
      child: CustomPaint(painter: ReadingRoomPainter(light, books, open: open)),
    );
    return ExcludeSemantics(
      child: TileScene(
        height: ReadingRoomPainter.height,
        // The lamps warm up once, when the tile comes into view.
        child: TileDrawing(
          duration: _warmUp,
          builder: (context, seen) => TweenAnimationBuilder(
            tween: Tween(end: open ? 1.0 : 0.0),
            duration: context.reduceMotion ? Duration.zero : _warmUp,
            curve: Curves.easeInOutCubic,
            builder: (context, lit, _) {
              final warm = seen * lit;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (warm < 1) room(false),
                  if (warm > 0) Opacity(opacity: warm, child: room(true)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
