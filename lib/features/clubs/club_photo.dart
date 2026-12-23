import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/clubs/club_sources.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_live.dart';

/// The first of a club's own pictures that is small enough to load on mobile
/// data. Takes no room when there is none.
class ClubPhoto extends StatelessWidget {
  const ClubPhoto({
    super.key,
    required this.photos,
    required this.club,
    required this.store,
  });

  /// How many a page is asked for before Ridge goes without.
  static const _tries = 3;

  final List<Uri> photos;
  final String club;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => _try(context, 0);

  Widget _try(BuildContext context, int index) {
    if (index >= photos.length || index >= _tries) {
      return const SizedBox.shrink();
    }
    final feed = store.live.feed(clubPictureSource(photos[index]));
    return LiveBuilder(
      key: ValueKey(photos[index]),
      feed: feed,
      builder: (context, state) => switch (state) {
        LiveMissing() => _try(context, index + 1),
        LiveCopy(value: final picture) => Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.xl),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.card)),
            child: AspectRatio(
              aspectRatio: 3 / 2,
              child: Image.memory(
                picture.bytes,
                fit: BoxFit.cover,
                semanticLabel: 'Picture from the $club page',
                gaplessPlayback: true,
                cacheWidth: (480 * MediaQuery.devicePixelRatioOf(context))
                    .clamp(480, 1280)
                    .round(),
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}
