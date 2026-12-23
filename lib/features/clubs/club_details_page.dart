import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/clubs/club_directory.dart';
import '../../data/clubs/club_models.dart';
import '../../data/clubs/club_sources.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../../ui/ridge_skeleton.dart';
import '../campus_info/uct_text.dart';
import '../practical/guide_text.dart';
import 'club_banner.dart';
import 'club_contacts.dart';
import 'club_look.dart';
import 'club_photo.dart';
import 'club_times_card.dart';
import 'joining.dart';
import 'write_to.dart';

/// One club or society: what it costs, when it meets, how to join, what it
/// says about itself and how to reach it. What UCT does not publish is left
/// out.
class ClubDetailsPage extends StatelessWidget {
  const ClubDetailsPage({super.key, required this.store, required this.club});

  final CampusStore store;
  final Club club;

  @override
  Widget build(BuildContext context) {
    final live = store.live;
    if (club.kind != ClubKind.sport) {
      final feed = club.kind == ClubKind.agency ? live.agencies : null;
      return LiveBuilder(
        feed: live.societies,
        builder: (context, state) => _page(
          context,
          source: feed ?? live.societies,
          joining: club.kind == ClubKind.agency
              ? const []
              : state.valueOrNull?.joining ?? const [],
        ),
      );
    }
    return LiveBuilder(
      feed: live.sportTimes,
      builder: (context, times) => LiveBuilder(
        feed: live.sportCoordinators,
        builder: (context, people) {
          final listed = listedTimesOf(club, times.valueOrNull ?? const []);
          final listYear = yearOfTimes(times.valueOrNull ?? const []);
          final coordinator = coordinatorOf(
            club,
            people.valueOrNull ?? const [],
          );
          if (club.page == null) {
            return _page(
              context,
              source: live.sports,
              listed: listed,
              listYear: listYear,
              coordinator: coordinator,
            );
          }
          final feed = live.feed(clubPageSource(club));
          return LiveBuilder(
            feed: feed,
            builder: (context, state) => _page(
              context,
              source: feed,
              own: feed,
              state: state,
              listed: listed,
              listYear: listYear,
              coordinator: coordinator,
            ),
          );
        },
      ),
    );
  }

  /// "Overview" over the first words says nothing that the card does not.
  static List<LiveSection> _untitled(List<LiveSection> parts) {
    final first = parts.firstOrNull;
    if (first == null ||
        !RegExp(
          r'^(?:about\b|welcome\b|.*\boverview\b)',
          caseSensitive: false,
        ).hasMatch(first.heading)) {
      return parts;
    }
    return [
      LiveSection(heading: '', level: 0, blocks: first.blocks),
      ...parts.skip(1),
    ];
  }

  Widget _page(
    BuildContext context, {
    required LiveFeed source,
    LiveFeed<ClubPage>? own,
    LiveState<ClubPage>? state,
    List<ListedTimes> listed = const [],
    int? listYear,
    SportCoordinator? coordinator,
    List<LiveSection> joining = const [],
  }) {
    final live = store.live;
    final paint = context.rc.paint(clubHue(club.kind));
    final page = state?.valueOrNull;
    final waiting = state is LiveWaiting;
    final sport = club.kind == ClubKind.sport;
    // Until the club's own page is here, the table might be contradicted by it.
    final times = waiting
        ? const ClubTimes()
        : ClubTimes.of(page: page, listed: listed);
    final mail = club.email ?? page?.contacts.firstOrNull?.link.path;
    final meets = times.practices.isNotEmpty || times.listed.isNotEmpty;
    final gutters = ridgeGutters(context);
    return RidgePage(
      title: club.name,
      longTitle: club.name.length > 36,
      paint: paint,
      seed: club.id,
      onRefresh: () => refreshLive(context, [source]),
      slivers: [
        SliverPadding(
          padding: gutters,
          sliver: SliverToBoxAdapter(
            child: _Hanging(store: store, club: club, paint: paint, mail: mail),
          ),
        ),
        SliverPadding(
          padding: gutters.copyWith(top: RidgeSpace.l),
          sliver: SliverList.list(
            children: ridgeCascade([
              if (sport)
                SportMembership(
                  store: store,
                  club: club,
                  paint: paint,
                  others: otherPrices(club, page),
                ),
              if (meets) ...[
                const RidgeSection('Practice times'),
                ClubTimesCard(
                  name: club.name,
                  times: times,
                  store: store,
                  paint: paint,
                  listYear: listYear,
                ),
              ],
              if (waiting) ...[
                const SizedBox(height: RidgeSpace.l),
                const RidgeLoadingCards(count: 2),
              ],
              if (page != null) ...[
                if (page.photos.isNotEmpty)
                  ClubPhoto(photos: page.photos, club: club.name, store: store),
                const SizedBox(height: RidgeSpace.xl),
                UctText(
                  _untitled(page.sections),
                  title: 'In the club’s words',
                  store: store,
                  paint: paint,
                ),
              ],
              if (own != null)
                LiveMissingNote(own, what: 'The club’s own page'),
              if (joining.isNotEmpty)
                RidgeReading(
                  title: 'How to join',
                  child: GuideSections(
                    [
                      for (final part in joining)
                        LiveSection(heading: '', level: 0, blocks: part.blocks),
                    ],
                    store: store,
                    paint: paint,
                    onSurface: true,
                  ),
                ),
              ClubContacts(
                club: club,
                store: store,
                page: page,
                coordinator: coordinator,
                mail: mail,
              ),
              if (!sport && club.group.about.isNotEmpty) ...[
                const SizedBox(height: RidgeSpace.m),
                RidgeReading(
                  title: 'About ${club.group.name.toLowerCase()} societies',
                  child: RidgeProse(club.group.about),
                ),
              ],
              const SizedBox(height: RidgeSpace.s),
              LiveSourceLine(source),
              if (meets && !times.fromClub) LiveSourceLine(live.sportTimes),
            ]),
          ),
        ),
      ],
    );
  }
}

/// The banner over the edge of the painted header, and what a student can do
/// next to it.
class _Hanging extends StatelessWidget {
  const _Hanging({
    required this.store,
    required this.club,
    required this.paint,
    this.mail,
  });

  final CampusStore store;
  final Club club;
  final RidgePaint paint;
  final String? mail;

  @override
  Widget build(BuildContext context) {
    final group = club.setting.isEmpty ? club.group.name : club.setting;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClubBanner(
          paint: paint,
          seed: club.id,
          glyph: clubGlyph(club),
          letter: clubLetter(club),
          width: 92,
        ),
        const SizedBox(width: RidgeSpace.l),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(group, style: context.type.lead),
                if (mail case final mail?)
                  Text(
                    // Large text breaks before the @, not in the last word.
                    mail.replaceFirst('@', '\u200b@'),
                    semanticsLabel: mail,
                    style: context.type.meta,
                  ),
                const SizedBox(height: RidgeSpace.m),
                Wrap(
                  spacing: RidgeSpace.s,
                  runSpacing: RidgeSpace.s,
                  children: [
                    ListenableBuilder(
                      listenable: store.followedClubs,
                      builder: (context, _) {
                        final followed = store.followedClubs.contains(club.id);
                        return RidgeButton(
                          label: followed ? 'Following' : 'Follow',
                          icon: followed
                              ? PhosphorIconsFill.heart
                              : PhosphorIconsRegular.heart,
                          variant: RidgeButtonStyle.tonal,
                          small: true,
                          onPressed: () => _follow(context, !followed),
                        );
                      },
                    ),
                    if (mail case final mail?)
                      WriteButton(store: store, address: mail),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _follow(BuildContext context, bool followed) {
    store.followedClubs.set(club.id, followed: followed);
    showRidgeToast(
      context,
      followed
          ? 'Following. It’s now at the top of your list.'
          : 'No longer at the top of your list',
      icon: followed ? PhosphorIconsFill.heart : PhosphorIconsRegular.heart,
    );
  }
}
