import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'pin_board.dart';
import 'pin_choices.dart';
import 'pin_face.dart';
import 'pin_layout.dart';
import 'pin_picture.dart';
import 'today_shelf.dart';

/// Where a student arranges the pins on Today: the shelf itself, and under it
/// everything that can stand there. [chosen] is picked up already.
Future<void> showEditPins(
  BuildContext context,
  CampusStore store, {
  TodayPin? chosen,
}) {
  final editor = GlobalKey<_PinEditorState>();
  final shelf = TodayShelf.of(store);
  return showRidgeSheet<void>(
    context,
    title: 'Your pins',
    subtitle: 'Drag to move, or tap a pin.',
    scrollable: false,
    actions: [
      ListenableBuilder(
        listenable: shelf,
        builder: (context, _) => RidgeButton(
          label: 'Reset',
          variant: RidgeButtonStyle.quiet,
          small: true,
          onPressed: shelf.isOwn ? () => editor.currentState?._reset() : null,
        ),
      ),
    ],
    builder: (_) => _PinEditor(key: editor, store: store, chosen: chosen),
  );
}

class _PinEditor extends StatefulWidget {
  const _PinEditor({super.key, required this.store, this.chosen});

  final CampusStore store;
  final TodayPin? chosen;

  @override
  State<_PinEditor> createState() => _PinEditorState();
}

class _PinEditorState extends State<_PinEditor> {
  late final _changes = PinFaces.changes(widget.store);
  late TodayPin? _chosen = widget.chosen;
  final _scroll = ScrollController();
  String _query = '';

  /// What just happened, and the way back.
  ({String text, Future<bool> Function() undo})? _done;

  /// The phone did not keep the last change.
  bool _unsaved = false;

  TodayShelf get shelf => TodayShelf.of(widget.store);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _change(
    Future<bool> Function() change, {
    String? done,
    TodayPin? chosen,
  }) async {
    final undo = shelf.snapshot();
    setState(() {
      _chosen = chosen;
      _done = done == null ? null : (text: done, undo: undo);
    });
    final saved = await change();
    if (mounted && saved == _unsaved) setState(() => _unsaved = !saved);
  }

  /// Back to the pins that Ridge starts with.
  void _reset() => _change(shelf.reset, done: 'Pins reset');

  /// [away] is not on the board, and keeps its place.
  void _arrange(List<TodayPin> pins, List<TodayPin> away) =>
      _change(() => shelf.arrange(pins, away: away), chosen: _chosen);

  void _remove(PinFace face) {
    HapticFeedback.lightImpact();
    _change(() => shelf.remove(face.pin), done: '${face.title} removed');
  }

  void _toggle(PinFace face) {
    if (shelf.contains(face.pin)) return _remove(face);
    HapticFeedback.selectionClick();
    _change(() => shelf.add(face.pin));
  }

  void _move(List<PinFace> shown, List<TodayPin> away, int by) {
    final pins = [for (final face in shown) face.pin];
    final from = pins.indexOf(_chosen!);
    HapticFeedback.selectionClick();
    _arrange(
      pins
        ..removeAt(from)
        ..insert(from + by, _chosen!),
      away,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final faces = PinFaces(widget.store, ClockScope.now(context));
      final pins = shelf.pins;
      final shown = pinOrder([for (final pin in pins) ?faces.of(pin)]);
      final away = [
        for (final pin in pins)
          if (faces.of(pin) == null) pin,
      ];
      final full = shown.length >= maxTodayPins;
      final groups = PinChoices(faces).groups(_query);
      // Typing on a small phone leaves room for the answers only.
      final typing =
          MediaQuery.viewInsetsOf(context).bottom > 0 &&
          MediaQuery.sizeOf(context).height < 900;
      const sides = EdgeInsets.symmetric(horizontal: RidgeSpace.gutter);
      return CustomScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: sides,
            sliver: SliverToBoxAdapter(
              child: RidgeResize(
                child: typing
                    ? const SizedBox(width: double.infinity)
                    : _shelf(context, shown, away, full: full),
              ),
            ),
          ),
          PinnedHeaderSliver(
            child: ColoredBox(
              color: context.rc.raised,
              child: Padding(
                padding: sides.copyWith(
                  top: RidgeSpace.s,
                  bottom: RidgeSpace.s,
                ),
                child: RidgeSearchField(
                  hint: 'Course, service, route or place',
                  color: context.isNight ? context.rc.surface : context.rc.sunk,
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
              ),
            ),
          ),
          if (groups.isEmpty)
            const SliverToBoxAdapter(
              child: RidgeEmpty(
                compact: true,
                title: 'Nothing by that name',
                message: 'Try a shorter word, such as “fees” or a course code.',
              ),
            ),
          for (final (:title, :choices) in groups)
            SliverMainAxisGroup(
              slivers: [
                SliverPadding(
                  padding: sides.copyWith(top: RidgeSpace.m, bottom: 2),
                  sliver: SliverToBoxAdapter(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: context.type.meta),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: sides,
                  sliver: SliverList.builder(
                    itemCount: choices.length,
                    itemBuilder: (context, i) {
                      final face = choices[i];
                      final pinned = pins.contains(face.pin);
                      return _Choice(
                        key: ValueKey(face.pin),
                        face: face,
                        pinned: pinned,
                        onTap: full && !pinned ? null : () => _toggle(face),
                      );
                    },
                  ),
                ),
              ],
            ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: RidgeSpace.xl + MediaQuery.paddingOf(context).bottom,
            ),
          ),
        ],
      );
    },
  );

  Widget _shelf(
    BuildContext context,
    List<PinFace> shown,
    List<TodayPin> away, {
    required bool full,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RidgeCard(
        padding: const EdgeInsets.all(PinBoard.inset),
        child: shown.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
                child: Text(
                  'No pins yet. Add what you open most.',
                  textAlign: TextAlign.center,
                  style: context.type.body.copyWith(color: context.rc.ink2),
                ),
              )
            : PinBoard(
                faces: shown,
                editing: true,
                chosen: _chosen,
                onChoose: (pin) => setState(() {
                  _chosen = pin == _chosen ? null : pin;
                  _done = null;
                }),
                onArrange: (pins) => _arrange(pins, away),
                onRemove: _remove,
              ),
      ),
      RidgeResize(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: RidgeSpace.xs),
          child: _below(context, shown, away, full: full),
        ),
      ),
      if (away.isNotEmpty || shelf.waitsForAmathuba)
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.s),
          child: _away(away),
        ),
    ],
  );

  /// One line under the shelf: what can be done with the chosen pin, the way
  /// back from the last change, or how it works.
  Widget _below(
    BuildContext context,
    List<PinFace> shown,
    List<TodayPin> away, {
    required bool full,
  }) {
    final chosen = shown.where((face) => face.pin == _chosen).firstOrNull;
    if (chosen != null) {
      final index = shown.indexOf(chosen);
      return LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final alone = PinPlan.of(
            shown,
            width: box.maxWidth - 2 * PinBoard.inset,
            scale: scale,
          ).alone(index);
          final moves = pinMoves(alone: alone);
          return Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: RidgeSpace.s,
            runSpacing: RidgeSpace.xs,
            children: [
              for (final (label, icon, by) in [
                (
                  moves.back,
                  alone
                      ? PhosphorIconsRegular.arrowUp
                      : PhosphorIconsRegular.arrowLeft,
                  -1,
                ),
                (
                  moves.on,
                  alone
                      ? PhosphorIconsRegular.arrowDown
                      : PhosphorIconsRegular.arrowRight,
                  1,
                ),
              ])
                RidgeButton(
                  label: label,
                  icon: icon,
                  variant: RidgeButtonStyle.tonal,
                  small: true,
                  onPressed: pinCanMove(shown, index, by)
                      ? () => _move(shown, away, by)
                      : null,
                ),
            ],
          );
        },
      );
    }
    final (text, action, onAction) = switch (_done) {
      _ when _unsaved => (
        'Not saved. Check that your phone has space left.',
        null,
        null,
      ),
      (:final text, :final undo) => (
        text,
        'Undo',
        () {
          setState(() => _done = null);
          undo();
        },
      ),
      null => (
        full ? 'Home is full. Remove a pin to add another.' : '',
        null,
        null,
      ),
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: RidgeSpace.l,
        children: [
          if (text.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(text, style: context.type.meta),
              ),
            ),
          if (action != null)
            RidgeButton(
              label: action,
              variant: RidgeButtonStyle.quiet,
              small: true,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }

  /// Pins that lead nowhere right now are not on Today, and nothing is lost.
  Widget _away(List<TodayPin> away) {
    final names = [
      for (final pin in away)
        if (pin.title.isNotEmpty) pin.title,
    ];
    if (away.isEmpty) {
      return const RidgeNote(
        'Your courses come back here when you sign in to Amathuba.',
      );
    }
    return RidgeNote(
      names.length == 1 && away.length == 1
          ? 'Ridge can’t find ${names.single} right now. The pin comes back '
                'when it can.'
          : 'Ridge can’t find ${away.length} of your pins right now. They '
                'come back when it can.',
      action: away.length == 1 ? 'Remove pin' : 'Remove pins',
      onAction: () => _change(
        () => shelf.arrange([
          for (final pin in shelf.pins)
            if (!away.contains(pin)) pin,
        ]),
        done: away.length == 1 ? 'Pin removed' : 'Pins removed',
      ),
    );
  }
}

/// One thing that can stand on Today. Tapping it pins or unpins it.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.face,
    required this.pinned,
    required this.onTap,
  });

  final PinFace face;
  final bool pinned;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return MergeSemantics(
      child: Semantics(
        selected: pinned,
        enabled: onTap != null,
        child: RidgePress(
          depth: .985,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                PinPictureView(face.picture, size: 40),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        face.title,
                        style: context.type.lead.copyWith(
                          color: onTap == null ? c.ink3 : null,
                        ),
                      ),
                      if (face.detail case final detail? when detail.isNotEmpty)
                        Text(detail, style: context.type.meta),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedSwitcher(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : RidgeMotion.quick,
                  transitionBuilder: (child, t) =>
                      ScaleTransition(scale: t, child: child),
                  child: Icon(
                    pinned
                        ? PhosphorIconsFill.checkCircle
                        : PhosphorIconsRegular.plusCircle,
                    key: ValueKey(pinned),
                    size: 24,
                    color: pinned
                        ? c.link
                        : onTap == null
                        ? c.line
                        : c.ink2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
