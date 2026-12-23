import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/library_scene.dart';
import '../../../ui/landscape/scene_light.dart';
import '../../../ui/ridge_components.dart';
import '../today_facts.dart';
import '../today_libraries.dart';
import 'tile_frame.dart';

/// The libraries, under a reading room whose lamps are lit while one of them is
/// open. The gym stands below them on its own.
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
      return TileFrame(
        name: 'Gym',
        spoken: 'Usually open ${gym!.until}',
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
          RidgePress(
            onTap: onLibraries,
            depth: .985,
            label: '$_name. ${_spoken(libraries)}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                room,
                Padding(
                  padding: TileFrame.padding.copyWith(bottom: 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const TileLabel(_name, opens: true),
                      const SizedBox(height: 6),
                      words,
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1, color: context.rc.line),
          ),
          RidgePress(
            onTap: onGym,
            depth: .985,
            label: 'Gym, usually open ${gym.until}',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 14),
              child: Wrap(
                spacing: RidgeSpace.s,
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
  'Earlier' => 'Earlier',
  _ => 'Until $time',
};

/// The one that leads, and the others by the hour at which they close.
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(libraries.title, style: context.type.lead),
        Text(
          libraries.detail,
          style: context.type.meta.copyWith(
            color: libraries.isOpen ? context.rc.ink : null,
          ),
        ),
        if (libraries.note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.s),
            child: Text(note, style: context.type.meta),
          ),
        if (libraries.others.isNotEmpty) const SizedBox(height: 7),
        if (large)
          for (final group in libraries.others)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_when(group.time), style: context.type.label),
                  names(group),
                ],
              ),
            )
        else if (libraries.others.isNotEmpty)
          Table(
            columnWidths: const {0: IntrinsicColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              for (final group in libraries.others)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 14, top: 3),
                      child: Text(group.time, style: context.type.label),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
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

  @override
  Widget build(BuildContext context) {
    Widget room(bool open) => RepaintBoundary(
      child: CustomPaint(painter: ReadingRoomPainter(light, books, open: open)),
    );
    return ExcludeSemantics(
      child: SizedBox(
        height: ReadingRoomPainter.height,
        child: open
            // The lamps warm up once, when the tile comes into view.
            ? TileDrawing(
                duration: const Duration(milliseconds: 1400),
                builder: (context, warm) => Stack(
                  fit: StackFit.expand,
                  children: [
                    if (warm < 1) room(false),
                    Opacity(opacity: warm, child: room(true)),
                  ],
                ),
              )
            : room(false),
      ),
    );
  }
}
