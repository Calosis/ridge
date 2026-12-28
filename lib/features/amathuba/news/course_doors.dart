import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:material_ui/material_ui.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/places/corridor_doors.dart';
import '../../../ui/ridge_components.dart';
import 'door_words.dart' show inTwoLines;
import 'whole_words.dart';

typedef CourseDoor = ({
  DoorRoom room,
  String name,

  /// What it says, the best first. The first one that has room stands there.
  List<String> words,

  /// The whole door for a screen reader, without its name.
  String heard,
  VoidCallback onOpen,
});

/// The ways on from the news: open doors along one corridor, each with its name
/// and one thing worth knowing under it.
///
/// Where the words have no room side by side, because they are large, each door
/// has a line of its own.
class CourseDoors extends StatelessWidget {
  const CourseDoors({super.key, required this.doors});

  final List<CourseDoor> doors;

  static const _side = 8.0;

  /// In a line of its own, the picture and what is around the words.
  static const _picture = 104.0, _around = 2 * RidgeSpace.l;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: EdgeInsets.zero,
    child: LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth / doors.length;
        if (doors.every((door) => _fits(context, door, wide - 2 * _side))) {
          return _corridor(context, wide);
        }
        final room = box.maxWidth - _picture - _around;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, door) in doors.indexed) ...[
              if (i > 0) Divider(color: context.rc.line.withValues(alpha: .7)),
              doors.every((door) => _fits(context, door, room))
                  ? _beside(context, door, room)
                  : _under(context, door, box.maxWidth - _around),
            ],
          ],
        );
      },
    ),
  );

  Widget _corridor(BuildContext context, double wide) {
    final high = MediaQuery.sizeOf(context).height < 480
        ? 104.0
        : (wide * .96).clamp(108.0, 150.0);
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: high,
          child: const CorridorWall(),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final door in doors)
              Expanded(
                child: _Door(
                  door: door,
                  builder: (context, touched) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: high,
                        child: CorridorDoor(door.room, touched: touched),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          _side,
                          12,
                          _side,
                          18,
                        ),
                        child: _words(
                          context,
                          door,
                          wide - 2 * _side,
                          centred: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _beside(BuildContext context, CourseDoor door, double room) => _Door(
    door: door,
    // The wall goes from line to line, however many words stand beside it.
    builder: (context, touched) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 118),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: _picture, child: _picturedAlone(door, touched)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(RidgeSpace.l),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _words(context, door, room),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _under(BuildContext context, CourseDoor door, double room) => _Door(
    door: door,
    builder: (context, touched) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 118, child: _picturedAlone(door, touched)),
        Padding(
          padding: const EdgeInsets.all(RidgeSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The largest text there is may still be wider than a phone.
              WholeWords(door.name, style: context.type.lead),
              const SizedBox(height: 2),
              WholeWords(
                _said(context, door, room) ?? door.words.last,
                style: context.type.meta,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  static Widget _picturedAlone(CourseDoor door, bool touched) => Stack(
    fit: StackFit.expand,
    children: [
      const CorridorWall(),
      CorridorDoor(door.room, touched: touched),
    ],
  );

  static Widget _words(
    BuildContext context,
    CourseDoor door,
    double room, {
    bool centred = false,
  }) {
    final align = centred ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(door.name, textAlign: align, style: context.type.lead),
        const SizedBox(height: 2),
        Text(
          _said(context, door, room) ?? door.words.last,
          textAlign: align,
          style: context.type.meta,
        ),
      ],
    );
  }

  static bool _fits(BuildContext context, CourseDoor door, double room) =>
      _width(context, door.name, context.type.lead) <= room &&
      _said(context, door, room) != null;

  /// The first of the words of [door] that has room, on one line or on two of
  /// about the same length.
  static String? _said(BuildContext context, CourseDoor door, double room) =>
      door.words
          .map(
            (words) => inTwoLines(
              words,
              room,
              (text) => _width(context, text, context.type.meta),
            ),
          )
          .nonNulls
          .firstOrNull;

  static double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble();
  }
}

/// Picture and words together are one thing to touch.
class _Door extends StatefulWidget {
  const _Door({required this.door, required this.builder});

  final CourseDoor door;
  final Widget Function(BuildContext context, bool touched) builder;

  @override
  State<_Door> createState() => _DoorState();
}

class _DoorState extends State<_Door> {
  bool _touched = false;
  Offset _from = Offset.zero;

  void _touch(bool value) {
    if (_touched != value && mounted) setState(() => _touched = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      _from = event.position;
      _touch(true);
    },
    onPointerMove: (event) {
      // The page is scrolled, and the door not touched.
      if ((event.position - _from).distance > kTouchSlop) _touch(false);
    },
    onPointerUp: (_) => _touch(false),
    onPointerCancel: (_) => _touch(false),
    child: RidgePress(
      onTap: widget.door.onOpen,
      // The door opens instead.
      depth: 1,
      label: '${widget.door.name}, ${widget.door.heard}',
      child: widget.builder(context, _touched),
    ),
  );
}
