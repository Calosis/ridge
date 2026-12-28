import 'package:material_ui/material_ui.dart';

import '../../../app/campus_store.dart';
import '../../../data/campus_info/campus_events.dart';
import '../../../data/campus_info/campus_sources.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/posters/poster_painter.dart';
import '../../../ui/ridge_components.dart';
import '../../../ui/ridge_live.dart';
import '../../campus_info/event_pictures.dart';
import '../coming_kind.dart';
import '../coming_words.dart';
import '../today_facts.dart';
import 'poster_card.dart';
import 'tile_frame.dart';

/// The next dates as posters in one row to swipe: exams, events and public
/// holidays. On a wide screen they hang side by side.
class ComingTile extends StatelessWidget {
  const ComingTile({
    super.key,
    required this.store,
    required this.dates,
    required this.now,
    required this.onOpen,
  });

  final CampusStore store;

  /// Not empty, and in order.
  final List<ComingDate> dates;
  final DateTime now;
  final ValueChanged<ComingDate> onOpen;

  static const _gap = TileFrame.between;

  /// How wide a poster is in the row, and the narrowest one side by side.
  static const _width = 240.0, _narrow = 168.0;

  /// Its own page says when and where, so that is read too.
  Widget _read(
    ComingDate date,
    Widget Function(EventDetails? details) builder,
  ) => switch (date) {
    ComingEvent(:final event) when event.readable && !event.byLibraries =>
      LiveBuilder(
        key: ValueKey(date.title),
        feed: store.live.feed(eventSource(event)),
        builder: (context, state) => builder(state.valueOrNull),
      ),
    _ => KeyedSubtree(key: ValueKey(date.title), child: builder(null)),
  };

  @override
  Widget build(BuildContext context) {
    final kinds = [for (final date in dates) comingKind(date)];
    final variants = posterVariants([
      for (final (i, date) in dates.indexed)
        (kind: kinds[i], title: date.title),
    ]);
    List<Widget> posters({bool narrow = false}) => [
      for (final (i, date) in dates.indexed)
        _read(date, (details) {
          final words = ComingWords.of(date, now, details);
          return PosterCard(
            title: date.title,
            words: words,
            place: dates.length == 1 ? '' : '${i + 1} of ${dates.length}',
            poster: Poster(
              kinds[i],
              at: words.start ?? date.day,
              timed: words.start != null,
              variant: variants[i],
            ),
            onTap: () => onOpen(date),
            narrow: narrow,
          );
        }),
    ];
    if (dates.length == 1) return posters().single;

    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16)
        .clamp(1.0, 1.6)
        .toDouble();
    return LayoutBuilder(
      builder: (context, box) {
        final count = dates.length;
        final width = box.maxWidth;
        double each(int count) => (width + _gap) / count - _gap;
        if (each(count) >= _narrow * scale) {
          return _side(posters(narrow: each(count) < PosterCard.wide));
        }
        if (!context.window.compact) {
          final all = posters(narrow: each(2) < PosterCard.wide);
          return Column(
            spacing: _gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < count; i += 2)
                _side(all.skip(i).take(2).toList()),
            ],
          );
        }
        // The next one always looks in at the edge.
        final wide = (_width * scale).clamp(0.0, width - 28);
        return RidgeBleed(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: context.reduceMotion
                ? const BouncingScrollPhysics()
                : SettlingPhysics(step: wide + _gap),
            padding: const EdgeInsets.symmetric(horizontal: RidgeSpace.gutter),
            clipBehavior: Clip.none,
            // Swiping moves it as it is.
            child: RepaintBoundary(
              child: IntrinsicHeight(
                child: Row(
                  spacing: _gap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final poster in posters())
                      SizedBox(width: wide, child: poster),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _side(List<Widget> posters) => IntrinsicHeight(
    child: Row(
      spacing: _gap,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final poster in posters) Expanded(child: poster)],
    ),
  );
}

/// Comes to rest where one of the posters begins, [step] apart.
class SettlingPhysics extends BouncingScrollPhysics {
  const SettlingPhysics({required this.step, super.parent});

  final double step;

  @override
  SettlingPhysics applyTo(ScrollPhysics? ancestor) =>
      SettlingPhysics(step: step, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    final from = position.pixels;
    final end = position.maxScrollExtent;
    // Where it would roll out.
    final glide = from + velocity * .3;
    var target = (glide / step).round() * step;
    // The last one is whole at the end of the row, which is no multiple.
    if ((end - glide).abs() < (target - glide).abs()) target = end;
    // A short flick is meant for the next one as well.
    if (velocity > tolerance.velocity && target <= from) {
      target = (from / step).floor() * step + step;
    } else if (velocity < -tolerance.velocity && target >= from) {
      target = (from / step).ceil() * step - step;
    }
    target = target.clamp(position.minScrollExtent, end);
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}
