import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/clubs/club_directory.dart';
import '../../data/clubs/club_models.dart';
import '../../data/clubs/club_sources.dart';
import '../../data/live/live.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_live.dart';
import '../services/service_navigation.dart';
import 'banner_strip.dart';
import 'club_details_page.dart';
import 'club_tile.dart';
import 'joining.dart';

/// Every club, society and student organisation that UCT lists. Joining, paying
/// and every form stay on UCT's own pages.
class ClubsPage extends StatelessWidget {
  const ClubsPage({super.key, required this.store, this.query = ''});

  final CampusStore store;

  /// Already in the search field, as when Ridge's own search led here.
  final String query;

  @override
  Widget build(BuildContext context) => RidgeListDetail(
    list: _ClubWall(store: store, query: query),
    placeholder: const RidgeEmpty(
      icon: PhosphorIconsDuotone.flagPennant,
      title: 'Choose a club',
      message: 'See what it costs, when it meets and how to join.',
    ),
  );
}

class _ClubWall extends StatefulWidget {
  const _ClubWall({required this.store, required this.query});

  final CampusStore store;
  final String query;

  @override
  State<_ClubWall> createState() => _ClubWallState();
}

class _ClubWallState extends State<_ClubWall> {
  late final _search = TextEditingController(text: widget.query);

  /// By name: UCT's groups are read again now and then.
  String? _group;

  /// The list has been filtered once, so its tiles are just there.
  bool _settled = false;

  /// The same lists give the same directory, which takes sorting to make.
  ClubDirectory _directory = ClubDirectory();
  (SportDirectory?, SocietyDirectory?, List<Club>?) _made = (null, null, null);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ClubDirectory _of(
    SportDirectory? sports,
    SocietyDirectory? societies,
    List<Club>? agencies,
  ) {
    final from = (sports, societies, agencies);
    if (from != _made) {
      _made = from;
      _directory = ClubDirectory(
        sports: sports,
        societies: societies,
        agencies: agencies,
      );
    }
    return _directory;
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.store.live;
    return LiveBuilder(
      feed: live.sports,
      builder: (context, sports) => LiveBuilder(
        feed: live.societies,
        builder: (context, societies) => LiveBuilder(
          feed: live.agencies,
          builder: (context, agencies) => ListenableBuilder(
            listenable: widget.store.followedClubs,
            builder: (context, _) => _page(
              context,
              _of(
                sports.valueOrNull,
                societies.valueOrNull,
                agencies.valueOrNull,
              ),
              societies.valueOrNull,
              [sports, societies, agencies],
            ),
          ),
        ),
      ),
    );
  }

  void _choose(ClubGroup? group) => setState(() {
    _group = group?.name;
    _settled = true;
  });

  void _open(BuildContext context, Club club) => RidgeListDetail.open(
    context,
    ClubDetailsPage(store: widget.store, club: club),
    id: club.id,
  );

  Widget _page(
    BuildContext context,
    ClubDirectory directory,
    SocietyDirectory? societies,
    List<LiveState> states,
  ) {
    final waiting = states.any((state) => state is LiveWaiting);
    final missing = states.whereType<LiveMissing>().toList();
    final live = widget.store.live;
    final gutters = ridgeGutters(context, max: RidgeSpace.maxWide);
    final query = _search.text.trim();
    final group = directory.groups
        .where((group) => group.name == _group)
        .firstOrNull;
    final found = directory.find(query, group: group);
    final followed = {
      for (final id in widget.store.followedClubs.ids.reversed)
        ?directory.club(id),
    };
    final showsFollowed = followed.isNotEmpty && query.isEmpty && group == null;
    final chosen = RidgeListDetail.selected(context);
    Widget tile(BuildContext context, Club club, bool wide) => ClubTile(
      club: club,
      wide: wide,
      followed: followed.contains(club),
      selected: chosen == club.id,
      showGroup: group == null,
      onTap: () => _open(context, club),
    );
    Widget box(Widget child) => SliverPadding(
      padding: gutters,
      sliver: SliverToBoxAdapter(child: child),
    );
    return RidgePage(
      title: 'Clubs and societies',
      maxWidth: RidgeSpace.maxWide,
      onRefresh: () => refreshLive(context, [
        live.sports,
        live.societies,
        live.agencies,
        live.sportNotices,
      ]),
      pinned: RidgeSearchField(
        hint: 'Search by name',
        controller: _search,
        onChanged: (_) => setState(() => _settled = true),
      ),
      pinnedHeight: 66,
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: RidgeSpace.s)),
        if (directory.groups.length > 1)
          SliverToBoxAdapter(
            child: BannerStrip(
              directory: directory,
              value: group,
              onChanged: _choose,
              gutters: gutters,
            ),
          ),
        if (showsFollowed) ...[
          box(const RidgeSection('Following')),
          SliverPadding(
            padding: gutters,
            sliver: SliverClubGrid(
              count: followed.length,
              settled: _settled,
              tile: (context, index, {required wide}) =>
                  tile(context, followed.elementAt(index), wide),
            ),
          ),
        ],
        if (found.isNotEmpty)
          box(
            RidgeSection(
              query.isNotEmpty
                  ? 'Found'
                  : group == null
                  ? 'From A to Z'
                  : group.name,
            ),
          ),
        SliverPadding(
          padding: gutters,
          sliver: SliverClubGrid(
            count: found.length,
            settled: _settled,
            tile: (context, index, {required wide}) =>
                tile(context, found[index], wide),
          ),
        ),
        if (directory.clubs.isEmpty && waiting)
          SliverPadding(
            padding: gutters.copyWith(top: RidgeSpace.l),
            sliver: const SliverToBoxAdapter(child: ClubGridSkeleton()),
          ),
        if (directory.clubs.isNotEmpty && found.isEmpty)
          box(
            RidgeEmpty(
              compact: true,
              icon: PhosphorIconsDuotone.flagPennant,
              title: group != null
                  ? 'Not in this group'
                  : missing.isEmpty && !waiting
                  ? 'UCT lists no club by that name'
                  : 'Nothing found yet',
              message: group != null
                  ? 'It may be in another one.'
                  : missing.isEmpty && !waiting
                  ? 'Try a shorter word, or what it is about: “sail”, “law”.'
                  : 'Some of UCT’s lists didn’t load, so it may still exist.',
              action: RidgeButton(
                label: group == null ? 'Show all' : 'Search all groups',
                variant: RidgeButtonStyle.tonal,
                small: true,
                onPressed: () => setState(() {
                  if (group == null) _search.clear();
                  _group = null;
                }),
              ),
            ),
          ),
        SliverPadding(
          padding: gutters,
          sliver: SliverList.list(
            children: [
              if (missing.length == states.length)
                RidgeTrouble(
                  missing.first.problem.trouble,
                  what: 'the clubs and societies',
                  onRetry: () {
                    live.sports.refresh();
                    live.societies.refresh();
                    live.agencies.refresh();
                  },
                  onOpen: () =>
                      openLink(context, '${live.societies.source.official}'),
                )
              else ...[
                LiveMissingNote(live.sports, what: 'Sport clubs'),
                LiveMissingNote(live.societies, what: 'Societies'),
                LiveMissingNote(live.agencies, what: 'Development agencies'),
              ],
              if (directory.clubs.isNotEmpty && query.isEmpty)
                ..._joining(context, societies),
              const SizedBox(height: RidgeSpace.s),
              for (final feed in switch (group?.kind) {
                ClubKind.sport => [live.sports],
                ClubKind.agency => [live.agencies],
                // Both others come from Student Affairs.
                null => [live.sports, live.societies],
                _ => [live.societies],
              })
                LiveSourceLine(feed),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _joining(BuildContext context, SocietyDirectory? societies) {
    final store = widget.store;
    final c = context.rc;
    final content = store.content;
    final joined = [
      for (final feature in content.features)
        // UCT Mobile's own two lists of what the student has joined.
        if (feature.kind.startsWith('AEK') &&
            RegExp('club|societ', caseSensitive: false).hasMatch(feature.title))
          if (content.component(feature.kind) case final path?)
            (feature.title, path),
    ];
    return [
      const RidgeSection('Join or start one'),
      RidgeGroup(
        children: [
          RidgeRow(
            icon: PhosphorIconsDuotone.volleyball,
            color: c.fynbos,
            title: 'Sign up for a sport club',
            onTap: () => openSignUpSteps(context, store),
          ),
          if (hasText(societies?.joining ?? const []))
            RidgeRow(
              icon: PhosphorIconsDuotone.usersThree,
              color: c.erica,
              title: 'Join a society',
              onTap: () => openJoinSociety(context, store),
            ),
          if (hasText(societies?.starting ?? const []))
            RidgeRow(
              icon: PhosphorIconsDuotone.flagPennant,
              color: c.kelp,
              title: 'Start a society',
              onTap: () => openStartSociety(context, store),
            ),
          if (store.studentPortal.authenticated)
            for (final (title, path) in joined)
              RidgeRow(
                icon: PhosphorIconsDuotone.identificationBadge,
                color: c.atlantic,
                title: '$title you have joined',
                subtitle: 'On UCT Mobile’s own page',
                onTap: () => openServiceLink(
                  context,
                  store,
                  path,
                  title: title,
                  id: 'joined.$title',
                ),
              ),
        ],
      ),
    ];
  }
}
