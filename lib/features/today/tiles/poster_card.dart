import 'package:material_ui/material_ui.dart';

import '../../../core/campus_clock.dart' show campusMonths;
import '../../../theme/ridge_theme.dart';
import '../../../ui/landscape/posters/poster_painter.dart';
import '../../../ui/ridge_components.dart';
import '../coming_words.dart';
import 'tile_frame.dart';

/// A picture with its date, and under it what is on. Nothing in it is cut.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.title,
    required this.words,
    required this.place,
    required this.poster,
    required this.onTap,
    this.narrow = false,
  });

  /// Below this width a poster is [narrow].
  static const wide = 228.0;

  static double _height({required bool large, required bool narrow}) => large
      ? 140
      : narrow
      ? 160
      : 180;

  final String title;
  final ComingWords words;

  /// "2 of 4", for a screen reader.
  final String place;
  final Poster poster;
  final VoidCallback onTap;

  /// Without room for more than the weekday.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    // Larger words would lie over what is painted, so they stand under it.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.05;
    final inside = narrow ? RidgeSpace.l : TileFrame.inside;
    final ink = PosterPainter.ink(poster, dark: context.isNight);
    return RidgeCard(
      padding: EdgeInsets.zero,
      semanticLabel: [words.spoken, if (place.isNotEmpty) place].join('. '),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _height(large: large, narrow: narrow),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: PosterPainter(poster, dark: context.isNight),
                child: large
                    ? null
                    : Padding(
                        padding: EdgeInsets.fromLTRB(
                          inside,
                          RidgeSpace.m,
                          RidgeSpace.m,
                          0,
                        ),
                        child: _Date(
                          poster.at,
                          narrow ? words.day : words.when,
                          ink: ink,
                          largest: 1,
                        ),
                      ),
              ),
            ),
          ),
          Padding(
            padding: TileFrame.padding.copyWith(left: inside, right: inside),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (large) ...[
                  _Date(poster.at, words.when, ink: context.rc.ink),
                  const SizedBox(height: RidgeSpace.s),
                ],
                Text(title, style: context.type.lead),
                if (words.detail.isNotEmpty) ...[
                  const SizedBox(height: TileFrame.beside),
                  Text(words.detail, style: context.type.meta),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Friday, in 2 days" over a large "25 Dec".
class _Date extends StatelessWidget {
  const _Date(this.day, this.when, {required this.ink, this.largest = 1.4});

  final DateTime day;
  final String when;
  final Color ink;

  /// How far the day grows with the text. It is large already.
  final double largest;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(when, style: context.type.label.copyWith(color: ink)),
      Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${day.day}',
              style: context.type.figure(46).copyWith(color: ink),
            ),
            TextSpan(
              text: ' ${campusMonths[day.month - 1].substring(0, 3)}',
              style: context.type.lead.copyWith(color: ink),
            ),
          ],
        ),
        textScaler: MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: largest),
      ),
    ],
  );
}
