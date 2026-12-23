import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus/uct_content.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/clubs/club_directory.dart';
import '../../data/clubs/practice_times.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/campus_explorer.dart';
import '../personal/personal_sheets.dart';
import '../campus/live_campus_page.dart';

/// "Monday and Wednesday", "Monday to Thursday", "Tuesday, Friday and Sunday".
String weekdayWords(Iterable<int> weekdays) {
  final days = weekdays.toSet().toList()..sort();
  final names = [for (final day in days) campusDays[day - 1]];
  if (days.length > 2 && days.last - days.first == days.length - 1) {
    return '${names.first} to ${names.last}';
  }
  if (names.length < 2) return names.join();
  return '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

/// The next time [practice] starts at or after [now], as campus time.
DateTime nextPractice(Practice practice, DateTime now) {
  for (var ahead = 0; ahead < 8; ahead++) {
    final start = DateTime.utc(
      now.year,
      now.month,
      now.day + ahead,
      0,
      practice.hours.from,
    );
    if (!practice.weekdays.contains(start.weekday)) continue;
    if (ahead > 0 || now.hour * 60 + now.minute <= practice.hours.from) {
      return start;
    }
  }
  throw ArgumentError.value(practice.weekdays, 'weekdays');
}

/// The building [place] is in, when Ridge's map has exactly that one: "Sports
/// Centre" for "UCT Sports Centre Hall 1".
CampusPosition? placeOnMap(CampusStore store, String place) {
  final explorer = CampusExplorer(store.content);
  for (final part in [place, ...place.split(RegExp('[,/]'))]) {
    final building = part.trim().replaceFirst(
      RegExp(r'\s+Hall\s+\d+$', caseSensitive: false),
      '',
    );
    final bare = building.replaceFirst(RegExp('^UCT '), '');
    if (explorer.matchVenue(building) ?? explorer.matchVenue(bare)
        case final found?) {
      return found;
    }
  }
  return null;
}

/// When a club meets: the week at a glance, then every time with its place and
/// a way into the student's own calendar.
class ClubTimesCard extends StatefulWidget {
  const ClubTimesCard({
    super.key,
    required this.name,
    required this.times,
    required this.store,
    required this.paint,
    this.listYear,
  });

  /// Of the club, for the entry in the calendar.
  final String name;
  final ClubTimes times;
  final CampusStore store;
  final RidgePaint paint;

  /// The last year that UCT Sport's list of times speaks of.
  final int? listYear;

  /// What to know before somebody goes there. It stands above the times.
  String? _caution(DateTime now) {
    if (times.fromClub) {
      return times.differ
          ? 'UCT Sport’s list has other times. Ask the club first.'
          : times.more
          ? 'There are more times in the club’s own words below.'
          : null;
    }
    final said = switch (listYear) {
      final year? when year < now.year => 'UCT Sport’s list is from $year.',
      _ => 'From UCT Sport’s list.',
    };
    return times.more
        ? '$said The club gives its own times below.'
        : '$said Ask the club first.';
  }

  @override
  State<ClubTimesCard> createState() => _ClubTimesCardState();
}

class _ClubTimesCardState extends State<ClubTimesCard> {
  /// More than this many rows are a wall. Hockey alone has nine teams.
  static const _few = 4;

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final ClubTimesCard(:times, :paint, :name, :store) = widget;
    final folds = !_all && times.practices.length > _few + 1;
    return RidgeCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget._caution(ClockScope.now(context)) case final caution?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      PhosphorIconsRegular.info,
                      size: 17,
                      color: context.rc.ink2,
                    ),
                  ),
                  const SizedBox(width: RidgeSpace.s),
                  Expanded(child: Text(caution, style: context.type.meta)),
                ],
              ),
            ),
          if (times.practices.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
              child: _Week(times.practices, paint),
            ),
          for (final (index, practice)
              in times.practices.take(folds ? _few : 99).indexed) ...[
            if (index > 0) const _Hairline(),
            _PracticeRow(
              name: name,
              practice: practice,
              store: store,
              paint: paint,
            ),
          ],
          if (folds) ...[
            const _Hairline(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: RidgeButton(
                  label: 'Show all ${times.practices.length}',
                  variant: RidgeButtonStyle.quiet,
                  small: true,
                  onPressed: () => setState(() => _all = true),
                ),
              ),
            ),
          ],
          for (final text in times.listed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Text(text, style: context.type.body),
            ),
        ],
      ),
    );
  }
}

class _Hairline extends StatelessWidget {
  const _Hairline();

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: const EdgeInsets.symmetric(horizontal: 16),
    color: context.rc.line.withValues(alpha: .7),
  );
}

/// Seven days, and on those with a practice the hour it starts. The rows below
/// say the same in words, so a screen reader skips this.
class _Week extends StatelessWidget {
  const _Week(this.practices, this.paint);

  final List<Practice> practices;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var day = 1; day <= 7; day++)
            Expanded(child: _day(context, c, day)),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, RidgeColors c, int day) {
    final starts = [
      for (final practice in practices)
        if (practice.weekdays.contains(day)) practice.hours.from,
    ]..sort();
    final on = starts.isNotEmpty;
    return Column(
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? paint.solid : null,
          ),
          child: Text(
            campusDays[day - 1][0],
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: 1.3),
            style: context.type.label.copyWith(
              color: on ? paint.onSolid : c.ink3,
            ),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            on ? clock(starts.first) : ' ',
            style: context.type.micro.copyWith(color: c.ink2),
          ),
        ),
      ],
    );
  }
}

class _PracticeRow extends StatelessWidget {
  const _PracticeRow({
    required this.name,
    required this.practice,
    required this.store,
    required this.paint,
  });

  final String name;
  final Practice practice;
  final CampusStore store;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final days = weekdayWords(practice.weekdays);
    final what = [
      if (practice.who.isNotEmpty) practice.who,
      if (practice.note.isNotEmpty) practice.note,
    ].join(', ');
    final place = practice.place;
    final building = place.isEmpty ? null : placeOnMap(store, place);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (what.isNotEmpty)
                        Text(
                          what,
                          style: context.type.micro.copyWith(color: paint.tone),
                        ),
                      Text(days, style: context.type.lead),
                      Text(
                        spanWords(practice.hours),
                        style: context.type.body.copyWith(color: c.ink2),
                      ),
                      if (place.isNotEmpty && building == null)
                        Text(place, style: context.type.meta),
                    ],
                  ),
                ),
                if (building != null)
                  RidgePress(
                    onTap: () => ridgePush<void>(
                      context,
                      LiveCampusPage(
                        store: store,
                        initialPosition: building.id,
                      ),
                    ),
                    label: '$place. Show on the map',
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 36),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            PhosphorIconsRegular.mapPin,
                            size: 16,
                            color: c.link,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              place,
                              style: context.type.meta.copyWith(color: c.link),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: RidgeSpace.s),
          RidgeRoundButton(
            icon: PhosphorIconsRegular.calendarPlus,
            label: 'Add $days to my calendar',
            background: c.neutralFill,
            onTap: () => _add(context),
          ),
        ],
      ),
    );
  }

  /// Opens the sheet with everything filled in. The student decides.
  Future<void> _add(BuildContext context) async {
    final start = nextPractice(practice, ClockScope.now(context));
    await addPersonalItem(
      context,
      store,
      start: start,
      end: start.add(
        Duration(minutes: practice.hours.to - practice.hours.from),
      ),
      title: switch (practice.who) {
        '' => name,
        // "Rugby - Women" in UCT Sport's list.
        final who when who.startsWith(name) => who,
        final who => '$name: $who',
      },
      place: practice.place,
      weekdays: practice.weekdays.toSet(),
    );
  }
}
