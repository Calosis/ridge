import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

Future<TimeOfDay?> showRidgeTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) => showModalBottomSheet<TimeOfDay>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: context.rc.canvas,
  constraints: Theme.of(context).platform == TargetPlatform.android
      ? null
      : const BoxConstraints(maxWidth: 480),
  sheetAnimationStyle: context.reduceMotion
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: RidgeMotion.standard,
          reverseDuration: RidgeMotion.exit,
        ),
  builder: (_) => _TimePicker(initialTime: initialTime),
);

class _TimePicker extends StatefulWidget {
  const _TimePicker({required this.initialTime});

  final TimeOfDay initialTime;

  @override
  State<_TimePicker> createState() => _TimePickerState();
}

class _TimePickerState extends State<_TimePicker> {
  late TimeOfDay time = widget.initialTime;
  late final hours = FixedExtentScrollController(initialItem: time.hour);
  late final minutes = FixedExtentScrollController(initialItem: time.minute);

  @override
  void dispose() {
    hours.dispose();
    minutes.dispose();
    super.dispose();
  }

  Widget wheel(
    String label,
    int count,
    FixedExtentScrollController controller,
    ValueChanged<int> changed,
  ) => Expanded(
    child: Column(
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: context.rc.ink2)),
        const SizedBox(height: 8),
        Expanded(
          child: CupertinoPicker(
            scrollController: controller,
            itemExtent: 48 + (MediaQuery.textScalerOf(context).scale(20) - 20),
            onSelectedItemChanged: changed,
            selectionOverlay: CupertinoPickerDefaultSelectionOverlay(
              background: context.rc.primary.withValues(alpha: .07),
            ),
            children: [
              for (var i = 0; i < count; i++)
                Center(
                  child: Text(
                    i.toString().padLeft(2, '0'),
                    style: TextStyle(fontSize: 24, color: context.rc.ink),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Choose a time', style: RidgeType.display(28)),
              ),
              IconButton(
                tooltip: 'Close time picker',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 21),
              ),
            ],
          ),
          Text(
            '24-hour time · SAST',
            style: TextStyle(fontSize: 14, color: context.rc.ink2),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 240 + (MediaQuery.textScalerOf(context).scale(24) - 24) * 3,
            child: Row(
              children: [
                wheel(
                  'Hour',
                  24,
                  hours,
                  (value) => setState(
                    () => time = TimeOfDay(hour: value, minute: time.minute),
                  ),
                ),
                const SizedBox(width: 16),
                wheel(
                  'Minute',
                  60,
                  minutes,
                  (value) => setState(
                    () => time = TimeOfDay(hour: time.hour, minute: value),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          RidgeButton(
            label: 'Set time',
            onPressed: () => Navigator.pop(context, time),
          ),
        ],
      ),
    ),
  );
}
