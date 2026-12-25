import 'package:material_ui/material_ui.dart';

import '../../theme/ridge_theme.dart';

/// Someone in a circle: their initials, or an icon for an office or a service.
///
/// Give a person the same [paint] everywhere, from a stable key. The name
/// belongs next to it, so screen readers skip the circle itself.
class RidgeAvatar extends StatelessWidget {
  const RidgeAvatar(
    this.name, {
    super.key,
    this.size = regular,
    this.icon,
    this.photo,
    this.paint,
  });

  /// Next to a name and a line of detail, as in [RidgeByline].
  static const regular = 42.0;

  final String name;
  final double size;

  /// Takes the place of the initials. Needed when [initials] finds none.
  final IconData? icon;

  /// A real picture. It fades in over the initials or icon, which stay if it
  /// never arrives.
  final ImageProvider? photo;

  /// The person's pigment on paper. Leave null on paint.
  final RidgePaint? paint;

  static const _titles = {
    'dr', 'prof', 'professor', 'a/prof', 'assoc', 'associate', //
    'mr', 'mrs', 'ms', 'miss', 'mx', 'rev', 'adv',
  };

  /// First and last initial of a person's name, in the order people say it.
  ///
  /// Exchange lists staff as "Jacobs, Amina (Dr)", and titles are not names.
  static String initials(String name) {
    var plain = name.replaceAll(RegExp(r'\(.*?\)|["<>]'), ' ');
    if (','.allMatches(plain).length == 1) {
      plain = plain.split(',').reversed.join(' ');
    }
    final words = plain
        .split(RegExp(r'[\s,]+'))
        .where((word) => RegExp(r'^\p{L}', unicode: true).hasMatch(word))
        .toList();
    final names = words
        .where(
          (word) => !_titles.contains(word.toLowerCase().replaceAll('.', '')),
        )
        .toList();
    final used = names.isEmpty ? words : names;
    if (used.isEmpty) return '';
    final first = used.first.characters.first;
    return (used.length == 1 ? first : first + used.last.characters.first)
        .toUpperCase();
  }

  Widget _photo(BuildContext context, ImageProvider photo) => Image(
    // Decoded near its size on screen: a thread can show many of these.
    image: ResizeImage(
      photo,
      width: (size * 1.5 * MediaQuery.devicePixelRatioOf(context)).round(),
    ),
    fit: BoxFit.cover,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
    frameBuilder: (context, child, frame, immediate) => AnimatedOpacity(
      opacity: frame == null ? 0 : 1,
      duration: immediate || context.reduceMotion
          ? Duration.zero
          : RidgeMotion.standard,
      child: ColoredBox(color: context.rc.surface, child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final color = paint?.onSolid ?? Colors.white;
    return ExcludeSemantics(
      child: ClipOval(
        child: Container(
          width: size,
          height: size,
          color:
              paint?.solid ??
              Colors.white.withValues(alpha: context.isNight ? .11 : .18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.all(size / 7),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: icon == null
                      ? Text(
                          initials(name),
                          textScaler: TextScaler.noScaling,
                          style: context.type.label.copyWith(color: color),
                        )
                      : Icon(icon, size: size / 2, color: color),
                ),
              ),
              if (photo case final photo?) _photo(context, photo),
            ],
          ),
        ),
      ),
    );
  }
}
