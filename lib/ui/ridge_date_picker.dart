import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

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
}) {
  final picker = GlobalKey<_ScheduleDatePickerState>();
  final selected = ValueNotifier(
    _bounded(initialDate, firstDate ?? _earliest, lastDate ?? _latest(today)),
  );
  Widget choice(BuildContext sheet) => _Choice(
    selected: selected,
    confirmLabel: confirmLabel,
    onToday:
        _bounded(today, firstDate ?? _earliest, lastDate ?? _latest(today)) ==
            _date(today)
        ? () => picker.currentState?._goTo(_date(today))
        : null,
  );
  return showRidgeSheet<DateTime>(
    context,
    title: 'Choose a date',
    builder: (sheet) => ScheduleDatePicker(
      key: picker,
      selected: selected,
      today: today,
      firstDate: firstDate,
      lastDate: lastDate,
      beside: choice(sheet),
    ),
    footer: (sheet) =>
        pickerIsWide(sheet) ? const SizedBox.shrink() : choice(sheet),
  );
}

/// Whether a picker has its button beside it. On a phone on its side, one below
/// would take the height that the picker needs.
bool pickerIsWide(BuildContext context) =>
    context.window.short && context.window.size.width >= 600;

final _earliest = DateTime.utc(2000);

DateTime _latest(DateTime today) => DateTime.utc(today.year + 5, 12, 31);

DateTime _date(DateTime d) => DateTime.utc(d.year, d.month, d.day);

DateTime _bounded(DateTime value, DateTime first, DateTime last) {
  final date = _date(value);
  return date.isBefore(_date(first))
      ? _date(first)
      : date.isAfter(_date(last))
      ? _date(last)
      : date;
}

String _label(DateTime d) => '${campusDate(d)} ${d.year}';

/// The chosen date in words, and the button that uses it.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.confirmLabel,
    required this.onToday,
  });

  final ValueNotifier<DateTime> selected;
  final String confirmLabel;

  /// Null when today cannot be chosen.
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: selected,
    builder: (context, date, _) {
      final words = Semantics(
        liveRegion: true,
        child: AnimatedSwitcher(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
          layoutBuilder: (child, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, ?child],
          ),
          child: SizedBox(
            key: ValueKey(date),
            width: double.infinity,
            child: Text(_label(date), style: context.type.lead),
          ),
        ),
      );
      final confirm = RidgeButton(
        label: confirmLabel,
        onPressed: () => Navigator.pop(context, date),
      );
      final today = onToday == null
          ? null
          : RidgeButton(
              label: 'Today',
              variant: RidgeButtonStyle.tonal,
              onPressed: onToday,
            );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RidgeSpace.m,
        children: [
          words,
          if (pickerIsWide(context)) ...[
            confirm,
            ?today,
          ] else
            Row(
              spacing: RidgeSpace.m,
              children: [
                ?today,
                Expanded(child: confirm),
              ],
            ),
        ],
      );
    },
  );
}

/// Months to slide through and a year to jump to. Today is the sun, the choice
/// is ink.
class ScheduleDatePicker extends StatefulWidget {
  const ScheduleDatePicker({
    super.key,
    required this.selected,
    required this.today,
    required this.beside,
    this.firstDate,
    this.lastDate,
  });

  final ValueNotifier<DateTime> selected;
  final DateTime today;
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// Shown next to the calendar when [pickerIsWide].
  final Widget beside;

  @override
  State<ScheduleDatePicker> createState() => _ScheduleDatePickerState();
}

class _ScheduleDatePickerState extends State<ScheduleDatePicker> {
  late final first = _date(widget.firstDate ?? _earliest);
  late final last = _date(widget.lastDate ?? _latest(widget.today));

  DateTime get selected => widget.selected.value;
  late DateTime month = DateTime.utc(selected.year, selected.month);
  late final pages = PageController(initialPage: _index(month));
  late final years = ScrollController(
    initialScrollOffset:
        ((month.year - first.year) ~/ 4 - 2).clamp(0, 100) * 52.0,
  );
  bool choosingYear = false;

  /// Keeps the month and the year list when the device turns.
  final _calendarKey = GlobalKey();

  bool _allowed(DateTime day) => !day.isBefore(first) && !day.isAfter(last);

  int _index(DateTime d) => (d.year - first.year) * 12 + d.month - first.month;

  void _move(int delta) {
    final target = (_index(month) + delta).clamp(0, _index(last));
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
    setState(() => widget.selected.value = day);
  }

  void _goTo(DateTime day) {
    _select(day);
    _show(day);
  }

  /// Shows [target]'s month, also when the calendar is still behind the years.
  void _show(DateTime target) {
    setState(() {
      month = DateTime.utc(target.year, target.month);
      choosingYear = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && pages.hasClients) pages.jumpToPage(_index(month));
    });
  }

  @override
  void dispose() {
    pages.dispose();
    years.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = context.reduceMotion ? Duration.zero : RidgeMotion.quick;
    final beside = pickerIsWide(context);
    // Day targets grow with the text, and the sheet scrolls on short screens.
    final dayHeight =
        (beside
            ? 34.0
            : context.window.size.height < 640
            ? 42.0
            : 46.0) +
        (MediaQuery.textScalerOf(context).scale(18) - 18);
    final calendar = Column(
      key: _calendarKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  container: true,
                  expanded: choosingYear,
                  child: RidgePress(
                    onTap: () => setState(() => choosingYear = !choosingYear),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              choosingYear
                                  ? 'Choose year'
                                  : '${campusMonths[month.month - 1]} ${month.year}',
                              style: context.type.lead,
                            ),
                          ),
                          const SizedBox(width: 7),
                          AnimatedRotation(
                            turns: choosingYear ? .5 : 0,
                            duration: duration,
                            child: Icon(
                              PhosphorIconsBold.caretDown,
                              size: 13,
                              color: context.rc.ink2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!choosingYear) ...[
              RidgeRoundButton(
                icon: PhosphorIconsRegular.caretLeft,
                label: 'Previous month',
                background: Colors.transparent,
                onTap: _index(month) > 0 ? () => _move(-1) : null,
              ),
              RidgeRoundButton(
                icon: PhosphorIconsRegular.caretRight,
                label: 'Next month',
                background: Colors.transparent,
                onTap: _index(month) < _index(last) ? () => _move(1) : null,
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 28 + dayHeight * 6,
          child: IndexedStack(
            index: choosingYear ? 1 : 0,
            sizing: StackFit.expand,
            children: [
              _fade(!choosingYear, _calendar(dayHeight)),
              _fade(choosingYear, _years(dayHeight)),
            ],
          ),
        ),
      ],
    );
    if (!beside) return calendar;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 8, child: calendar),
        const SizedBox(width: RidgeSpace.xl),
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: widget.beside,
          ),
        ),
      ],
    );
  }

  Widget _fade(bool shown, Widget child) => AnimatedOpacity(
    opacity: shown ? 1 : 0,
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    child: child,
  );

  Widget _calendar(double dayHeight) => LayoutBuilder(
    builder: (context, box) => MediaQuery.withClampedTextScaling(
      // Seven to a row leave no room for the largest text. All numbers stop
      // growing together, when two digits fill their place.
      maxScaleFactor: math.max(1, (box.maxWidth / 7 - 18) / 22),
      child: _pagedDays(dayHeight),
    ),
  );

  Widget _pagedDays(double dayHeight) => Column(
    children: [
      SizedBox(
        height: 28,
        child: ExcludeSemantics(
          child: Row(
            children: [
              for (final day in campusDays)
                Expanded(
                  child: Center(
                    child: Text(
                      day.substring(0, 3),
                      maxLines: 1,
                      softWrap: false,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.3),
                      style: context.type.micro.copyWith(
                        color: context.rc.ink3,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      Expanded(
        child: PageView.builder(
          controller: pages,
          itemCount: _index(last) + 1,
          physics: const ClampingScrollPhysics(),
          onPageChanged: (index) {
            HapticFeedback.selectionClick();
            setState(
              () => month = DateTime.utc(first.year, first.month + index),
            );
          },
          itemBuilder: (context, index) =>
              _days(DateTime.utc(first.year, first.month + index), dayHeight),
        ),
      ),
    ],
  );

  Widget _years(double dayHeight) => GridView.builder(
    controller: years,
    padding: EdgeInsets.zero,
    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 4,
      mainAxisExtent: dayHeight,
      crossAxisSpacing: 8,
      mainAxisSpacing: 6,
    ),
    itemCount: last.year - first.year + 1,
    itemBuilder: (context, index) {
      final year = first.year + index;
      final active = year == month.year;
      return Semantics(
        container: true,
        selected: active,
        child: RidgePress(
          haptic: true,
          onTap: () {
            final target = DateTime.utc(year, month.month);
            final earliest = DateTime.utc(first.year, first.month);
            _show(
              target.isBefore(earliest)
                  ? earliest
                  : target.isAfter(last)
                  ? last
                  : target,
            );
          },
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: active ? context.rc.primary : Colors.transparent,
              shape: ridgeShape(RidgeRadius.tile),
            ),
            child: Center(
              child: Text(
                '$year',
                style: context.type.label.copyWith(
                  color: active ? context.rc.onPrimary : null,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _days(DateTime monthStart, double dayHeight) {
    final count = DateTime.utc(monthStart.year, monthStart.month + 1, 0).day;
    final offset = monthStart.weekday - 1;
    final today = _date(widget.today);
    return Column(
      children: [
        for (var row = 0; row < 6; row++)
          SizedBox(
            height: dayHeight,
            child: Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: switch (row * 7 + column - offset + 1) {
                      final number when number >= 1 && number <= count => () {
                        final day = DateTime.utc(
                          monthStart.year,
                          monthStart.month,
                          number,
                        );
                        return _PickerDay(
                          day: day,
                          label: _label(day),
                          selected: day == selected,
                          today: day == today,
                          onTap: _allowed(day) ? () => _select(day) : null,
                        );
                      }(),
                      _ => const SizedBox.shrink(),
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PickerDay extends StatelessWidget {
  const _PickerDay({
    required this.day,
    required this.label,
    required this.selected,
    required this.today,
    required this.onTap,
  });

  final DateTime day;
  final String label;
  final bool selected;
  final bool today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Semantics(
      container: true,
      selected: selected,
      child: RidgePress(
        label: '$label${today ? ', today' : ''}',
        onTap: onTap,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: selected ? c.primary : c.primary.withValues(alpha: 0),
            shape: ridgeShape(RidgeRadius.tile),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: today
                ? ShapeDecoration(color: c.sun, shape: const StadiumBorder())
                : null,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${day.day}',
                maxLines: 1,
                softWrap: false,
                style: context.type.lead.copyWith(
                  fontWeight: selected || today ? null : FontWeight.w400,
                  color: today
                      ? c.onSun
                      : onTap == null
                      ? c.ink3.withValues(alpha: .45)
                      : selected
                      ? c.onPrimary
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
