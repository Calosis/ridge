import 'package:material_ui/material_ui.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'pin_board.dart';
import 'pin_editor.dart';
import 'pin_face.dart';
import 'pin_layout.dart';
import 'today_shelf.dart';

export 'pin_editor.dart' show showEditPins;
export 'today_shelf.dart' show TodayShelf;

/// The shelf on Today: one tap to what this student opens every day. The tiles
/// tell something, the pins lead somewhere.
class TodayPins extends StatefulWidget {
  const TodayPins({super.key, required this.store, this.onNavigate});

  final CampusStore store;

  /// Selects a tab of the dock.
  final ValueChanged<int>? onNavigate;

  @override
  State<TodayPins> createState() => _TodayPinsState();
}

class _TodayPinsState extends State<TodayPins> {
  /// Saved courses arrive in this time after opening. Until then Ridge's own
  /// choice may still change.
  static const _arriving = Duration(seconds: 4);

  late Listenable _changes = PinFaces.changes(widget.store);
  bool _visible = false;
  DateTime _entered = DateTime.now();

  /// Ridge's choice as it stands, so that nothing moves under a finger.
  List<TodayPin>? _standing;
  String? _space;

  @override
  void didUpdateWidget(TodayPins old) {
    super.didUpdateWidget(old);
    if (old.store != widget.store) {
      _changes = PinFaces.changes(widget.store);
      _standing = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The shell stops the tickers of a tab that is not in front.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !_visible) {
      _standing = null;
      _entered = DateTime.now();
    }
    _visible = visible;
  }

  List<TodayPin> _pins(TodayShelf shelf) {
    final pins = shelf.pins;
    if (shelf.isOwn || shelf.space != _space) {
      _space = shelf.space;
      _standing = null;
      return pins;
    }
    final still = DateTime.now().difference(_entered) > _arriving;
    // What is no longer the student's goes at once.
    if (still && _standing != null && _standing!.every(shelf.offers)) {
      return _standing!;
    }
    return _standing = pins;
  }

  void _edit([TodayPin? pin]) =>
      showEditPins(context, widget.store, chosen: pin);

  Widget _head(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          // Together a full tap target tall, like "Edit".
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: RidgeSpace.m),
            child: Text('Your pins', style: context.type.heading),
          ),
        ),
      ),
      RidgePress(
        label: 'Edit pins',
        onTap: _edit,
        child: Container(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
          alignment: AlignmentDirectional.centerEnd,
          child: Text(
            'Edit',
            style: context.type.label.copyWith(color: context.rc.link),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final store = widget.store;
      final faces = PinFaces(store, ClockScope.now(context));
      final shown = pinOrder([
        for (final pin in _pins(TodayShelf.of(store))) ?faces.of(pin),
      ]);
      if (shown.isEmpty) return const SizedBox(width: double.infinity);

      return RidgeCard(
        padding: const EdgeInsets.fromLTRB(
          PinBoard.inset,
          RidgeSpace.xs,
          PinBoard.inset,
          RidgeSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _head(context),
            PinBoard(
              faces: shown,
              onOpen: (face, tag) =>
                  face.open(context, (tag: tag, onNavigate: widget.onNavigate)),
              onHold: (face) => _edit(face.pin),
            ),
          ],
        ),
      );
    },
  );
}
