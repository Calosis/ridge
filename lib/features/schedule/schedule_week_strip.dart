import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../data/exams/exam_details.dart' show isExamComplete;
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'day_travel.dart';
import 'schedule_agenda.dart';

/// Seven days to tap, and weeks to swipe through. The selection follows
/// [travel], so it moves with the finger that is moving the day below.
class ScheduleWeekStrip extends StatefulWidget {
  const ScheduleWeekStrip({
    super.key,
    required this.travel,
    required this.now,
    required this.eventsOn,
    required this.onSelect,
    this.axis,
  });

  final DayTravel travel;

  /// Set where the days head the columns of a week: the width of the hours to
  /// their left. The columns show the events, so the days need no words.
  final double? axis;

  /// Campus time.
  final DateTime now;

  /// What is known about a day. Says nothing about weeks that have not loaded.
  final List<StudentEvent> Function(DateTime day) eventsOn;
  final ValueChanged<DateTime> onSelect;

  static TextScaler _scaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);

  /// One line of days where height is scarce, such as on a phone on its side.
  static double heightOf(BuildContext context, {bool marked = true}) {
    final scaler = _scaler(context);
    if (context.window.short) return _below + 16 + scaler.scale(30);
    return _below + (marked ? 45 : 42) + scaler.scale(marked ? 39 : 36);
  }

  /// How far the card of the week stands in the landscape above it.
  static double riseOf(BuildContext context) => context.window.short ? 10 : 16;

  @override
  State<ScheduleWeekStrip> createState() => _ScheduleWeekStripState();
}

/// Between the card of the week and what scrolls away under it.
const _below = RidgeSpace.s;

/// Between the edge of the card and the chosen day.
const _inside = 4.0;

class _ScheduleWeekStripState extends State<ScheduleWeekStrip> {
  static const _origin = 100000;

  late final DateTime anchor = _monday(widget.travel.day);

  // Without its own place in page storage, it would read the vertical scroll
  // position of the page as a week.
  late final PageController pages = PageController(
    initialPage: _origin,
    keepPage: false,
  );
  int page = _origin;

  static DateTime _monday(DateTime day) =>
      day.subtract(Duration(days: day.weekday - 1));

  int _pageOf(DateTime day) =>
      _origin + _monday(day).difference(anchor).inDays ~/ 7;

  @override
  void initState() {
    super.initState();
    widget.travel.addListener(_follow);
  }

  /// Turns to the week of the selected day when something else chose it.
  void _follow() {
    final target = _pageOf(widget.travel.day);
    if (target == page) return;

    final near = (target - page).abs() == 1;
    page = target;
    if (!pages.hasClients) return;
    if (near && !context.reduceMotion) {
      pages.animateToPage(
        target,
        duration: RidgeMotion.emphasized,
        curve: RidgeMotion.enter,
      );
    } else {
      pages.jumpToPage(target);
    }
  }

  void _turned(int next) {
    if (next == page) return;

    final weeks = next - page;
    page = next;
    HapticFeedback.selectionClick();
    widget.onSelect(widget.travel.day.add(Duration(days: weeks * 7)));
  }

  void _step(int weeks) =>
      widget.onSelect(widget.travel.day.add(Duration(days: weeks * 7)));

  @override
  void dispose() {
    widget.travel.removeListener(_follow);
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: ScheduleWeekStrip._scaler(context)),
    child: Semantics(
      container: true,
      label: 'Week',
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Previous week'): () => _step(-1),
        const CustomSemanticsAction(label: 'Next week'): () => _step(1),
      },
      child: Padding(
        // Over the columns of the week, when there are any.
        padding: EdgeInsets.only(left: widget.axis ?? 0, bottom: _below),
        child: RidgeCard(
          padding: EdgeInsets.zero,
          child: RepaintBoundary(
            child: PageView.builder(
              key: const ValueKey('schedule-weeks'),
              controller: pages,
              onPageChanged: _turned,
              itemBuilder: (context, index) => _Week(
                monday: anchor.add(Duration(days: (index - _origin) * 7)),
                strip: widget,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Week extends StatelessWidget {
  const _Week({required this.monday, required this.strip});

  final DateTime monday;
  final ScheduleWeekStrip strip;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth / 7;
      final line = context.window.short;
      final marked = strip.axis == null;
      final marks = [
        for (var i = 0; i < 7; i++) _marksOf(monday.add(Duration(days: i))),
      ];
      Widget row(DateTime chosen, {required bool selected}) => Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: _Day(
                day: monday.add(Duration(days: i)),
                today: dateOnly(strip.now) == monday.add(Duration(days: i)),
                selected: selected,
                chosen: chosen == monday.add(Duration(days: i)),
                marks: marks[i],
                marked: marked,
                line: line,
                initial: width < 62,
                onTap: () => strip.onSelect(monday.add(Duration(days: i))),
              ),
            ),
        ],
      );
      // Only the selection moves with the finger; the days stay as they are.
      DateTime? chosen;
      late Widget days, inked;
      return ListenableBuilder(
        listenable: strip.travel,
        builder: (context, _) {
          final at = strip.travel.selection - DayTravel.number(monday);
          if (chosen != strip.travel.day) {
            chosen = strip.travel.day;
            days = row(chosen!, selected: false);
            inked = row(chosen!, selected: true);
          }
          final pill = Rect.fromLTRB(
            width * at + _inside,
            _inside,
            width * (at + 1) - _inside,
            box.maxHeight - _inside,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              days,
              if (at > -1 && at < 7)
                // The same days in the selection's ink, seen only through it.
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: ClipPath(
                      clipper: _PillClipper(pill),
                      child: ColoredBox(
                        color: context.rc.primary,
                        child: inked,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
  );

  _Marks _marksOf(DateTime day) {
    final events = strip.eventsOn(day);
    if (events.isEmpty) return const _Marks();

    final exams = events.where(isExam).toList();
    final instant = strip.now.subtract(const Duration(hours: 2));
    final done =
        exams.isNotEmpty && exams.every((e) => isExamComplete(e, instant));
    final others = events.length - exams.length;
    return _Marks(
      word: exams.isNotEmpty
          ? 'Exam'
          : events.any((event) => agendaKind(event) == AgendaKind.test)
          ? 'Test'
          : null,
      gone: exams.isEmpty ? day.isBefore(dateOnly(strip.now)) : done,
      passed: done,
      label: [
        if (others > 0) '$others ${others == 1 ? 'event' : 'events'}',
        if (exams.isNotEmpty) done ? 'exams done' : 'exam',
      ].join(', '),
    );
  }
}

/// What to know about a day before opening it. How full it is, the day itself
/// says in words.
class _Marks {
  const _Marks({
    this.word,
    this.gone = false,
    this.passed = false,
    this.label = '',
  });

  /// "Exam" or "Test", under the date.
  final String? word;

  /// That is behind the student.
  final bool gone;

  /// Every exam of the day is written.
  final bool passed;

  /// For a screen reader.
  final String label;
}

class _PillClipper extends CustomClipper<Path> {
  const _PillClipper(this.pill);

  final Rect pill;

  @override
  Path getClip(Size size) => ridgeShape(RidgeRadius.control).getOuterPath(pill);

  @override
  bool shouldReclip(covariant _PillClipper old) => old.pill != pill;
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.today,
    required this.selected,
    required this.chosen,
    required this.marks,
    required this.marked,
    required this.line,
    required this.initial,
    required this.onTap,
  });

  /// Shows [marks]. They are always read out.
  final bool marked;

  /// Weekday and date on one line.
  final bool line;

  /// One letter for the weekday, when the line has no room for three.
  final bool initial;
  final DateTime day;
  final bool today;

  /// Drawn in the ink of the selection, which moves over it.
  final bool selected;
  final bool chosen;
  final _Marks marks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      selected: chosen,
      child: RidgePress(
        key: selected
            ? null
            : ValueKey('calendar-day-${day.year}-${day.month}-${day.day}'),
        haptic: true,
        label: [
          campusDate(day),
          if (today) 'today',
          if (marks.label.isNotEmpty) marks.label,
        ].join(', '),
        onTap: onTap,
        child: line ? _line(context) : _stack(context),
      ),
    );
  }

  Widget _stack(BuildContext context) => Column(
    children: [
      const SizedBox(height: _inside + 7),
      _within(_weekday(context, 3)),
      const SizedBox(height: 2),
      _within(_number(context, 30)),
      if (marked && marks.word != null)
        Padding(
          // Clear of the edges of the selection.
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              spacing: 3,
              children: [
                if (marks.passed)
                  Icon(
                    PhosphorIconsFill.checkCircle,
                    size: 11,
                    color: selected ? context.rc.onPrimary : context.rc.fynbos,
                  ),
                Text(
                  marks.word!,
                  style: context.type.micro.copyWith(
                    height: 1,
                    color: selected
                        ? context.rc.onPrimary
                        : marks.gone
                        ? context.rc.ink3
                        : context.rc.link,
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  /// Large text stays inside the selection.
  Widget _within(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _inside + 3),
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );

  Widget _line(BuildContext context) => Column(
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _weekday(context, initial ? 1 : 3),
              SizedBox(width: initial ? 1 : 5),
              _number(context, 27),
            ],
          ),
        ),
      ),
      const SizedBox(height: 3),
    ],
  );

  Widget _weekday(BuildContext context, int letters) => Text(
    campusDays[day.weekday - 1].substring(0, letters),
    maxLines: 1,
    softWrap: false,
    style: context.type.micro.copyWith(
      color: selected ? context.rc.onPrimary : context.rc.ink3,
    ),
  );

  /// Today stands on the sun, selected or not.
  Widget _number(BuildContext context, double size) {
    final c = context.rc;
    final disc = MediaQuery.textScalerOf(context).scale(size);
    return Container(
      width: disc,
      height: disc,
      alignment: Alignment.center,
      decoration: today
          ? BoxDecoration(color: c.sun, shape: BoxShape.circle)
          : null,
      child: Text(
        '${day.day}',
        maxLines: 1,
        softWrap: false,
        style: context.type
            .figure(line ? 17 : 19)
            .copyWith(
              color: today
                  ? c.onSun
                  : selected
                  ? c.onPrimary
                  : c.ink,
            ),
      ),
    );
  }
}
