import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/clubs/club_models.dart';
import '../../data/clubs/club_sources.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/live_campus_page.dart';
import '../practical/guide_text.dart';
import 'club_guide_page.dart';

/// What UCT Sport says about signing up at the moment, such as that it is
/// closed for this year. Nothing when it says nothing.
class SportNotices extends StatelessWidget {
  const SportNotices({super.key, required this.store, this.pointsOut = true});

  final CampusStore store;

  /// Leads to the place a notice names. Off where a button below does.
  final bool pointsOut;

  @override
  Widget build(BuildContext context) => LiveBuilder(
    feed: store.live.sportNotices,
    builder: (context, state) {
      final notices = state.valueOrNull ?? const <SportNotice>[];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final notice in notices)
            Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: switch (pointsOut ? placeInNotice(store, notice) : null) {
                final place? => RidgeNote(
                  notice.text,
                  title: notice.title,
                  action: '${place.name} on the map',
                  onAction: () => ridgePush<void>(
                    context,
                    LiveCampusPage(store: store, initialPosition: place.id),
                  ),
                ),
                null => RidgeNote(notice.text, title: notice.title),
              },
            ),
        ],
      );
    },
  );
}

/// Where [notice] sends the student: the place on Ridge's map that it names,
/// and only when it can be no other.
CampusPosition? placeInNotice(CampusStore store, SportNotice notice) {
  final said = notice.text.toLowerCase();
  final named = [
    for (final place in store.content.positions.values)
      if (place.mapped &&
          place.name.length > 6 &&
          RegExp('\\b${RegExp.escape(place.name.toLowerCase())}\\b')
              .hasMatch(said))
        place,
  ]..sort((a, b) => b.name.length.compareTo(a.name.length));
  if (named.isEmpty) return null;
  final longest = named.first.name;
  return named.where((place) => place.name == longest).length == 1
      ? named.first
      : null;
}

/// The ways to be a member, each with its price and its code, and the door to
/// PeopleSoft. Ridge opens it and does nothing there.
class SportMembership extends StatelessWidget {
  const SportMembership({
    super.key,
    required this.store,
    required this.club,
    required this.paint,
    this.others,
  });

  final CampusStore store;
  final Club club;
  final RidgePaint paint;

  /// Prices on the club's own page, when UCT Sport's list has none of them.
  final List<int>? others;

  @override
  Widget build(BuildContext context) {
    final fees = club.fees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SportNotices(store: store, pointsOut: false),
        RidgeCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Membership', style: context.type.label),
              const SizedBox(height: RidgeSpace.xs),
              for (final fee in fees) _fee(context, fee, fees.length > 1),
              if (others case final others?)
                Padding(
                  padding: const EdgeInsets.only(top: RidgeSpace.xs),
                  child: Text(
                    'The club’s own page says '
                    '${others.map(randWords).join(' or ')}. '
                    'Ask the club before you pay.',
                    style: context.type.meta,
                  ),
                ),
              LiveBuilder(
                feed: store.live.sportNotices,
                builder: (context, state) {
                  final closed = [
                    for (final notice
                        in state.valueOrNull ?? const <SportNotice>[])
                      if (notice.closed) notice,
                  ];
                  return closed.isEmpty
                      ? _online(context)
                      : _instead(context, closed);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// While PeopleSoft is closed: the way to where the notice says to go.
  Widget _instead(BuildContext context, List<SportNotice> closed) {
    final place = [for (final notice in closed) ?placeInNotice(store, notice)]
        .firstOrNull;
    if (place == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: RidgeSpace.m),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: RidgeButton(
          label: '${place.name} on the map',
          icon: PhosphorIconsRegular.mapPin,
          small: true,
          onPressed: () => ridgePush<void>(
            context,
            LiveCampusPage(store: store, initialPosition: place.id),
          ),
        ),
      ),
    );
  }

  Widget _online(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.m),
    child: LiveBuilder(
      feed: store.live.signUp,
      builder: (context, state) => Wrap(
        spacing: RidgeSpace.s,
        runSpacing: RidgeSpace.s,
        children: [
          if (state.valueOrNull?.address case final address?)
            RidgeButton(
              label: 'Sign up on PeopleSoft',
              small: true,
              onPressed: () =>
                  openGuideLink(context, store, address, title: 'PeopleSoft'),
            ),
          RidgeButton(
            label: 'How to sign up',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: () => openSignUpSteps(context, store),
          ),
        ],
      ),
    ),
  );

  Widget _fee(BuildContext context, ClubFee fee, bool named) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (named) Text(fee.name, style: context.type.lead),
                if (fee.code.isNotEmpty)
                  Text('PeopleSoft code ${fee.code}', style: context.type.meta),
              ],
            ),
          ),
          if (fee.amount case final amount?) ...[
            const SizedBox(width: RidgeSpace.m),
            Text(
              amount,
              style: context.type.heading.copyWith(color: paint.tone),
            ),
          ],
        ],
      ),
    ),
  );
}

Future<void> openSignUpSteps(BuildContext context, CampusStore store) =>
    RidgeListDetail.open(
      context,
      ClubGuidePage<SignUpSteps>(
        store: store,
        title: 'Sign up for a sport club',
        hue: RidgeHue.fynbos,
        feed: store.live.signUp,
        sections: (steps) => steps.sections,
        before: SportNotices(store: store),
      ),
      id: 'guide.sport',
    );

Future<void> openJoinSociety(BuildContext context, CampusStore store) =>
    RidgeListDetail.open(
      context,
      ClubGuidePage<SocietyDirectory>(
        store: store,
        title: 'Join a society',
        hue: RidgeHue.erica,
        feed: store.live.societies,
        sections: (directory) => directory.joining,
      ),
      id: 'guide.society',
    );

Future<void> openStartSociety(BuildContext context, CampusStore store) =>
    RidgeListDetail.open(
      context,
      ClubGuidePage<SocietyDirectory>(
        store: store,
        title: 'Start a society',
        hue: RidgeHue.kelp,
        feed: store.live.societies,
        sections: (directory) => directory.starting,
      ),
      id: 'guide.start',
    );

/// The parts of a [SocietyDirectory] or of UCT Sport's steps have something to
/// read. An empty guide is not offered.
bool hasText(List<LiveSection> sections) =>
    sections.any((part) => part.text.trim().isNotEmpty);
