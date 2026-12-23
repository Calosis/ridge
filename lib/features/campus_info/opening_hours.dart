import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/campus_info/usual_hours.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';

/// The one look of opening hours in Ridge: the hours large, and under them
/// everybody they are true of. Nothing is drawn, so nothing needs explaining.
class HoursGroups extends StatelessWidget {
  const HoursGroups(this.groups, {super.key});

  final List<HoursGroupLines> groups;

  @override
  Widget build(BuildContext context) => RidgeCard(
    padding: const EdgeInsets.symmetric(vertical: RidgeSpace.s),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, group) in groups.indexed) ...[
          if (index > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: RidgeSpace.s),
              child: Divider(
                indent: RidgeSpace.l,
                endIndent: RidgeSpace.l,
                color: context.rc.line.withValues(alpha: .7),
              ),
            ),
          group,
        ],
      ],
    ),
  );
}

/// One line of hours with the names it belongs to.
class HoursGroupLines extends StatelessWidget {
  const HoursGroupLines({
    super.key,
    required this.hours,
    required this.names,
    this.days = '',
    this.quiet = false,
  });

  /// "08:30 to 17:00".
  final String hours;

  /// "Monday to Friday", for hours that are not those of one date.
  final String days;

  /// A [HoursName] each, or another row.
  final List<Widget> names;

  /// Closed, or not known.
  final bool quiet;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          RidgeSpace.l,
          RidgeSpace.s,
          RidgeSpace.l,
          RidgeSpace.xs,
        ),
        // Each row says its hours by itself.
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                hours,
                style: quiet
                    ? context.type.lead.copyWith(color: context.rc.ink2)
                    : context.type.figure(25, tabular: true),
              ),
              if (days.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(days, style: context.type.lead),
              ],
            ],
          ),
        ),
      ),
      ...names,
    ],
  );
}

/// A library, or anything else with a page of its own.
class HoursName extends StatelessWidget {
  const HoursName({
    super.key,
    required this.name,
    required this.spoken,
    required this.onTap,
    this.notes = const [],
    this.selected = false,
  });

  final String name;

  /// The whole row for a screen reader, with the hours.
  final String spoken;
  final List<String> notes;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    selected: selected ? true : null,
    child: RidgePress(
      onTap: onTap,
      depth: .985,
      label: spoken,
      child: AnimatedContainer(
        duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
        constraints: const BoxConstraints(minHeight: 44),
        margin: const EdgeInsets.symmetric(horizontal: RidgeSpace.s),
        padding: const EdgeInsets.symmetric(
          horizontal: RidgeSpace.s,
          vertical: RidgeSpace.s,
        ),
        decoration: ShapeDecoration(
          color: context.rc.neutralFill.withValues(
            alpha: selected ? context.rc.neutralFill.a : 0,
          ),
          shape: ridgeShape(RidgeRadius.tile),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(name, style: context.type.body),
                  for (final note in notes)
                    Text(note, style: context.type.meta),
                ],
              ),
            ),
            const SizedBox(width: RidgeSpace.s),
            Icon(
              PhosphorIconsRegular.caretRight,
              size: 16,
              color: context.rc.ink3,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Days and their hours, line by line. The hours stand in a column of their own
/// as long as neither side has to break.
class HoursTable extends StatelessWidget {
  const HoursTable(this.lines, {super.key, this.alongside = const []});

  final List<HoursLine> lines;

  /// Lines of the other tables on the page. The hours in all of them begin at
  /// the same edge.
  final List<HoursLine> alongside;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      double width(String text, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      // The days may break between words, never inside "Wednesday".
      final most = box.maxWidth - RidgeSpace.l - scaler.scale(88);
      final sentences = <HoursLine>{};
      var widest = 0.0;
      for (final line in [...lines, ...alongside]) {
        final own = width(line.hours, line._hours(context));
        // A sentence in place of a time goes under its days, by itself.
        line.words && own > most
            ? sentences.add(line)
            : widest = math.max(widest, own);
      }
      final column = widest <= most ? widest.ceilToDouble() + 1 : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, line) in lines.indexed) ...[
            if (index > 0)
              Divider(color: context.rc.line.withValues(alpha: .7)),
            _HoursTableRow(
              line,
              column: sentences.contains(line) ? null : column,
            ),
          ],
        ],
      );
    },
  );
}

@immutable
class HoursLine {
  const HoursLine(this.days, this.hours, {this.note, this.words = false});

  /// "Monday to Thursday". Empty for a remark about all of them.
  final String days;

  /// "08:30 to 17:00". Hours with a break take a line for each part.
  final String hours;

  /// "Today is Wednesday". A line with a note stands out by its weight.
  final String? note;

  /// [hours] is not a time: "Closed", "Not published yet", "By appointment".
  final bool words;

  TextStyle _days(BuildContext context) =>
      note == null ? context.type.body : context.type.lead;

  TextStyle _hours(BuildContext context) => words
      ? context.type.body.copyWith(color: context.rc.ink2)
      : context.type.figure(18, tabular: true).copyWith(height: 1.25);
}

class _HoursTableRow extends StatelessWidget {
  const _HoursTableRow(this.line, {required this.column});

  final HoursLine line;

  /// How wide the hours are. Null puts them under the days.
  final double? column;

  @override
  Widget build(BuildContext context) {
    final days = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.days.isNotEmpty) Text(line.days, style: line._days(context)),
        if (line.note case final note?) Text(note, style: context.type.meta),
      ],
    );
    final hours = Text(line.hours, style: line._hours(context));
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: column == null || line.days.isEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [days, hours],
              )
            : Row(
                children: [
                  Expanded(child: days),
                  const SizedBox(width: RidgeSpace.l),
                  SizedBox(width: column, child: hours),
                ],
              ),
      ),
    );
  }
}

/// Hours that a service prints for days of the week rather than for dates. They
/// never say "open now", since nobody has promised today.
class UsualHoursTable extends StatelessWidget {
  const UsualHoursTable(this.hours, {super.key, this.alongside = const []});

  final List<UsualHours> hours;

  /// The hours in the other cards of the page, so that all times start at the
  /// same edge.
  final List<UsualHours> alongside;

  static HoursLine _line(UsualHours hours) =>
      HoursLine(hours.daysWords, hours.timeWords, words: hours.span == null);

  @override
  Widget build(BuildContext context) {
    final periods = <String, List<HoursLine>>{};
    for (final line in hours) {
      (periods[line.period] ??= []).add(_line(line));
    }
    final all = [
      for (final lines in periods.values) ...lines,
      ...alongside.map(_line),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: period, value: lines) in periods.entries) ...[
          if (period.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                top: period == periods.keys.first ? RidgeSpace.s : RidgeSpace.l,
              ),
              child: Text(
                period,
                style: context.type.label.copyWith(color: context.rc.ink2),
              ),
            ),
          HoursTable(lines, alongside: all),
        ],
      ],
    );
  }
}
