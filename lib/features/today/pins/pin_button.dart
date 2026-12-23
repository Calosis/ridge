import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../data/amathuba/amathuba_learning.dart';
import '../../../ui/ridge_components.dart';
import 'pin_editor.dart';
import 'pin_face.dart';
import 'today_shelf.dart';

/// What pinning is called wherever a student meets it outside Home.
String todayPinAction({required bool pinned}) =>
    pinned ? 'Remove from Home' : 'Pin to Home';

/// Puts [pin] on Today or takes it away again, and says so. When every place is
/// taken it leads to where one can be made free.
Future<void> toggleTodayPin(
  BuildContext context,
  CampusStore store,
  TodayPin pin,
) async {
  HapticFeedback.selectionClick();
  final shelf = TodayShelf.of(store);
  final pinned = shelf.contains(pin);
  if (!pinned) {
    final faces = PinFaces(store, ClockScope.now(context));
    if (shelf.pins.where((pin) => faces.of(pin) != null).length >=
        maxTodayPins) {
      showRidgeToast(
        context,
        'Home is full. Remove a pin to add this one.',
        icon: PhosphorIconsRegular.pushPin,
        action: 'Edit pins',
        onAction: () {
          if (context.mounted) showEditPins(context, store);
        },
      );
      return;
    }
  }
  final undo = shelf.snapshot();
  final saved = await (pinned ? shelf.remove(pin) : shelf.add(pin));
  if (!context.mounted) return;
  showRidgeToast(
    context,
    !saved
        ? 'Not saved. Check that your phone has space left.'
        : pinned
        ? 'Removed from Home'
        : 'Pinned to Home',
    icon: !saved
        ? PhosphorIconsRegular.warningCircle
        : pinned
        ? PhosphorIconsRegular.pushPinSlash
        : PhosphorIconsFill.pushPin,
    action: 'Undo',
    onAction: undo,
  );
}

/// "Pin to Home" on the painted header of a course.
class PinCourseToToday extends StatelessWidget {
  const PinCourseToToday({
    super.key,
    required this.store,
    required this.course,
  });

  final CampusStore store;
  final AmathubaCourse course;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TodayShelf.of(store),
    builder: (context, _) {
      final shelf = TodayShelf.of(store), pin = shelf.courseOf(course);
      final pinned = shelf.contains(pin);
      void toggle() => toggleTodayPin(context, store, pin);
      return Semantics(
        button: true,
        label: todayPinAction(pinned: pinned),
        onTap: toggle,
        excludeSemantics: true,
        child: RidgeButton(
          label: pinned ? 'On Home' : 'Pin to Home',
          icon: pinned ? PhosphorIconsBold.check : PhosphorIconsRegular.pushPin,
          variant: RidgeButtonStyle.onPaint,
          small: true,
          onPressed: toggle,
        ),
      );
    },
  );
}
