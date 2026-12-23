import 'package:material_ui/material_ui.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/parking.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'guide_text.dart';

/// The discs [user] can have, told apart by the sticker and by who they are
/// for. The first is the one most people get, and stands open.
class ParkingDiscs extends StatelessWidget {
  const ParkingDiscs(
    this.discs, {
    super.key,
    required this.user,
    required this.store,
  });

  final List<ParkingDisc> discs;
  final ParkingUser user;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: RidgeFolds([
      for (final (index, disc) in discs.indexed)
        RidgeFold(
          title: disc.name,
          summary: _for(disc),
          leading: _Sticker(disc),
          open: index == 0,
          child: _disc(context, disc),
        ),
    ]),
  );

  List<DiscRule> _rules(ParkingDisc disc) => [
    for (final rule in disc.rules)
      if (rule.users.contains(user)) rule,
  ];

  String? _for(ParkingDisc disc) {
    if (_rules(disc).firstOrNull case final rule?) {
      return rule.holder ?? rule.text;
    }
    return _ordered(disc).firstOrNull?.map((span) => span.text).join();
  }

  Widget _disc(BuildContext context, ParkingDisc disc) {
    final rules = _rules(disc);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, rule) in rules.indexed) ...[
          if (index > 0) const SizedBox(height: RidgeSpace.l),
          _Rule(rule),
        ],
        for (final (index, note) in _ordered(disc).indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : RidgeSpace.s),
            child: GuideText(note, store: store),
          ),
      ],
    );
  }

  /// "*a doctoral disc allows students to ..." stands at the end of the text
  /// and explains what the rest is about.
  static List<List<LiveSpan>> _ordered(ParkingDisc disc) {
    bool explains(LiveText note) => note.text.trimLeft().startsWith('*');
    return [
      for (final note in disc.notes.where(explains)) _withoutStar(note.spans),
      for (final note in disc.notes)
        if (!explains(note)) note.spans,
    ];
  }

  static List<LiveSpan> _withoutStar(List<LiveSpan> spans) {
    final first = spans.first;
    final text = first.text.replaceFirst(RegExp(r'^\s*\*\s*'), '');
    return [
      LiveSpan(
        text.isEmpty ? text : text[0].toUpperCase() + text.substring(1),
        link: first.link,
        strong: first.strong,
      ),
      ...spans.skip(1),
    ];
  }
}

/// Who, what it allows, and what it takes.
class _Rule extends StatelessWidget {
  const _Rule(this.rule);

  final DiscRule rule;

  @override
  Widget build(BuildContext context) => switch (rule) {
    DiscRule(:final who?, :final what?) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(who, style: context.type.label),
        const SizedBox(height: RidgeSpace.xs),
        for (final sentence in [what, ...rule.more])
          Text(sentence, style: context.type.body),
        if (rule.cost case final cost?)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.s),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: RidgeTag(cost),
            ),
          ),
      ],
    ),
    _ => Text(rule.text, style: context.type.body),
  };
}

/// A round sticker in the colour the disc is named after. One without a colour
/// in its name stays plain, so nobody looks for a colour UCT does not mention.
class _Sticker extends StatelessWidget {
  const _Sticker(this.disc);

  final ParkingDisc disc;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final (fill, ink) = switch (disc.colour) {
      DiscColour.red => _of(c.paint(RidgeHue.disa)),
      DiscColour.blue => _of(c.paint(RidgeHue.atlantic)),
      DiscColour.green => _of(c.paint(RidgeHue.fynbos)),
      // The one use of the sun outside the present moment: a real yellow
      // sticker, and every other yellow in the palette reads as brown.
      DiscColour.yellow => (c.sun, c.onSun),
      DiscColour.black => (Colors.black, Colors.white),
      null => (c.surface, c.ink),
    };
    return ExcludeSemantics(
      child: Container(
        width: 36,
        height: 36,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: fill,
          border: Border.all(color: c.line),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ink.withValues(alpha: .55)),
          ),
          child: Center(
            child: MediaQuery.withNoTextScaling(
              child: Text(
                disc.area ?? 'P',
                style: RidgeType.figure(
                  disc.area == null ? 17 : 11,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static (Color, Color) _of(RidgePaint paint) => (paint.solid, paint.onSolid);
}
