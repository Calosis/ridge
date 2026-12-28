import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_today.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus_info/campus_info_page.dart';
import '../practical/practical_page.dart';
import '../practical/practical_topics.dart';
import '../services/service_pages.dart';
import '../start/start_now.dart';
import '../today/pins/pin_button.dart';
import '../today/pins/today_pins.dart';
import '../today/pins/today_shelf.dart';
import 'hub_directory.dart';
import 'hub_doors.dart';
import 'hub_services.dart';

/// Where is that UCT service? The student's own first, then the rest by name.
class HubPage extends StatefulWidget {
  const HubPage({
    super.key,
    required this.store,
    required this.scrollController,
    required this.onShuttle,
    required this.onSafety,
    this.onAmathuba,
  });

  final CampusStore store;
  final ScrollController scrollController;
  final VoidCallback onShuttle;
  final VoidCallback onSafety;

  /// Selects the Amathuba tab. Without it the pin opens Amathuba as a page.
  final VoidCallback? onAmathuba;

  @override
  State<HubPage> createState() => _HubPageState();
}

class _HubPageState extends State<HubPage> {
  CampusStore get store => widget.store;

  late final _today = store.live.campusLineChanges;
  bool _shown = false;

  /// The shell builds every tab at the start and lets only the chosen one tick.
  /// UCT is asked about today once the Hub is on the screen.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown && !_shown) unawaited(store.live.openCampusLine());
    _shown = shown;
  }

  void open(HubService service) => openHubService(
    context,
    store,
    service,
    onShuttle: widget.onShuttle,
    onAmathuba: widget.onAmathuba,
  );

  void pin(HubService service) => toggleTodayPin(
    context,
    store,
    TodayPin.page(service.id, title: service.title),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      store,
      store.content,
      store.personal,
      store.startList,
      TodayShelf.of(store),
      _today,
    ]),
    builder: (context, _) => RidgePage.tab(
      title: 'Hub',
      view: LandscapeView.hub,
      maxWidth: RidgeSpace.maxWide,
      controller: widget.scrollController,
      actions: [
        RidgeRoundButton(
          icon: PhosphorIconsRegular.pushPin,
          label: 'Pin services to Home',
          glass: true,
          onTap: () => showEditPins(context, store),
        ),
      ],
      slivers: [
        SliverPadding(
          padding: ridgeGutters(
            context,
            max: RidgeSpace.maxWide,
          ).copyWith(top: RidgeSpace.s),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RidgeEntrance(
                  child: _AtHand(
                    visitor: store.personal.isVisitor,
                    onCard: () =>
                        open(hubServices.firstWhere((s) => s.id == 'card')),
                    onSafety: widget.onSafety,
                  ),
                ),
                const SizedBox(height: RidgeSpace.m),
                _services(),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _services() {
    final content = store.content;
    // A session that lapsed is still a student's, so it says nothing here.
    final visitor = store.personal.isVisitor;
    final shelf = TodayShelf.of(store);
    final start = StartNow.of(store, ClockScope.now(context));
    final groups = [
      for (final group in HubGroup.values)
        (
          group: group,
          entries: [
            for (final service in hubServices)
              if (service.group == group &&
                  service.listed &&
                  service.available(content) &&
                  (service.screen != HubScreen.start || start.inSeason))
                (
                  service: service,
                  external: service.external(content),
                  signIn: visitor && service.needsUct,
                  pinned: shelf.contains(TodayPin.page(service.id)),
                ),
          ],
        ),
    ].where((group) => group.entries.isNotEmpty);
    final columns = RidgeColumns(
      flow: true,
      gap: RidgeSpace.xl,
      runGap: 20,
      children: [
        for (final (index, (:group, :entries)) in groups.indexed)
          RidgeEntrance(
            order: index + 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RidgeSection(group.title, first: true),
                if (group == HubGroup.study)
                  HubTiles(entries: entries, onOpen: open, onPin: pin)
                else
                  HubDirectory(entries: entries, onOpen: open, onPin: pin),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: RidgeSpace.m),
          child: RidgeSearchField(
            hint: 'All UCT services',
            trailing: Padding(
              padding: const EdgeInsetsDirectional.only(start: RidgeSpace.s),
              child: Icon(
                PhosphorIconsRegular.caretRight,
                size: 16,
                color: context.rc.ink3,
              ),
            ),
            onTap: () => ridgePush(context, ServiceDirectoryPage(store: store)),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeEntrance(order: 1, child: HubDoors(_doors())),
        const SizedBox(height: 20),
        columns,
      ],
    );
  }

  List<HubDoor> _doors() => [
    (
      title: 'What’s on',
      line:
          store.live.campusLine(ClockScope.now(context))?.text ??
          'Library hours, events and dates',
      icon: PhosphorIconsDuotone.calendarStar,
      hue: RidgeHue.atlantic,
      onTap: () => ridgePush(context, CampusInfoPage(store: store)),
    ),
    (
      title: 'How do I',
      // Reads on from the title.
      line: [
        for (final topic in practicalDoorTopics)
          topic[0].toLowerCase() + topic.substring(1),
      ].join(', '),
      icon: PhosphorIconsDuotone.signpost,
      hue: RidgeHue.restio,
      onTap: () => ridgePush(context, PracticalPage(store: store)),
    ),
  ];
}

/// What has to be found in a hurry, always in the same place: the student card
/// and Campus Protection, the one red thing on the page. The number and "all
/// hours": https://www.uct.ac.za/dsa/health-and-wellbeing/emergencies, checked
/// 22 December 2026.
class _AtHand extends StatelessWidget {
  const _AtHand({
    required this.visitor,
    required this.onCard,
    required this.onSafety,
  });

  final bool visitor;
  final VoidCallback onCard;
  final VoidCallback onSafety;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final navy = c.paint(RidgeHue.atlantic);
    final rows = [
      RidgeRow(
        leading: RidgeGlyph(
          PhosphorIconsFill.identificationCard,
          color: navy.tone,
          size: 42,
          solid: navy,
        ),
        title: 'Student card',
        subtitle: visitor ? 'UCT sign-in' : 'Your student number',
        onTap: onCard,
      ),
      RidgeRow(
        leading: RidgeGlyph(
          PhosphorIconsFill.shieldCheck,
          color: c.signal,
          size: 42,
          solid: RidgePaint(
            solid: RidgeColors.safetyRed,
            tone: c.signal,
            wash: c.washOf(c.signal),
          ),
        ),
        title: 'Campus Protection',
        subtitle: '021 650 2222, 24/7',
        onTap: onSafety,
      ),
    ];
    // Side by side over the two doors where those stand side by side too.
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        return box.maxWidth >= 260 * scale.clamp(1, 1.8) * 2 + RidgeSpace.m
            ? RidgeColumns(
                minWidth: 260,
                children: [
                  for (final row in rows)
                    RidgeCard(
                      padding: EdgeInsets.zero,
                      child: Align(heightFactor: 1, child: row),
                    ),
                ],
              )
            : RidgeGroup(inset: 72, children: rows);
      },
    );
  }
}
