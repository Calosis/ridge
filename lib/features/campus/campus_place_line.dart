import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_words.dart';
import '../../data/freshness.dart';
import '../../data/live/live.dart';
import '../../data/portal/student_models.dart' show uctTime;
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../campus_info/library_hours_page.dart';

/// One thing worth knowing about a place before setting out, right under its
/// name. It leads to the page that explains it.
class PlaceLine extends StatelessWidget {
  const PlaceLine({
    super.key,
    required this.icon,
    required this.text,
    required this.detail,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final Color? color;
  final String text;

  /// Who says so, and how old it is.
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePress(
      onTap: onTap,
      depth: .99,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        margin: const EdgeInsets.only(bottom: RidgeSpace.m),
        child: Row(
          children: [
            // As wide as the mark beside the name.
            SizedBox(width: 42, child: Icon(icon, size: 21, color: color)),
            const SizedBox(width: RidgeSpace.m),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: context.type.lead),
                  Text(detail, style: context.type.meta),
                ],
              ),
            ),
            const SizedBox(width: RidgeSpace.s),
            Icon(PhosphorIconsRegular.caretRight, size: 16, color: c.ink3),
          ],
        ),
      ),
    );
  }
}

/// Whether a library is open, from the hours UCT Libraries publish for today.
/// Only a copy that is still current says so without "last known", and a place
/// that is not certainly one of the libraries says nothing.
class LibraryHoursLine extends StatelessWidget {
  const LibraryHoursLine({super.key, required this.store, required this.place});

  final CampusStore store;

  /// The name on the map.
  final String place;

  @override
  Widget build(BuildContext context) {
    final feed = store.live.feed(libraryHoursSource);
    final publisher = feed.source.page.publisher;
    return LiveBuilder(
      feed: feed,
      builder: (context, state) {
        final now = ClockScope.now(context);
        final c = context.rc;
        PlaceLine line(
          IconData icon,
          Color color,
          String text,
          String detail,
        ) => PlaceLine(
          icon: icon,
          color: color,
          text: text,
          detail: detail,
          onTap: () => openLibraryHours(context, store, name: place),
        );
        switch (state) {
          // As tall as the answer, so that nothing moves when it arrives.
          case LiveWaiting():
            return line(
              PhosphorIconsRegular.clock,
              c.ink3,
              'Opening hours',
              'Checking $publisher',
            );
          case LiveMissing(:final problem):
            return line(
              PhosphorIconsRegular.clock,
              c.ink3,
              'Couldn’t load opening hours',
              problem.trouble.brief(publisher),
            );
          case LiveCopy(:final value, :final checkedAt):
            final hours = hoursFor(value, place, now);
            if (hours == null) return const SizedBox.shrink();

            final when = readWhen(uctTime(checkedAt), now);
            return state.isCurrent(now)
                ? line(
                    PhosphorIconsRegular.clock,
                    hours.open == true ? c.fynbos : c.ink2,
                    hours.text,
                    '$publisher, updated $when',
                  )
                : line(
                    PhosphorIconsRegular.clock,
                    c.ink3,
                    'Last known: ${_inSentence(hours.text)}',
                    '$publisher, last updated $when',
                  );
        }
      },
    );
  }

  static String _inSentence(String text) =>
      text.isEmpty ? text : text[0].toLowerCase() + text.substring(1);
}
