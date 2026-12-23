import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/parking.dart';
import '../../data/practical/practical_sources.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';

/// What UCT's parking and transport pages say about the parking area called
/// [place]. Takes no room, and asks for nothing, where there is nothing: UCT
/// names only a few areas by their number.
class ParkingAreaNotes extends StatelessWidget {
  const ParkingAreaNotes({super.key, required this.store, required this.place});

  final CampusStore store;
  final String place;

  @override
  Widget build(BuildContext context) => parkingArea(place) == null
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Notes(
              store.live.feed(parkingSource),
              place: place,
              article: (guide) => guide.article,
            ),
            _Notes(
              store.live.feed(transportGuide),
              place: place,
              article: (guide) => guide,
            ),
          ],
        );
}

class _Notes<T extends Object> extends StatelessWidget {
  const _Notes(this.feed, {required this.place, required this.article});

  final LiveFeed<T> feed;
  final String place;
  final GuideArticle Function(T value) article;

  @override
  Widget build(BuildContext context) => LiveBuilder<T>(
    feed: feed,
    builder: (context, state) {
      final notes = switch (state) {
        LiveCopy(:final value) => parkingNotesFor(article(value), place),
        _ => const <String>[],
      };
      if (notes.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: RidgeSpace.m),
          RidgeNote(notes.join('\n')),
          LiveSourceLine(feed),
        ],
      );
    },
  );
}
