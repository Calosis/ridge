import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../amathuba/amathuba_page.dart';
import '../mail/outlook_page.dart';
import '../services/service_pages.dart';
import '../student/student_service_page.dart';

class HubPage extends StatelessWidget {
  const HubPage({
    super.key,
    required this.store,
    required this.scrollController,
    required this.onCampus,
    required this.onShuttle,
    required this.onSafety,
    required this.onWelcome,
    required this.onSaved,
  });

  final CampusStore store;
  final ScrollController scrollController;
  final VoidCallback onCampus;
  final VoidCallback onShuttle;
  final VoidCallback onSafety;
  final VoidCallback onWelcome;
  final VoidCallback onSaved;

  void service(BuildContext context, StudentArea area) => ridgePush(
    context,
    StudentServicePage(portal: store.studentPortal, area: area),
  );

  void editPins(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (context) => SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Arrange your pins', style: RidgeType.display(24)),
            ),
            SizedBox(
              height: 270,
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: store.hubPins.length,
                onReorderItem: (old, next) {
                  final pins = store.hubPins.toList();
                  final item = pins.removeAt(old);
                  pins.insert(next, item);
                  store.setHubPins(pins);
                },
                itemBuilder: (context, i) => ListTile(
                  key: ValueKey(store.hubPins[i]),
                  title: Text(store.hubPins[i]),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(PhosphorIconsRegular.dotsSixVertical),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget external(
      String title,
      String sub,
      IconData icon,
      Color color,
      String url,
    ) => RidgeRow(
      title: title,
      subtitle: sub,
      icon: icon,
      color: color,
      external: true,
      onTap: () {
        const ids = {
          'Book a room or device': '59214',
          'Writing Centre': '82666',
          'Radio UCT': '3601',
          'Clubs & societies': '71130',
          'Financial aid': '79608',
          'Careers Service': '50688',
          'Report discrimination or harassment': '25830',
        };
        final f = store.content.feature(ids[title] ?? '');
        if (f != null) {
          openFeature(context, store, f);
        } else {
          openLink(context, url);
        }
      },
    );
    final pinIcons = {
      'Amathuba': PhosphorIconsDuotone.graduationCap,
      'Results': PhosphorIconsDuotone.exam,
      'Mail': PhosphorIconsDuotone.envelopeSimple,
      'Jammie': PhosphorIconsDuotone.bus,
    };
    final pinColors = {
      'Amathuba': c.erica,
      'Results': c.kelp,
      'Mail': c.atlantic,
      'Jammie': c.fynbos,
    };
    void pin(String title) {
      switch (title) {
        case 'Amathuba':
          ridgePush(context, const AmathubaPage());
        case 'Results':
          service(context, StudentArea.results);
        case 'Mail':
          ridgePush(context, OutlookPage(portal: store.studentPortal));
        case 'Jammie':
          onShuttle();
      }
    }

    return ListenableBuilder(
      listenable: Listenable.merge([store, store.content]),
      builder: (context, _) => CustomScrollView(
        controller: scrollController,
        key: const PageStorageKey('hub'),
        slivers: [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: RidgeEntrance(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Hub', style: RidgeType.display(34)),
                      const SizedBox(height: 8),
                      Text(
                        'Everything else, in its place.',
                        style: TextStyle(fontSize: 14, color: c.ink2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 130),
            sliver: SliverList.list(
              children: ridgeCascade([
                RidgeSection(
                  'Your pins',
                  action: 'Edit',
                  onAction: () => editPins(context),
                ),
                Row(
                  children: store.hubPins
                      .map(
                        (p) => Expanded(
                          child: RidgePress(
                            onTap: () => pin(p),
                            child: Column(
                              children: [
                                RidgeGlyph(
                                  pinIcons[p]!,
                                  color: pinColors[p]!,
                                  size: 54,
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  p,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 26),
                RidgeEntrance(
                  child: RidgeCard(
                    onTap: onSafety,
                    child: Row(
                      children: [
                        RidgeGlyph(
                          PhosphorIconsDuotone.shieldCheck,
                          color: c.signal,
                          size: 42,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Here if you need us.',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Campus Protection · 24/7',
                                style: TextStyle(fontSize: 12.5, color: c.ink2),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: c.signal,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'SOS',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const RidgeSection('Study'),
                RidgeGroup(
                  children: [
                    RidgeRow(
                      title: 'Course results',
                      subtitle: 'Your academic progress',
                      icon: PhosphorIconsDuotone.exam,
                      color: c.erica,
                      onTap: () => service(context, StudentArea.results),
                    ),
                    RidgeRow(
                      title: 'Libraries',
                      subtitle: 'Books, journals and study spaces',
                      icon: PhosphorIconsDuotone.books,
                      color: c.kelp,
                      onTap: () {
                        final f = store.content.feature('34909');
                        if (f != null) openFeature(context, store, f);
                      },
                    ),
                    external(
                      'Book a room or device',
                      'University resources',
                      PhosphorIconsDuotone.calendarCheck,
                      c.atlantic,
                      'https://bookmyresource.uct.ac.za',
                    ),
                    external(
                      'Writing Centre',
                      '1:1 consultations',
                      PhosphorIconsDuotone.penNib,
                      c.restio,
                      'https://humanities.uct.ac.za/writing-centre',
                    ),
                  ],
                ),
                const RidgeSection('Get around'),
                RidgeGroup(
                  children: [
                    RidgeRow(
                      title: 'Campus map',
                      subtitle: 'Buildings, departments and offices',
                      icon: PhosphorIconsDuotone.mapTrifold,
                      color: c.protea,
                      onTap: onCampus,
                    ),
                    RidgeRow(
                      title: 'Jammie Shuttle',
                      subtitle: 'Routes & published timetables',
                      icon: PhosphorIconsDuotone.bus,
                      color: c.fynbos,
                      onTap: onShuttle,
                    ),
                    RidgeRow(
                      title: 'Saved places & routes',
                      icon: PhosphorIconsDuotone.bookmarkSimple,
                      color: c.amber,
                      onTap: onSaved,
                    ),
                  ],
                ),
                const RidgeSection('Campus life'),
                RidgeGroup(
                  children: [
                    external(
                      'Radio UCT',
                      'Tune in online',
                      PhosphorIconsDuotone.radio,
                      c.disa,
                      'https://radio.uct.ac.za',
                    ),
                    external(
                      'Clubs & societies',
                      'Find your people',
                      PhosphorIconsDuotone.usersThree,
                      c.fynbos,
                      'https://uct.ac.za/students/student-life-sports-societies',
                    ),
                  ],
                ),
                const RidgeSection('Money & careers'),
                RidgeGroup(
                  children: [
                    RidgeRow(
                      title: 'Fee account',
                      subtitle: 'Your UCT account balance',
                      icon: PhosphorIconsDuotone.handCoins,
                      color: c.fynbos,
                      onTap: () => service(context, StudentArea.fees),
                    ),
                    external(
                      'Financial aid',
                      'Funding and fee queries',
                      PhosphorIconsDuotone.wallet,
                      c.kelp,
                      'https://uct.ac.za/students/fees-funding',
                    ),
                    external(
                      'Careers Service',
                      'Jobs, opportunities & appointments',
                      PhosphorIconsDuotone.briefcase,
                      c.atlantic,
                      'https://mycareer.uct.ac.za/students',
                    ),
                  ],
                ),
                const RidgeSection('More from UCT'),
                RidgeGroup(
                  children: [
                    for (final id in [
                      '76762',
                      '71131',
                      '15966',
                      '25056',
                      '23631',
                      '5129',
                      '78240',
                      '54153',
                      '4119',
                    ])
                      if (store.content.feature(id) case final f?)
                        RidgeRow(
                          title: f.title,
                          icon: PhosphorIconsDuotone.squaresFour,
                          color: context.rc.course(id),
                          onTap: () => openFeature(context, store, f),
                        ),
                    RidgeRow(
                      title: 'All UCT services',
                      subtitle: 'Live catalogue · includes new services automatically',
                      icon: PhosphorIconsDuotone.list,
                      color: context.rc.atlantic,
                      onTap: () => ridgePush(
                        context,
                        ServiceDirectoryPage(store: store),
                      ),
                    ),
                  ],
                ),
                const RidgeSection('Help'),
                RidgeGroup(
                  children: [
                    RidgeRow(
                      title: 'Campus notices',
                      icon: PhosphorIconsDuotone.megaphone,
                      color: c.amber,
                      onTap: () => service(context, StudentArea.alerts),
                    ),
                    external(
                      'Report discrimination or harassment',
                      'Office for Inclusivity & Change',
                      PhosphorIconsDuotone.handHeart,
                      c.protea,
                      'https://oic.uct.ac.za',
                    ),
                    RidgeRow(
                      title: 'New to UCT',
                      subtitle: 'A place to start',
                      icon: PhosphorIconsDuotone.compass,
                      color: c.restio,
                      onTap: () {
                        final f = store.content.feature('3609');
                        if (f != null) openFeature(context, store, f);
                      },
                    ),
                  ],
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
