import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ridge_theme.dart';
import 'ridge_components.dart';
import 'ridge_date_picker.dart' show pickerIsWide;

Future<TimeOfDay?> showRidgeTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  var time = initialTime;
  Widget confirm(BuildContext sheet) => RidgeButton(
    label: 'Set time',
    expand: true,
    onPressed: () => Navigator.pop(sheet, time),
  );
  return showRidgeSheet<TimeOfDay>(
    context,
    title: 'Choose a time',
    subtitle: '24-hour clock',
    builder: (sheet) => _TimePicker(
      initialTime: initialTime,
      onChanged: (value) => time = value,
      beside: confirm(sheet),
    ),
    footer: (sheet) =>
        pickerIsWide(sheet) ? const SizedBox.shrink() : confirm(sheet),
  );
}

class _TimePicker extends StatefulWidget {
  const _TimePicker({
    required this.initialTime,
    required this.onChanged,
    required this.beside,
  });

  final TimeOfDay initialTime;
  final ValueChanged<TimeOfDay> onChanged;

  /// Shown next to the wheels when [pickerIsWide].
  final Widget beside;

  @override
  State<_TimePicker> createState() => _TimePickerState();
}

class _TimePickerState extends State<_TimePicker> {
  late TimeOfDay time = widget.initialTime;
  late final hours = FixedExtentScrollController(initialItem: time.hour);
  late final minutes = FixedExtentScrollController(initialItem: time.minute);

  /// Keeps the wheels where they are when the device turns.
  final _wheels = GlobalKey();

  @override
  void dispose() {
    hours.dispose();
    minutes.dispose();
    super.dispose();
  }

  void _set({int? hour, int? minute}) {
    HapticFeedback.selectionClick();
    time = time.replacing(hour: hour, minute: minute);
    widget.onChanged(time);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final scale = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final row = scale.scale(30) + 22;
    Widget wheel(
      String label,
      int count,
      FixedExtentScrollController controller,
      ValueChanged<int> changed,
    ) => Expanded(
      child: Semantics(
        label: label,
        child: CupertinoPicker(
          scrollController: controller,
          itemExtent: row,
          squeeze: 1.05,
          diameterRatio: 1.6,
          looping: true,
          selectionOverlay: const SizedBox.shrink(),
          onSelectedItemChanged: changed,
          children: [
            for (var i = 0; i < count; i++)
              Center(
                child: Text(
                  i.toString().padLeft(2, '0'),
                  textScaler: scale,
                  style: context.type.figure(30, tabular: true),
                ),
              ),
          ],
        ),
      ),
    );

    final beside = pickerIsWide(context);
    final wheels = Column(
      key: _wheels,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final label in ['Hour', 'Minute'])
                Expanded(
                  child: Center(child: Text(label, style: context.type.meta)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: row * (beside ? 3.4 : 4.4),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: row,
                decoration: ShapeDecoration(
                  color: context.isNight ? c.surface : c.sunk,
                  shape: ridgeShape(RidgeRadius.control),
                ),
              ),
              Row(
                children: [
                  wheel('Hour', 24, hours, (value) => _set(hour: value)),
                  wheel('Minute', 60, minutes, (value) => _set(minute: value)),
                ],
              ),
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Text(
                    ':',
                    textScaler: scale,
                    style: context.type.figure(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    if (!beside) return wheels;

    return Row(
      children: [
        Expanded(flex: 8, child: wheels),
        const SizedBox(width: RidgeSpace.xl),
        Expanded(flex: 5, child: widget.beside),
      ],
    );
  }
}
