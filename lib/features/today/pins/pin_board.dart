import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:transition_lab/transition_lab.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'pin_face.dart';
import 'pin_layout.dart';
import 'pin_picture.dart';
import 'today_shelf.dart';

/// The pins as they stand on Today, and the same ones while they are arranged:
/// courses and Jammie routes as tiles in their own colour, and under them an
/// even row of pages. The faces come in the order of [pinOrder].
///
/// While [editing], a pin follows the finger and the others make room. A tap
/// chooses it, arrow keys move the focused one and Delete removes it, so
/// nothing needs a drag.
class PinBoard extends StatefulWidget {
  const PinBoard({
    super.key,
    required this.faces,
    this.editing = false,
    this.chosen,
    this.onOpen,
    this.onHold,
    this.onChoose,
    this.onArrange,
    this.onRemove,
  });

  /// The room a card keeps around its board.
  static const inset = 18.0;

  final List<PinFace> faces;
  final bool editing;

  /// The pin that the controls under the board are for.
  final TodayPin? chosen;
  final void Function(PinFace face, Object tag)? onOpen;
  final ValueChanged<PinFace>? onHold;
  final ValueChanged<TodayPin>? onChoose;
  final ValueChanged<List<TodayPin>>? onArrange;
  final ValueChanged<PinFace>? onRemove;

  @override
  State<PinBoard> createState() => _PinBoardState();
}

class _PinBoardState extends State<PinBoard> {
  final _area = GlobalKey();
  late List<PinFace> _order = [...widget.faces];
  late Set<TodayPin> _known = {for (final face in widget.faces) face.pin};

  /// Where a removed pin was, until it has shrunk away.
  final _leaving = <PinFace, ({Rect slot, PinForm form, _Words words})>{};

  PinLayout? _layout;
  List<_Words> _words = const [];

  /// What [_words] were measured for.
  List<Object> _measured = const [];
  double? _width;

  TodayPin? _held;
  Offset _heldAt = Offset.zero;
  Offset _grip = Offset.zero;

  /// Tells a drag from a tap.
  bool _dragged = false;

  @override
  void didUpdateWidget(covariant PinBoard old) {
    super.didUpdateWidget(old);
    final now = {for (final face in widget.faces) face.pin};
    final layout = _layout;
    if (layout != null && !context.reduceMotion) {
      for (final (i, face) in _order.indexed) {
        if (!now.contains(face.pin) && i < layout.slots.length) {
          _leaving[face] = (
            slot: layout.slots[i],
            form: layout.form(i),
            words: _words[i],
          );
        }
      }
    }
    _leaving.removeWhere((face, _) => now.contains(face.pin));
    _known = _known.intersection(now);
    if (_held != null && now.contains(_held) && now.length == _order.length) {
      // Only what they say has changed. The finger keeps what it holds.
      final faces = {for (final face in widget.faces) face.pin: face};
      _order = [for (final face in _order) faces[face.pin] ?? face];
    } else {
      _held = null;
      _order = [...widget.faces];
    }
  }

  int _index(TodayPin pin) => _order.indexWhere((face) => face.pin == pin);

  Offset _local(Offset global) =>
      (_area.currentContext!.findRenderObject()! as RenderBox).globalToLocal(
        global,
      );

  void _lift(TodayPin pin, Offset global) {
    final layout = _layout, index = _index(pin);
    if (layout == null || index < 0) return;
    HapticFeedback.selectionClick();
    final slot = layout.slots[index].topLeft;
    setState(() {
      _held = pin;
      _heldAt = slot;
      _grip = _local(global) - slot;
      _dragged = false;
    });
  }

  void _move(Offset global) {
    final held = _held, layout = _layout;
    if (held == null || layout == null) return;
    final from = _index(held);
    final finger = _local(global), at = finger - _grip;
    if (!_dragged && (at - layout.slots[from].topLeft).distance < kTouchSlop) {
      return;
    }
    _dragged = true;
    final to = layout.nearest(finger, from: from);
    setState(() {
      _heldAt = at;
      if (to != from) {
        HapticFeedback.selectionClick();
        final face = _order.removeAt(from);
        _order.insert(to, face);
        // Its place may be narrower. It stays under the finger.
        _grip = Offset(
          math.min(_grip.dx, layout.slots[to].width * .8),
          _grip.dy,
        );
        _heldAt = finger - _grip;
      }
    });
  }

  void _drop() {
    final held = _held;
    if (held == null) return;
    setState(() => _held = null);
    _dragged
        ? widget.onArrange?.call([for (final face in _order) face.pin])
        : widget.onChoose?.call(held);
  }

  void _shift(TodayPin pin, int by) {
    final from = _index(pin);
    if (!pinCanMove(_order, from, by)) return;
    HapticFeedback.selectionClick();
    final pins = [for (final face in _order) face.pin];
    widget.onArrange?.call(
      pins
        ..removeAt(from)
        ..insert(from + by, pin),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final plan = PinPlan.of(_order, width: box.maxWidth, scale: scale);
      // Not again for every step of a drag.
      final measured = [
        box.maxWidth,
        MediaQuery.textScalerOf(context),
        context.rc,
        widget.editing,
        ..._order,
      ];
      if (!listEquals(measured, _measured)) {
        _measured = measured;
        _words = _Measure(
          context,
          news: !widget.editing,
        ).all(_order, plan, _aside);
      }
      final layout = _layout = PinLayout(plan, [
        for (final words in _words) words.height,
      ]);
      // Pins glide when they are arranged, not when the window changes size.
      final resized = _width != null && _width != box.maxWidth;
      _width = box.maxWidth;
      final time = context.reduceMotion || resized
          ? Duration.zero
          : const Duration(milliseconds: 300);

      Widget place(PinFace face) {
        final index = _index(face.pin);
        final held = face.pin == _held, slot = layout.slots[index];
        return AnimatedPositioned(
          key: ValueKey(face.pin),
          duration: held ? Duration.zero : time,
          curve: RidgeMotion.enter,
          left: held ? _heldAt.dx : slot.left,
          top: held ? _heldAt.dy : slot.top,
          width: slot.width,
          height: slot.height,
          child: _Arrive(
            animate: !_known.contains(face.pin) && !context.reduceMotion,
            onArrived: () => _known.add(face.pin),
            child: _pin(face, index, layout, held: held, time: time),
          ),
        );
      }

      return AnimatedContainer(
        duration: time,
        curve: RidgeMotion.enter,
        height: layout.height,
        child: Stack(
          key: _area,
          clipBehavior: Clip.none,
          children: [
            for (final MapEntry(key: face, value: was) in _leaving.entries)
              Positioned.fromRect(
                key: ValueKey(('leaving', face.pin)),
                rect: was.slot,
                child: _Leave(
                  onGone: () => setState(() => _leaving.remove(face)),
                  child: _PinView(
                    face: face,
                    size: was.slot.size,
                    form: was.form,
                    words: was.words,
                    time: Duration.zero,
                  ),
                ),
              ),
            for (final face in _order)
              if (face.pin != _held) place(face),
            // Last, so that it passes over the others.
            for (final face in _order)
              if (face.pin == _held) place(face),
          ],
        ),
      );
    },
  );

  /// Alone in its row a pin fills the sheet, which still has to scroll. It has
  /// a handle then, and this is the room for it.
  double _aside(PinPlan plan, int index) =>
      widget.editing && plan.alone(index) ? 36 : 0;

  Widget _pin(
    PinFace face,
    int index,
    PinLayout layout, {
    required bool held,
    required Duration time,
  }) {
    final size = layout.slots[index].size, form = layout.form(index);
    final view = _PinView(
      face: face,
      size: size,
      form: form,
      words: _words[index],
      time: time,
      lifted: held,
      chosen: widget.editing && face.pin == widget.chosen,
    );
    final tag = ('pin', face.pin);
    if (!widget.editing) {
      return ZoomSource(
        tag: tag,
        borderRadius: RidgeRadius.control,
        child: RidgePress(
          label: face.spoken,
          depth: form == PinForm.tile ? .97 : .94,
          onTap: () => widget.onOpen?.call(face, tag),
          onLongPress: widget.onHold == null
              ? null
              : () => widget.onHold!(face),
          child: view,
        ),
      );
    }

    final byHandle = layout.plan.alone(index);
    final moves = pinMoves(alone: byHandle);
    final back = pinCanMove(_order, index, -1);
    final on = pinCanMove(_order, index, 1);
    final grab = <Type, GestureRecognizerFactory>{
      _GrabRecognizer: GestureRecognizerFactoryWithHandlers<_GrabRecognizer>(
        _GrabRecognizer.new,
        (recognizer) => recognizer
          ..dragStartBehavior = DragStartBehavior.down
          ..onStart = ((details) => _lift(face.pin, details.globalPosition))
          ..onUpdate = ((details) => _move(details.globalPosition))
          ..onEnd = ((_) => _drop())
          ..onCancel = _drop,
      ),
    };
    final body = Semantics(
      container: true,
      selected: face.pin == widget.chosen,
      customSemanticsActions: {
        if (back)
          CustomSemanticsAction(label: moves.back): () => _shift(face.pin, -1),
        if (on)
          CustomSemanticsAction(label: moves.on): () => _shift(face.pin, 1),
        const CustomSemanticsAction(label: 'Remove'): () =>
            widget.onRemove?.call(face),
      },
      child: CallbackShortcuts(
        bindings: {
          for (final (key, by) in [
            (LogicalKeyboardKey.arrowLeft, -1),
            (LogicalKeyboardKey.arrowUp, -1),
            (LogicalKeyboardKey.arrowRight, 1),
            (LogicalKeyboardKey.arrowDown, 1),
          ])
            SingleActivator(key): () => _shift(face.pin, by),
          for (final key in [
            LogicalKeyboardKey.delete,
            LogicalKeyboardKey.backspace,
          ])
            SingleActivator(key): () => widget.onRemove?.call(face),
        },
        child: RidgePress(
          label: '${face.title}, pin ${index + 1} of ${_order.length}',
          depth: form == PinForm.tile ? .97 : .96,
          onTap: () => widget.onChoose?.call(face.pin),
          child: view,
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: byHandle
              ? body
              : RawGestureDetector(
                  gestures: grab,
                  excludeFromSemantics: true,
                  child: body,
                ),
        ),
        // Where there is nothing to change places with, nothing to hold.
        if (byHandle && (back || on))
          PositionedDirectional(
            end: form == PinForm.tile ? 0 : -12,
            top: 0,
            bottom: 0,
            width: 48,
            child: RawGestureDetector(
              gestures: grab,
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              child: Icon(
                PhosphorIconsBold.dotsSixVertical,
                size: 22,
                color:
                    pinPaint(context, face.picture)?.paint.onSolid2 ??
                    context.rc.ink3,
              ),
            ),
          ),
        AnimatedPositioned(
          duration: time,
          curve: RidgeMotion.enter,
          left: _PinView.corner(form, size).dx - 20,
          top: _PinView.corner(form, size).dy - 20,
          width: 48,
          height: 48,
          child: AnimatedScale(
            scale: held ? 0 : 1,
            duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
            child: _RemoveBadge(
              label: 'Remove ${face.title}',
              onTap: () => widget.onRemove?.call(face),
            ),
          ),
        ),
      ],
    );
  }
}

/// Wins at first touch, so the sheet behind it stays still.
class _GrabRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// The words of one pin, measured: [height] is what the whole pin needs.
///
/// [width] is what the name is laid out in. It is more than [room] only for a
/// word too long for its place in every role, which is then drawn smaller.
typedef _Words = ({
  String name,
  TextStyle style,
  int lines,
  double room,
  double width,
  String? mark,
  String? fact,
  String? count,
  double height,
});

/// Finds words that fit. Nothing is ever cut, and no word breaks in two.
class _Measure {
  _Measure(BuildContext context, {required this.news})
    : _type = context.type,
      _scaler = MediaQuery.textScalerOf(context),
      _direction = Directionality.of(context);

  /// Whether the pins say what is new. They do not while they are arranged.
  final bool news;
  final RidgeText _type;
  final TextScaler _scaler;
  final TextDirection _direction;

  /// What a name can be set in, the usual one first.
  late final _roles = [
    _type.label,
    _type.meta.copyWith(
      color: _type.colors.ink,
      fontWeight: FontWeight.w600,
      height: 1.25,
    ),
    _type.micro.copyWith(color: _type.colors.ink),
  ];

  List<_Words> all(
    List<PinFace> faces,
    PinPlan plan,
    double Function(PinPlan plan, int index) aside,
  ) {
    double room(int i) {
      final row = plan.of(i);
      return math.max(
        1,
        row.place -
            aside(plan, i) -
            switch (row.form) {
              PinForm.tile => 2 * _PinView.inside,
              PinForm.icon => 0,
              PinForm.line => _PinView.picture + _PinView.beside,
            },
      );
    }

    // Names in a row are all the same size, so the longest decides.
    var step = 0;
    for (final (i, face) in faces.indexed) {
      if (!face.painted) {
        final at = [
          for (final (name, lines) in _names(face, plan.of(i).form))
            _roles.indexWhere((role) => _fits(name, role, room(i), lines)),
        ].where((at) => at >= 0);
        step = math.max(step, at.fold(_roles.length - 1, math.min));
      }
    }
    return [
      for (final (i, face) in faces.indexed)
        face.painted
            ? _onTile(face, room(i))
            : _page(
                face,
                room(i),
                _roles[step],
                form: plan.of(i).form,
                listed: plan.listed(i),
              ),
    ];
  }

  /// What a page can be called, and in how many lines. Beside the icon there is
  /// room for its whole name, if that stays on one.
  static List<(String, int)> _names(PinFace face, PinForm form) => [
    if (form == PinForm.line) (face.title, 1),
    (face.short ?? face.title, 2),
  ];

  _Words _page(
    PinFace face,
    double room,
    TextStyle style, {
    required PinForm form,
    required bool listed,
  }) {
    final (name, lines) = _names(face, form).firstWhere(
      (name) => _fits(name.$1, style, room, name.$2),
      // Three words under an icon, as "Kramer Law Building".
      orElse: () => (face.short ?? face.title, 4),
    );
    final (:width, :tall) = _set(name, style, room, lines);
    // Below each other there is room for "3 unread".
    final fact = listed && news ? face.fact?.text : null;
    final text = tall + (fact == null ? 0 : _tall(fact, _type.micro, room) + 2);
    return (
      name: name,
      style: style,
      lines: lines,
      room: room,
      width: width,
      mark: null,
      fact: fact,
      count: listed || !news ? null : face.fact?.count,
      height: form == PinForm.line
          ? math.max(_PinView.picture, text)
          : _PinView.picture + _PinView.below + text,
    );
  }

  /// Two lines at most. A name that needs more leaves its place to the code,
  /// which then does not stand over it as well.
  _Words _onTile(PinFace face, double room) {
    // Rather a little smaller than "Mathematics" over a lone "2".
    final whole = RegExp(r'^\S+ \S{1,2}$').hasMatch(face.title);
    final (name, style, lines) =
        [
          for (final lines in [if (whole) 1, 2])
            for (final role in [if (room >= _roomy) _type.lead, ..._roles])
              (face.title, role, lines),
        ].firstWhere(
          (words) => _fits(words.$1, words.$2, room, words.$3),
          orElse: () => face.marks.isEmpty
              ? (face.title, _roles.last, 4)
              : (face.marks.first, _roles.first, 1),
        );
    final (:width, :tall) = _set(name, style, room, lines);

    final fact = news ? face.fact?.text : null;
    final aside = fact == null ? 0 : _wide(fact, _type.micro) + 10;
    final mark = face.marks
        .where((mark) => mark != name)
        .where((mark) => _wide(mark, _type.micro) + aside <= room)
        .firstOrNull;
    return (
      name: name,
      style: style,
      lines: lines,
      room: room,
      width: width,
      mark: mark,
      fact: fact,
      count: null,
      height:
          (2 * _PinView.inside +
                  _tall('A', _type.micro, room) +
                  _PinView.below +
                  tall)
              .ceilToDouble(),
    );
  }

  /// From here on a tile has room for a larger name.
  static const _roomy = 200.0;

  T _laidOut<T>(
    String text,
    TextStyle style,
    T Function(TextPainter painter) read, {
    double width = double.infinity,
    int? lines,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: _direction,
      textScaler: _scaler,
      maxLines: lines,
    )..layout(maxWidth: math.max(1, width));
    final result = read(painter);
    painter.dispose();
    return result;
  }

  double _wide(String text, TextStyle style) =>
      _laidOut(text, style, (painter) => painter.width);

  double _tall(String text, TextStyle style, double width, [int? lines]) =>
      _laidOut(text, style, (p) => p.height, width: width, lines: lines);

  /// How wide the longest word is, and half a pixel, so that it surely stays on
  /// its line.
  double _longest(String text, TextStyle style) =>
      [for (final word in text.split(RegExp(r'\s+'))) _wide(word, style) + .5]
          .reduce(math.max);

  /// Whether [text] fits in [lines] without breaking a word.
  bool _fits(String text, TextStyle style, double room, int lines) =>
      _longest(text, style) <= room &&
      _laidOut(
        text,
        style,
        (painter) => !painter.didExceedMaxLines,
        width: room,
        lines: lines,
      );

  /// The narrowest width that takes no more lines than [room] does, so that no
  /// "2002" is left alone on the last one.
  ({double width, double tall}) _set(
    String text,
    TextStyle style,
    double room,
    int lines,
  ) {
    final longest = _longest(text, style);
    if (longest > room) {
      final tall = _tall(text, style, longest, lines);
      return (width: longest, tall: tall * room / longest);
    }
    final tall = _tall(text, style, room, lines);
    var least = longest, width = room;
    while (width - least > .5) {
      final middle = (least + width) / 2;
      _tall(text, style, middle) > tall ? least = middle : width = middle;
    }
    return (width: width, tall: tall);
  }
}

/// One pin in one of its forms.
class _PinView extends StatelessWidget {
  const _PinView({
    required this.face,
    required this.size,
    required this.form,
    required this.words,
    required this.time,
    this.lifted = false,
    this.chosen = false,
  });

  /// An icon, with its name [beside] or [below] it.
  static const picture = 52.0;
  static const beside = 12.0;
  static const below = 8.0;

  /// What a tile keeps around its words.
  static const inside = 14.0;

  /// Where the tile or the icon starts in a place of [size].
  static Offset corner(PinForm form, Size size) => switch (form) {
    PinForm.tile => Offset.zero,
    PinForm.icon => Offset((size.width - picture) / 2, 0),
    PinForm.line => Offset(0, (size.height - picture) / 2),
  };

  final PinFace face;
  final Size size;
  final PinForm form;
  final _Words words;

  /// How long a move to another kind of place takes.
  final Duration time;
  final bool lifted;
  final bool chosen;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: !lifted
        ? 1
        : form == PinForm.tile
        ? 1.03
        : 1.08,
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
    curve: RidgeMotion.curve,
    child: switch (pinPaint(context, face.picture)) {
      (:final paint, :final seed) => _surface(
        context,
        RidgeRadius.control,
        SizedBox.expand(
          child: RidgeCover(
            paint: paint,
            seed: seed,
            radius: RidgeRadius.control,
            padding: const EdgeInsets.all(inside),
            child: _onTile(context, paint),
          ),
        ),
      ),
      null => _page(context),
    },
  );

  /// Around what is held or chosen.
  Widget _surface(BuildContext context, double radius, Widget child) {
    final c = context.rc;
    return AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
      foregroundDecoration: ShapeDecoration(
        shape: ridgeShape(
          radius,
          side: chosen
              ? BorderSide(
                  color: c.link,
                  width: 2.5,
                  strokeAlign: BorderSide.strokeAlignOutside,
                )
              : BorderSide.none,
        ),
      ),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: ridgeShape(radius),
        shadows: [
          BoxShadow(
            color: c.shadow.withValues(alpha: lifted ? .28 : 0),
            blurRadius: lifted ? 18 : 0,
            offset: Offset(0, lifted ? 9 : 0),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _name({
    required TextAlign align,
    required AlignmentGeometry alignment,
    Color? color,
  }) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: words.width),
      child: Text(
        words.name,
        maxLines: words.lines,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: words.style.copyWith(color: color),
      ),
    ),
  );

  /// The code and what is new over the name.
  Widget _onTile(BuildContext context, RidgePaint paint) {
    final small = context.type.micro;
    return Stack(
      children: [
        PositionedDirectional(
          top: 0,
          start: 0,
          width: words.room,
          child: Row(
            mainAxisAlignment: words.mark == null
                ? MainAxisAlignment.start
                : MainAxisAlignment.spaceBetween,
            children: [
              if (words.mark case final mark?)
                Text(mark, style: small.copyWith(color: paint.onSolid2)),
              if (words.fact case final fact?)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      fact,
                      style: small.copyWith(color: paint.onSolid),
                    ),
                  ),
                ),
            ],
          ),
        ),
        PositionedDirectional(
          bottom: 0,
          start: 0,
          width: words.room,
          child: _name(
            align: TextAlign.start,
            alignment: AlignmentDirectional.bottomStart,
            color: paint.onSolid,
          ),
        ),
      ],
    );
  }

  Widget _page(BuildContext context) {
    final line = form == PinForm.line, at = corner(form, size);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositionedDirectional(
          duration: time,
          curve: RidgeMotion.enter,
          start: at.dx,
          top: at.dy,
          width: picture,
          height: picture,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _surface(
                context,
                picture * .3,
                PinPictureView(face.picture, size: picture),
              ),
              if (words.count case final count?)
                PositionedDirectional(
                  top: -7,
                  // "99+" reaches further out, so that the icon stays clear.
                  end: count.length > 2 ? -11 : -7,
                  child: _Count(count),
                ),
            ],
          ),
        ),
        AnimatedPositionedDirectional(
          duration: time,
          curve: RidgeMotion.enter,
          start: line ? picture + beside : 0,
          top: line ? 0 : picture + below,
          width: words.room,
          height: math.max(
            0,
            line ? size.height : size.height - picture - below,
          ),
          // On its way to another place it has less room than it needs.
          child: OverflowBox(
            minHeight: 0,
            maxHeight: double.infinity,
            alignment: line
                ? AlignmentDirectional.centerStart
                : Alignment.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: line
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                _name(
                  align: line ? TextAlign.start : TextAlign.center,
                  alignment: line
                      ? AlignmentDirectional.centerStart
                      : Alignment.center,
                ),
                if (words.fact case final fact?)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      fact,
                      style: context.type.micro.copyWith(
                        color: context.rc.link,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// How many are unread, on the corner of an icon as on the bell. The label of
/// the pin says it in words.
class _Count extends StatelessWidget {
  const _Count(this.count);

  final String count;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Container(
      height: 24,
      constraints: const BoxConstraints(minWidth: 24),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: c.primary,
        shape: StadiumBorder(side: BorderSide(color: c.surface, width: 2)),
      ),
      child: Text(
        count,
        textScaler: TextScaler.noScaling,
        style: context.type.micro.copyWith(color: c.onPrimary, height: 1),
      ),
    );
  }
}

class _RemoveBadge extends StatelessWidget {
  const _RemoveBadge({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePress(
      label: label,
      onTap: onTap,
      depth: .85,
      child: Center(
        child: Container(
          width: 25,
          height: 25,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.ink,
            border: Border.all(color: c.surface, width: 2.5),
          ),
          child: Icon(PhosphorIconsBold.minus, size: 12, color: c.canvas),
        ),
      ),
    );
  }
}

/// A new pin grows into its place.
class _Arrive extends StatelessWidget {
  const _Arrive({required this.child, required this.animate, this.onArrived});

  final Widget child;
  final bool animate;
  final VoidCallback? onArrived;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: animate ? .4 : 1, end: 1),
    duration: animate ? RidgeMotion.emphasized : Duration.zero,
    curve: RidgeMotion.settle,
    onEnd: onArrived,
    builder: (context, t, child) => Transform.scale(scale: t, child: child),
    child: child,
  );
}

class _Leave extends StatelessWidget {
  const _Leave({required this.child, required this.onGone});

  final Widget child;
  final VoidCallback onGone;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: RidgeMotion.quick,
        curve: Curves.easeIn,
        onEnd: onGone,
        builder: (context, t, child) => Opacity(
          opacity: 1 - t,
          child: Transform.scale(scale: 1 - t * .5, child: child),
        ),
        child: child,
      ),
    ),
  );
}
