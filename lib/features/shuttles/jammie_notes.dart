import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/live/live.dart';
import '../../data/shuttles/shuttle_advice.dart';
import '../../data/shuttles/shuttle_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import 'next_jammie.dart';
import 'shuttle_components.dart';

export '../../data/shuttles/shuttle_advice.dart' show jammieAdvice;

/// How early UCT asks passengers to be at the stop. Null while that is not
/// known, or known only from a copy too old to go by.
Duration? jammieEarly(CampusStore store, DateTime now) =>
    switch (store.live.feed(jammieAdvice).value) {
      final LiveCopy<JammieAdvice> copy when copy.isCurrent(now) =>
        copy.value.early,
      _ => null,
    };

/// Asks for UCT's advice and government's holidays while the Jammie page in
/// [child] is open, for anything on it that depends on them.
class JammieAdviceScope extends StatelessWidget {
  const JammieAdviceScope({
    super.key,
    required this.store,
    required this.child,
  });

  final CampusStore store;
  final Widget child;

  /// See [jammieEarly].
  static Duration? early(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Advice>()?.early;

  /// See [jammieHolidays].
  static PublicHolidays? holidays(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Advice>()?.holidays;

  /// The timetables that UCT's page links to. An old copy will do, since each
  /// has its own dates.
  static List<JammieSheet> sheets(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Advice>()?.sheets ?? const [];

  /// What UCT asks passengers to note.
  static List<JammieNote> notes(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Advice>()?.notes ?? const [];

  /// The maps that UCT's page links to.
  static List<JammieMap> maps(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Advice>()?.maps ?? const [];

  @override
  Widget build(BuildContext context) => LiveBuilder(
    feed: store.live.feed(publicHolidays),
    builder: (context, _) => LiveBuilder(
      feed: store.live.feed(jammieAdvice),
      builder: (context, advice) => _Advice(
        early: jammieEarly(store, ClockScope.now(context)),
        holidays: jammieHolidays(store),
        sheets: advice.valueOrNull?.sheets ?? const [],
        notes: advice.valueOrNull?.notes ?? const [],
        maps: advice.valueOrNull?.maps ?? const [],
        child: child,
      ),
    ),
  );
}

class _Advice extends InheritedWidget {
  const _Advice({
    required this.early,
    required this.holidays,
    required this.sheets,
    required this.notes,
    required this.maps,
    required super.child,
  });

  final Duration? early;
  final PublicHolidays? holidays;
  final List<JammieSheet> sheets;
  final List<JammieNote> notes;
  final List<JammieMap> maps;

  @override
  bool updateShouldNotify(_Advice old) =>
      old.early != early ||
      old.holidays != holidays ||
      old.sheets != sheets ||
      old.notes != notes ||
      old.maps != maps;
}

/// What UCT's page says about this very [day], next to its times.
class JammieDayNotes extends StatelessWidget {
  const JammieDayNotes({super.key, required this.day, required this.holiday});

  final DateTime day;
  final bool holiday;

  @override
  Widget build(BuildContext context) {
    final notes = jammieNotesOn(
      JammieAdviceScope.notes(context),
      day,
      holiday: holiday,
    );
    if (notes.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: RidgeSpace.m),
      child: RidgeNote(
        notes.join('\n'),
        title: 'UCT says about this day',
        tone: RidgeTone.caution,
      ),
    );
  }
}

/// Says which routes are left out on [day], and leads to UCT's timetables for
/// them where Ridge could not read the times.
class JammieLeftOut extends StatelessWidget {
  const JammieLeftOut({
    super.key,
    required this.store,
    required this.routes,
    required this.day,
    required this.now,
  });

  final CampusStore store;

  /// With a stop here, but not with a timetable for [day].
  final List<ShuttleRoute> routes;
  final DateTime day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final sheets = jammieUnread(
      store.routes,
      JammieAdviceScope.sheets(context),
      day,
    );
    final routes = [
      for (final route in this.routes)
        if (jammieSheetFor(sheets, route, day) == null) route,
    ];
    if (routes.isEmpty && sheets.isEmpty) return const SizedBox.shrink();

    final when = day == shuttleDay(now) ? 'today' : 'on that day';
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RidgeSpace.m,
        children: [
          RidgeNote(
            [
              if (routes.isNotEmpty)
                'Ridge has no times for ${jammieRouteNames(routes)} $when.',
              if (sheets.isNotEmpty)
                'Times for '
                    '${sheets.map((sheet) => sheet.title.split(':').first).join(', ')} '
                    'are only in UCT’s ${sheets.length == 1 ? 'PDF' : 'PDFs'}:',
            ].join(' '),
          ),
          if (sheets.isNotEmpty) JammieSheetRows(sheets, toOpen: true),
        ],
      ),
    );
  }
}

/// Where the times of [routes] are from, when that is a PDF: its dates, and the
/// PDF itself with one tap.
class JammieFromPdf extends StatelessWidget {
  const JammieFromPdf(this.routes, {super.key});

  /// With the timetable that counts, as in [JammieTrip.route].
  final Iterable<ShuttleRoute> routes;

  @override
  Widget build(BuildContext context) {
    final pdfs = {
      for (final route in routes)
        if (route.isPdf) route.sourceUrl: route,
    }.values.toList();
    if (pdfs.isEmpty) return const SizedBox.shrink();

    pdfs.sort(
      (a, b) => a.number.length != b.number.length
          ? a.number.length.compareTo(b.number.length)
          : a.number.compareTo(b.number),
    );
    final dates = {for (final pdf in pdfs) jammieDateRange(pdf.dates!)};
    String title(ShuttleRoute pdf) => '${jammieRouteNames([pdf])}: ${pdf.name}';
    void open(BuildContext context, ShuttleRoute pdf) =>
        unawaited(openLink(context, pdf.sourceUrl, title: title(pdf)));
    // Long dates take two lines, which would touch what is above.
    return Container(
      padding: const EdgeInsets.only(top: RidgeSpace.xs),
      alignment: AlignmentDirectional.centerStart,
      child: JammieLink(
        'From UCT’s ${pdfs.length == 1 ? 'PDF' : 'PDFs'}'
        '${dates.length == 1 ? ' for ${dates.single}' : ''}',
        icon: PhosphorIconsRegular.filePdf,
        onTap: () => pdfs.length == 1
            ? open(context, pdfs.single)
            : unawaited(
                showRidgeSheet<void>(
                  context,
                  title: 'UCT’s PDFs',
                  subtitle: 'These times are from here',
                  builder: (sheet) => RidgeGroup(
                    inset: RidgeSpace.l,
                    children: [
                      for (final pdf in pdfs)
                        RidgeRow(
                          title: title(pdf),
                          titleLines: 3,
                          subtitle: jammieDateRange(pdf.dates!),
                          onTap: () {
                            Navigator.pop(sheet);
                            open(context, pdf);
                          },
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Timetables on UCT's page, to look at as UCT made them.
class JammieSheetRows extends StatelessWidget {
  const JammieSheetRows(this.sheets, {super.key, this.toOpen = false});

  final List<JammieSheet> sheets;

  /// Ridge does not have their times, so opening one is the way to them.
  final bool toOpen;

  @override
  Widget build(BuildContext context) {
    final dates = {for (final sheet in sheets) jammieDateRange(sheet.dates)};
    // Usually all of them are for the same weeks.
    final together = sheets.length > 1 && dates.length == 1;
    return RidgeGroup(
      inset: RidgeSpace.l,
      children: [
        if (together)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: RidgeSpace.l,
              vertical: RidgeSpace.m,
            ),
            child: Row(
              children: [
                Icon(
                  PhosphorIconsRegular.calendarBlank,
                  size: 18,
                  color: context.rc.ink2,
                ),
                const SizedBox(width: RidgeSpace.s),
                Expanded(child: Text(dates.single, style: context.type.label)),
              ],
            ),
          ),
        for (final sheet in sheets)
          RidgeRow(
            title: toOpen
                ? 'Open the times for ${sheet.title.split(':').first}'
                : sheet.title,
            titleLines: 3,
            subtitle: [
              if (toOpen) sheet.title.replaceFirst(RegExp('^[^:]*: *'), ''),
              if (!together) jammieDateRange(sheet.dates),
            ].join(' · '),
            onTap: () => openLink(context, '${sheet.link}', title: sheet.title),
          ),
      ],
    );
  }
}

/// Notes as UCT words them, one under the other on one card.
class JammieNoteCard extends StatelessWidget {
  const JammieNoteCard(this.notes, {super.key});

  final List<String> notes;

  @override
  Widget build(BuildContext context) => RidgeGroup(
    inset: RidgeSpace.l,
    children: [
      for (final note in notes)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: RidgeSpace.l,
            vertical: RidgeSpace.m,
          ),
          child: Text(note, style: context.type.body),
        ),
    ],
  );
}

/// What a note is about. It only sorts them: the words stay UCT's.
enum _Subject {
  evenings('Evenings and weekends', PhosphorIconsDuotone.moonStars),
  boarding('Before you board', PhosphorIconsDuotone.identificationCard),
  timetables('About the timetables', PhosphorIconsDuotone.calendarBlank),
  other('Other notes', PhosphorIconsDuotone.info);

  const _Subject(this.title, this.icon);

  final String title;
  final IconData icon;

  static final _late = RegExp(
    r'\b(?:evenings?|nights?|weekends?)\b|\bafter \d{1,2}[:h.]\d{2}',
    caseSensitive: false,
  );
  static final _timetable = RegExp(r'\btimetables?\b', caseSensitive: false);
  static final _board = RegExp(
    r'\bcards?\b|\bboarding\b|\bboard\b|\bbefore departure\b|\bfree\b',
    caseSensitive: false,
  );

  static _Subject of(String note) => _late.hasMatch(note)
      ? evenings
      : _timetable.hasMatch(note)
      ? timetables
      : _board.hasMatch(note)
      ? boarding
      : other;
}

/// UCT's notes for passengers in UCT's words, with where they are from and how
/// old they are.
///
/// With [route] only what the page says about that route, and nothing at all
/// where it says nothing.
class JammieNotes extends StatelessWidget {
  const JammieNotes({
    super.key,
    required this.store,
    this.route,
    this.sheets = true,
  });

  final CampusStore store;
  final String? route;

  /// Whether to list the timetables on UCT's page too.
  final bool sheets;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(jammieAdvice);
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        final notes = [
          for (final note in state.valueOrNull?.notes ?? const <JammieNote>[])
            if (route == null || _isAbout(note, route!)) note,
        ];
        if (route != null && notes.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const RidgeSection('UCT’s notes for passengers'),
            if (state is LiveWaiting<JammieAdvice>)
              const RidgeSkeleton(
                child: SkeletonBlock(width: double.infinity, height: 120),
              ),
            if (route != null)
              JammieNoteCard([for (final note in notes) note.text])
            else if (notes.isNotEmpty)
              _folds(context, notes),
            // UCT's note about "the timetables below" means these.
            if (route == null && sheets)
              if (state.valueOrNull?.sheets case final sheets?
                  when sheets.isNotEmpty) ...[
                const SizedBox(height: RidgeSpace.m),
                JammieSheetRows(sheets),
              ],
            LiveSourceLine(feed),
            LiveMissingNote(feed, what: 'UCT’s notes for passengers'),
          ],
        );
      },
    );
  }

  /// By subject, and then by route. Where to board in the evening is open: it
  /// is the one thing that a timetable gets wrong without the note.
  static Widget _folds(BuildContext context, List<JammieNote> notes) {
    final subjects = <_Subject, List<String>>{};
    final routes = <String, List<String>>{};
    for (final (:about, :text) in notes) {
      if (about == null) {
        (subjects[_Subject.of(text)] ??= []).add(text);
      } else {
        (routes[about] ??= []).add(text);
      }
    }
    RidgeFold fold(
      String title,
      List<String> notes, {
      required IconData icon,
      bool open = false,
    }) => RidgeFold(
      title: title,
      icon: icon,
      color: context.rc.fynbos,
      summary: notes.join(' '),
      open: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RidgeSpace.m,
        children: [
          for (final note in notes) Text(note, style: context.type.body),
        ],
      ),
    );
    return RidgeFolds([
      for (final subject in _Subject.values)
        if (subjects[subject] case final notes?)
          fold(
            subject.title,
            notes,
            icon: subject.icon,
            open: subject == _Subject.evenings,
          ),
      for (final MapEntry(key: route, value: notes) in routes.entries)
        fold(route, notes, icon: PhosphorIconsDuotone.bus),
    ]);
  }

  static bool _isAbout(JammieNote note, String route) {
    final about = note.about?.toLowerCase();
    return about != null && route.toLowerCase().contains(about);
  }
}
