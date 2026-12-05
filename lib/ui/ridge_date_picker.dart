import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/campus_clock.dart';
import '../theme/ridge_theme.dart';
import 'ridge_components.dart';

/// Dates are calendar values in SAST; no device-timezone conversion is needed.
Future<DateTime?> showScheduleDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime today,
  DateTime? firstDate,
  DateTime? lastDate,
  String confirmLabel = 'Show day',
}) => showModalBottomSheet<DateTime>(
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
  builder: (_) => ScheduleDatePicker(
    initialDate: initialDate,
    today: today,
    firstDate: firstDate,
    lastDate: lastDate,
    confirmLabel: confirmLabel,
  ),
);

class ScheduleDatePicker extends StatefulWidget {
  const ScheduleDatePicker({
    super.key,
    required this.initialDate,
    required this.today,
    this.firstDate,
    this.lastDate,
    this.confirmLabel = 'Show day',
  });

  final DateTime initialDate;
  final DateTime today;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String confirmLabel;

  @override
  State<ScheduleDatePicker> createState() => _ScheduleDatePickerState();
}

class _ScheduleDatePickerState extends State<ScheduleDatePicker> {
  late final first = _date(widget.firstDate ?? DateTime.utc(2000));
  late final last = _date(
    widget.lastDate ?? DateTime.utc(widget.today.year + 5, 12, 31),
  );
  late final firstYear = first.year;
  late final lastYear = last.year;
  late DateTime selected = _bounded(widget.initialDate);
  late DateTime month = DateTime.utc(selected.year, selected.month);
  late final pages = PageController(initialPage: _index(month));
  late final years = ScrollController(
    initialScrollOffset:
        ((month.year - firstYear) ~/ 4 - 2).clamp(0, 100) * 52.0,
  );
  bool choosingYear = false;

  DateTime _date(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  DateTime _bounded(DateTime value) {
    final date = _date(value);
    return date.isBefore(first)
        ? first
        : date.isAfter(last)
        ? last
        : date;
  }

  int _index(DateTime d) => (d.year - firstYear) * 12 + d.month - first.month;

  int get monthCount =>
      (last.year - first.year) * 12 + last.month - first.month + 1;

  bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _label(DateTime d) =>
      '${campusDays[d.weekday - 1]}, ${d.day} ${campusMonths[d.month - 1]} ${d.year}';

  void _move(int delta) {
    final target = (_index(month) + delta).clamp(_index(first), _index(last));
    if (context.reduceMotion) {
      pages.jumpToPage(target);
    } else {
      pages.animateToPage(
        target,
        duration: RidgeMotion.standard,
        curve: RidgeMotion.curve,
      );
    }
  }

  void _select(DateTime day) {
    HapticFeedback.selectionClick();
    setState(() => selected = day);
  }

  @override
  void dispose() {
    pages.dispose();
    years.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final duration = context.reduceMotion ? Duration.zero : RidgeMotion.quick;
    // Grow the day targets with the user's font size, and allow the sheet to
    // scroll on short screens rather than clipping its controls.
    final dayHeight = 48.0 + (MediaQuery.textScalerOf(context).scale(18) - 18);
    return SafeArea(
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
                  child: Text('Choose a date', style: RidgeType.display(28)),
                ),
                IconButton(
                  tooltip: 'Close date picker',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 21),
                ),
              ],
            ),
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: duration,
                layoutBuilder: (child, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?child],
                ),
                child: Text(
                  _label(selected),
                  key: ValueKey(selected),
                  style: TextStyle(fontSize: 14, color: c.ink2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: c.ink,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () =>
                          setState(() => choosingYear = !choosingYear),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              choosingYear
                                  ? 'Choose year'
                                  : '${campusMonths[month.month - 1]} ${month.year}',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnimatedRotation(
                            turns: choosingYear ? .5 : 0,
                            duration: duration,
                            child: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!choosingYear) ...[
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: _index(month) > _index(first)
                        ? () => _move(-1)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded, size: 22),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: _index(month) < _index(last)
                        ? () => _move(1)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded, size: 22),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 32 + dayHeight * 6,
              child: IndexedStack(
                index: choosingYear ? 1 : 0,
                children: [
                  Column(
                    key: const ValueKey('calendar'),
                    children: [
                      SizedBox(
                        height: 32,
                        child: Row(
                          children: [
                            for (final day in const [
                              'Mon',
                              'Tue',
                              'Wed',
                              'Thu',
                              'Fri',
                              'Sat',
                              'Sun',
                            ])
                              Expanded(
                                child: Center(
                                  child: Text(
                                    day,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: c.ink3,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: pages,
                          itemCount: monthCount,
                          physics: const ClampingScrollPhysics(),
                          onPageChanged: (index) {
                            HapticFeedback.selectionClick();
                            setState(
                              () => month = DateTime.utc(
                                firstYear,
                                first.month + index,
                              ),
                            );
                          },
                          itemBuilder: (context, index) => _days(
                            DateTime.utc(firstYear, first.month + index),
                            dayHeight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _years(dayHeight),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: c.line),
            const SizedBox(height: 16),
            Row(
              children: [
                RidgeButton(
                  label: 'Today',
                  variant: RidgeButtonStyle.outline,
                  onPressed: () {
                    final today = _date(widget.today);
                    _select(today);
                    setState(() {
                      month = DateTime.utc(today.year, today.month);
                      choosingYear = false;
                    });
                    // The calendar can be returning from the year chooser.
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && pages.hasClients) {
                        pages.jumpToPage(_index(today));
                      }
                    });
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: RidgeButton(
                    label: widget.confirmLabel,
                    onPressed: () => Navigator.pop(context, selected),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _years(double dayHeight) => GridView.builder(
    key: const ValueKey('years'),
    controller: years,
    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 4,
      mainAxisExtent: dayHeight,
      crossAxisSpacing: 8,
      mainAxisSpacing: 4,
    ),
    itemCount: lastYear - firstYear + 1,
    itemBuilder: (context, index) {
      final year = firstYear + index;
      return TextButton(
        style: TextButton.styleFrom(
          foregroundColor: year == month.year
              ? context.rc.onPrimary
              : context.rc.ink,
          backgroundColor: year == month.year
              ? context.rc.primary
              : Colors.transparent,
        ),
        onPressed: () {
          setState(() {
            month = DateTime.utc(year, month.month);
            if (month.isBefore(DateTime.utc(first.year, first.month))) {
              month = DateTime.utc(first.year, first.month);
            }
            if (month.isAfter(last)) {
              month = DateTime.utc(last.year, last.month);
            }
            choosingYear = false;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && pages.hasClients) pages.jumpToPage(_index(month));
          });
        },
        child: Text('$year'),
      );
    },
  );

  Widget _days(DateTime monthStart, double dayHeight) {
    final c = context.rc;
    final count = DateTime.utc(monthStart.year, monthStart.month + 1, 0).day;
    final offset = monthStart.weekday - 1;
    return Column(
      children: [
        for (var row = 0; row < 6; row++)
          SizedBox(
            height: dayHeight,
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final number = row * 7 + col - offset + 1;
                        if (number < 1 || number > count) {
                          return const SizedBox.shrink();
                        }
                        final day = DateTime.utc(
                          monthStart.year,
                          monthStart.month,
                          number,
                        );
                        final active = _same(day, selected);
                        final today = _same(day, widget.today);
                        return Padding(
                          padding: const EdgeInsets.all(2),
                          child: Semantics(
                            selected: active,
                            child: RidgePress(
                              label: '${_label(day)}${today ? ', today' : ''}',
                              onTap: day.isBefore(first) || day.isAfter(last)
                                  ? null
                                  : () => _select(day),
                              child: AnimatedContainer(
                                duration: context.reduceMotion
                                    ? Duration.zero
                                    : RidgeMotion.quick,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: active
                                      ? c.primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  border: today && !active
                                      ? Border.all(color: c.ink3)
                                      : null,
                                ),
                                child: Text(
                                  '$number',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: active || today
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color:
                                        day.isBefore(first) || day.isAfter(last)
                                        ? c.ink3.withValues(alpha: .4)
                                        : active
                                        ? c.onPrimary
                                        : c.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
