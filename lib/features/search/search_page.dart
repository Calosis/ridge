import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/campus_briefing.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/places_page.dart';
import '../mail/outlook_page.dart';
import '../services/service_pages.dart';
import '../shuttles/shuttles_page.dart';
import '../student/student_service_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.store, required this.briefing});

  final CampusStore store;
  final CampusBriefing briefing;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final controller = TextEditingController();
  final focus = FocusNode();
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer(const Duration(milliseconds: 320), () {
      if (mounted) focus.requestFocus();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  List<String> get recent =>
      widget.store.preferences.getStringList('recentSearches') ?? [];

  void remember() {
    final q = controller.text.trim();
    if (q.isEmpty) return;

    widget.store.preferences.setStringList(
      'recentSearches',
      [q, ...recent.where((s) => s != q)].take(5).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final q = controller.text.trim().toLowerCase();
    final places = q.isEmpty
        ? []
        : widget.store.buildings.where((b) => b.matches(q)).take(12).toList();
    final routes = q.isEmpty
        ? []
        : widget.store.routes
              .where(
                (r) => '${r.name} ${r.number} ${r.stops}'
                    .toLowerCase()
                    .contains(q),
              )
              .toList();
    final courses = q.isEmpty
        ? <StudentEvent>[]
        : widget.briefing.events
              .where(
                (e) => '${e.title} ${e.courseCode}'.toLowerCase().contains(q),
              )
              .take(8)
              .toList();
    final services = [
      (
        'Mail',
        PhosphorIconsDuotone.envelopeSimple,
        () =>
            ridgePush(context, OutlookPage(portal: widget.store.studentPortal)),
      ),
      for (final a in StudentArea.values)
        (
          a.label,
          a.icon,
          () => ridgePush(
            context,
            StudentServicePage(portal: widget.store.studentPortal, area: a),
          ),
        ),
    ];
    final found = services
        .where((s) => s.$1.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focus,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => remember(),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Places, courses, services',
                        prefixIcon: const Icon(
                          PhosphorIconsRegular.magnifyingGlass,
                        ),
                        suffixIcon: q.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(
                                  PhosphorIconsRegular.x,
                                  size: 18,
                                ),
                                onPressed: () {
                                  controller.clear();
                                  setState(() {});
                                },
                              ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: ridgeCascade([
                  if (q.isNotEmpty &&
                      widget.store.content.features.any(
                        (f) => f.title.toLowerCase().contains(q),
                      )) ...[
                    const RidgeSection('UCT services'),
                    RidgeGroup(
                      children: widget.store.content.features
                          .where(
                            (f) =>
                                f.kind != 'CONTAINER' &&
                                f.title.toLowerCase().contains(q),
                          )
                          .map(
                            (f) => RidgeRow(
                              title: f.title,
                              icon: PhosphorIconsDuotone.squaresFour,
                              color: c.atlantic,
                              onTap: () =>
                                  openFeature(context, widget.store, f),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (q.isEmpty) ...[
                    Text('Find your way.', style: RidgeType.display(34)),
                    const SizedBox(height: 10),
                    Text(
                      'A building, a course, a campus service.',
                      style: TextStyle(color: c.ink2),
                    ),
                    if (recent.isNotEmpty) ...[
                      const RidgeSection('Recent searches'),
                      RidgeGroup(
                        children: recent
                            .map(
                              (r) => RidgeRow(
                                title: r,
                                icon:
                                    PhosphorIconsRegular.clockCounterClockwise,
                                color: c.ink3,
                                onTap: () {
                                  controller.text = r;
                                  setState(() {});
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const RidgeSection('Try searching for'),
                    RidgeGroup(
                      children:
                          ['Menzies', 'Library', 'Claremont', 'Course results']
                              .map(
                                (s) => RidgeRow(
                                  title: s,
                                  icon: PhosphorIconsRegular.magnifyingGlass,
                                  color: c.kelp,
                                  onTap: () {
                                    controller.text = s;
                                    setState(() {});
                                  },
                                ),
                              )
                              .toList(),
                    ),
                  ] else ...[
                    if (places.isNotEmpty) ...[
                      const RidgeSection('Places'),
                      ...places.map(
                        (b) => BuildingTile(building: b, store: widget.store),
                      ),
                    ],
                    if (courses.isNotEmpty) ...[
                      const RidgeSection('Courses'),
                      RidgeGroup(
                        children: courses
                            .map(
                              (e) => RidgeRow(
                                title: e.title,
                                subtitle: '${e.courseCode} · ${e.location}',
                                icon: PhosphorIconsDuotone.graduationCap,
                                color: c.course(e.courseCode),
                                onTap: () {
                                  remember();
                                  ridgePush(
                                    context,
                                    StudentServicePage(
                                      portal: widget.store.studentPortal,
                                      area: StudentArea.timetable,
                                    ),
                                  );
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    if (routes.isNotEmpty) ...[
                      const RidgeSection('Jammie routes'),
                      ...routes.map(
                        (r) => RouteTile(route: r, store: widget.store),
                      ),
                    ],
                    if (found.isNotEmpty) ...[
                      const RidgeSection('Services'),
                      RidgeGroup(
                        children: found
                            .map(
                              (s) => RidgeRow(
                                title: s.$1,
                                icon: s.$2,
                                color: c.atlantic,
                                onTap: () {
                                  remember();
                                  s.$3();
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    if (places.isEmpty &&
                        routes.isEmpty &&
                        found.isEmpty &&
                        courses.isEmpty)
                      const RidgeEmpty(
                        title: 'No matches just yet.',
                        message: 'Try a building name, a course code such as CSC2002S, or a service such as Mail.',
                      ),
                    const SizedBox(height: 20),
                    TextButton.icon(
                      onPressed: () => openLink(
                        context,
                        Uri.https('www.uct.ac.za', '/search', {
                          'search_api_fulltext': controller.text,
                        }).toString(),
                      ),
                      icon: const Icon(
                        PhosphorIconsRegular.arrowUpRight,
                        size: 17,
                      ),
                      label: const Text('Search the UCT website'),
                    ),
                  ],
                ], replay: q),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
