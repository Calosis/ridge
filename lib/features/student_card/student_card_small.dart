import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/student_card/student_card.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import 'card_faces.dart';
import 'card_flight.dart';
import 'student_card_page.dart';

/// The student card in small, for the home page. A tap opens it, and it grows
/// into the full card. It has no numbers on it, because others can see the
/// home page.
///
/// Takes no room while [shows] is false.
class StudentCardSmall extends StatefulWidget {
  const StudentCardSmall({super.key, required this.store});

  final CampusStore store;

  /// Whether there is a card to show. Changes with `store.card`.
  static bool shows(CampusStore store) => store.card.name != null;

  @override
  State<StudentCardSmall> createState() => _StudentCardSmallState();
}

class _StudentCardSmallState extends State<StudentCardSmall> {
  /// Of this one only, so that two of them never fly at once.
  final _flight = Object();

  StudentCard get card => widget.store.card;

  @override
  void initState() {
    super.initState();
    unawaited(card.open());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: card,
    builder: (context, _) {
      final name = card.name;
      if (name == null) return const SizedBox.shrink();

      return CardFlight(
        tag: _flight,
        child: RidgePress(
          depth: .985,
          focusRadius: RidgeRadius.card,
          label: 'Student card, $name. Shows your student number',
          onTap: () => ridgePush(
            context,
            StudentCardPage(store: widget.store, from: _flight),
          ),
          child: CardPaper(
            radius: RidgeRadius.card,
            child: SmallCardWords(card),
          ),
        ),
      );
    },
  );
}

/// The small card itself: the student's photo or initial, and whose it is.
class SmallCardWords extends StatelessWidget {
  const SmallCardWords(this.card, {super.key, this.disc = true});

  final StudentCard card;

  /// False while the disc is on its way to the full card, and only its place
  /// is kept.
  final bool disc;

  static double discSize(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4).scale(46);

  /// From the edge of the card to the disc.
  static const margin = RidgeSpace.l;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(margin, 10, RidgeSpace.l, 10),
      child: Row(
        children: [
          SizedBox.square(
            dimension: discSize(context),
            child: disc ? SmallCardDisc(card) : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Student card',
                  style: context.type.label.copyWith(color: c.ink2),
                ),
                CardName(
                  card.name ?? '',
                  maxLines: 5,
                  style: context.type.heading.copyWith(height: 1.15),
                ),
              ],
            ),
          ),
          const SizedBox(width: RidgeSpace.s),
          Icon(PhosphorIconsRegular.caretRight, size: 15, color: c.ink3),
        ],
      ),
    );
  }
}

/// The disc in the card's own colour. On the full card it is the sky around it
/// that has the colour.
class SmallCardDisc extends StatelessWidget {
  const SmallCardDisc(this.card, {super.key});

  final StudentCard card;

  @override
  Widget build(BuildContext context) {
    final paint = context.rc.paint(RidgeColors.hueFor(card.seed));
    return DecoratedBox(
      decoration: BoxDecoration(color: paint.solid, shape: BoxShape.circle),
      child: Padding(
        padding: EdgeInsets.all(card.photo == null ? 0 : 2),
        child: CardDisc(card: card, paint: paint, filled: true),
      ),
    );
  }
}
