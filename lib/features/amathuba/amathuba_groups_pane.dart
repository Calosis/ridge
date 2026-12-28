import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/amathuba/course_tools_api.dart';
import '../../core/campus_clock.dart';
import '../../data/amathuba/assignment_deadline.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/landscape/groups/group_table.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_refresh.dart';
import '../../ui/ridge_skeleton.dart';
import 'assignments/activity_parts.dart';
import 'groups/group_cards.dart';
import 'learning_blank.dart';
import 'learning_content.dart';
import 'learning_course_components.dart';
import 'learning_web_button.dart';
import 'reading/learning_prose.dart';
import 'reading/lecturer_html.dart';

/// The groups the student is in, then the ones they can still join.
class AmathubaGroupsPane extends StatefulWidget {
  const AmathubaGroupsPane({
    super.key,
    required this.orgUnitId,
    this.client,
    this.courseSeed,
    this.padding = coursePagePadding,
  });

  final OrgUnit orgUnitId;
  final AmathubaClient? client;

  /// Chooses the course's pigment. Never shown as text.
  final String? courseSeed;
  final EdgeInsetsGeometry padding;

  @override
  State<AmathubaGroupsPane> createState() => _GroupsState();
}

class _GroupsState extends State<AmathubaGroupsPane>
    with AutomaticKeepAliveClientMixin {
  AmathubaClient get api => widget.client ?? AmathubaClient.instance;

  final scroll = ScrollController();
  final expanded = <String>{};
  AmathubaGroupList? data;
  bool busy = false;

  /// The groups are on the page, so that what changes moves what is below it.
  /// The first time everything comes in together where it belongs.
  bool settled = false;

  /// The group being joined or left, so its own button can say so.
  String? changing;

  /// The group that was joined a moment ago.
  String? joined;
  String? error;
  String query = '';
  String category = '';
  bool placesOnly = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh({bool changed = false}) async {
    if (busy) return;

    // The first time nobody asked, and after a change there is a note.
    final asked = data != null && !changed && error == null;

    settled = data != null;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await api.courseGroups(widget.orgUnitId);
      if (!mounted) return;
      setState(() => data = result);
      WidgetsBinding.instance.addPostFrameCallback((_) => settled = true);
    } catch (e) {
      if (!mounted) return;
      if (asked) {
        showLearningTrouble(
          context,
          e,
          onRetry: () {
            if (mounted) refresh();
          },
        );
        return;
      }
      setState(() {
        error = learningError(e);
        // After joining or leaving, the old list is known to be wrong.
        if (changed) data = null;
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _ask(AmathubaGroup group, {required bool leave}) async {
    if (busy) return;
    final confirmed = await showRidgeConfirm(
      context,
      title: '${leave ? 'Leave' : 'Join'} ${group.name}?',
      message: leave
          ? 'You lose your place in this group. You may not be able to join '
                'it again.'
          : _joining(group),
      confirm: leave ? 'Leave group' : 'Join group',
      danger: leave,
    );
    if (confirmed && mounted) await change(group, leave: leave);
  }

  String _joining(AmathubaGroup group) {
    final end = data?.categories[group.categoryId]?.end;
    final now = ClockScope.now(context);
    final already = data?.mine
        .where((mine) => mine.categoryId == group.categoryId)
        .firstOrNull;
    return [
      'Your lecturer and the group’s members will see that you joined.',
      if (already != null)
        'You’re already in ${already.name}. Amathuba may only allow one group '
            'here.',
      if (end != null && uctTime(end).isAfter(now))
        'You can leave again until ${inSentence(plainDeadline(end, now))}.'
      else
        'You can leave again while joining is open.',
    ].join(' ');
  }

  Future<void> change(AmathubaGroup group, {required bool leave}) async {
    if (busy) return;
    setState(() {
      busy = true;
      changing = _key(group);
      error = null;
    });
    var success = false;
    try {
      if (leave) {
        await api.leaveCourseGroup(widget.orgUnitId, group);
      } else {
        await api.joinCourseGroup(widget.orgUnitId, group);
      }
      success = true;
    } catch (e) {
      // Without an answer it may have happened after all.
      final refused = e is AmathubaException && (e.statusCode ?? 500) < 500;
      if (mounted) {
        setState(
          () => error = refused
              ? undoneWords(
                  leave
                      ? 'You haven’t left the group'
                      : 'You haven’t joined the group',
                  e,
                )
              : 'Amathuba didn’t answer, so check whether this was saved.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          if (!success) changing = null;
        });
      }
    }
    if (!success || !mounted) return;
    showRidgeToast(
      context,
      leave ? 'You left ${group.name}.' : 'You joined ${group.name}.',
      icon: PhosphorIconsFill.checkCircle,
    );
    joined = leave ? null : _key(group);
    await refresh(changed: true);
    if (!mounted) return;
    setState(() => changing = null);
    if (!leave && scroll.hasClients) {
      unawaited(
        scroll.animateTo(
          0,
          duration: context.reduceMotion
              ? const Duration(milliseconds: 1)
              : RidgeMotion.emphasized,
          curve: RidgeMotion.curve,
        ),
      );
    }
  }

  static String _key(AmathubaGroup group) => '${group.categoryId}:${group.id}';

  String _categoryName(AmathubaGroup group) =>
      data?.categories[group.categoryId]?.name ?? group.category;

  bool _matches(AmathubaGroup group) => learningMatches(query, [
    group.name,
    _categoryName(group),
    plainText(group.description),
  ]);

  Future<void> _details(AmathubaGroup group) async {
    final join = await showRidgeSheet<bool>(
      context,
      title: group.name,
      subtitle: [
        _categoryName(group),
        ?membersWord(group),
        if (freePlaces(group, data?.categories[group.categoryId])
            case final free? when free > 0)
          placesWord(free),
      ].join(' · '),
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: RidgeSpace.m,
        children: [
          if (!lecturerHtmlIsEmpty(group.description))
            LearningProse(group.description, client: api),
          Text(
            group.full ? 'This group is full.' : _joining(group),
            style: context.type.meta,
          ),
        ],
      ),
      footer: group.full || error != null
          ? null
          : (context) => RidgeButton(
              label: 'Join group',
              expand: true,
              onPressed: () => Navigator.pop(context, true),
            ),
    );
    if (join == true && mounted) await change(group, leave: false);
  }

  /// Keeps its place on the page also when there is nothing to show in it, so
  /// that it can come and go smoothly. [stamp] is what makes it look different.
  Widget _part(String name, {Object? stamp = '', Widget? child}) =>
      RidgeArrival(
        key: ValueKey(name),
        stamp: child == null ? null : stamp,
        resize: settled,
        child: child ?? const SizedBox(width: double.infinity),
      );

  static const _later = [
    'mine', 'not loaded', 'filters', 'open', 'no match', 'door', //
  ];

  /// What a group looks like in a list.
  static Object _look(AmathubaGroup group) =>
      '${_key(group)} ${group.members} ${group.full}';

  List<Widget> _content(AmathubaGroupList value, DateTime now) {
    final pigment = widget.courseSeed == null
        ? context.rc.paint(RidgeHue.fynbos)
        : context.rc.coursePaint(widget.courseSeed!);
    final searching = query.trim().isNotEmpty;
    // The one that was joined just now is what the student looks for.
    bool isJoined(AmathubaGroup group) => _key(group) == joined;
    final mine = [
      ...value.mine.where(isJoined),
      ...value.mine.where((group) => !isJoined(group)),
    ].where(_matches).toList();
    final rooms = Map.fromIterables(
      value.mine.map(_key),
      GroupRoom.assign([
        for (final group in value.mine) '${_categoryName(group)} ${group.name}',
      ]),
    );
    final categories = {
      for (final group in value.available)
        group.categoryId: _categoryName(group),
    };
    final someFull = value.available.any((group) => group.full);
    final open = <String, List<AmathubaGroup>>{};
    for (final group in value.available) {
      if ((category.isEmpty || category == group.categoryId) &&
          (!placesOnly || !group.full) &&
          _matches(group)) {
        open.putIfAbsent(group.categoryId, () => []).add(group);
      }
    }
    final places = value.available.where((group) => !group.full).length;
    final nothing =
        value.mine.isEmpty &&
        value.available.isEmpty &&
        value.availableError == null;
    final many = value.mine.length + value.available.length > 5;
    final answer = switch (value.mine.length) {
      0 => 'Not in a group yet',
      1 => 'In 1 group',
      final count => 'In $count groups',
    };
    final detail = value.availableError != null
        ? null
        : places == 0
        ? 'No groups are open to join'
        : '$places ${value.mine.isEmpty ? '' : 'more '}${places == 1 ? 'group has' : 'groups have'} places';
    return [
      _part(
        'answer',
        stamp: nothing ? 'nothing' : (answer, detail),
        child: nothing
            ? LearningBlank(
                place: LearningPlace.groups,
                title: 'No groups yet',
                message: 'They show up here when your lecturer sets them up.',
                doors: [
                  LearningWebButton.row(
                    orgUnitId: widget.orgUnitId,
                    tool: 'Groups',
                    bare: true,
                  ),
                ],
              )
            : SearchableAnswer(
                answer,
                detail: detail,
                searchHint: 'Search groups',
                query: query,
                onSearch: many || searching
                    ? (value) => setState(() => query = value)
                    : null,
              ),
      ),
      _part(
        'mine',
        stamp: mine.map(_look).join(' '),
        child: mine.isEmpty
            ? null
            : RidgeColumns(
                minWidth: activityColumn,
                children: [
                  for (final group in mine)
                    MyGroup(
                      key: ValueKey('mine ${_key(group)}'),
                      client: api,
                      group: group,
                      room: rooms[_key(group)]!,
                      category: value.categories[group.categoryId],
                      categoryName: _categoryName(group),
                      arriving: isJoined(group),
                      pigment: pigment,
                      locked: _locked(group, value, now),
                      loading: changing == _key(group),
                      onLeave: busy || error != null
                          ? null
                          : () => _ask(group, leave: true),
                    ),
                ],
              ),
      ),
      _part(
        'not loaded',
        child: value.availableError == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: RidgeSpace.l),
                child: RidgeNote(
                  value.availableError!,
                  title: 'Couldn’t load the groups you can join',
                  action: 'Refresh groups',
                  onAction: busy ? null : refresh,
                ),
              ),
      ),
      _part(
        'filters',
        child: categories.length < 2 && !someFull
            ? null
            : Padding(
                padding: EdgeInsets.only(
                  top: value.mine.isEmpty ? 0 : RidgeSpace.xl,
                ),
                child: RidgeChipBar<String>(
                  value: category,
                  leading: [
                    if (someFull)
                      RidgeChip(
                        'Not full',
                        selected: placesOnly,
                        onSelected: () =>
                            setState(() => placesOnly = !placesOnly),
                      ),
                  ],
                  values: {
                    if (categories.length > 1) ...{
                      '': 'All categories',
                      ...categories,
                    },
                  },
                  onChanged: (value) => setState(() => category = value),
                ),
              ),
      ),
      _part(
        'open',
        stamp: open.values.expand((groups) => groups).map(_look).join(' '),
        child: open.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 20),
                child: RidgeColumns(
                  flow: true,
                  minWidth: activityColumn,
                  gap: RidgeSpace.xl,
                  runGap: 20,
                  children: [
                    for (final entry in open.entries)
                      Column(
                        key: ValueKey(entry.key),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _CategoryHeading(
                            name: categories[entry.key]!,
                            category: value.categories[entry.key],
                            mine: value.mine
                                .where((group) => group.categoryId == entry.key)
                                .map((group) => group.name)
                                .firstOrNull,
                            now: now,
                          ),
                          _OpenGroups(
                            groups: entry.value,
                            inset: OpenGroup.inset(value.categories[entry.key]),
                            expanded: searching || expanded.contains(entry.key),
                            onExpand: () =>
                                setState(() => expanded.add(entry.key)),
                            builder: (group) => OpenGroup(
                              key: ValueKey(_key(group)),
                              group: group,
                              category: value.categories[entry.key],
                              pigment: pigment,
                              loading: changing == _key(group),
                              onTap: () => _details(group),
                              onJoin: busy || error != null
                                  ? null
                                  : () => _ask(group, leave: false),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
      ),
      _part(
        'no match',
        child: mine.isEmpty && open.isEmpty && value.available.isNotEmpty
            ? const LearningBlank(
                place: LearningPlace.search,
                title: 'No matching groups',
                message: 'Try a different search or change your filters.',
              )
            : null,
      ),
      _part(
        'door',
        child: nothing
            ? null
            : LearningWebButton.row(
                orgUnitId: widget.orgUnitId,
                tool: 'Groups',
              ),
      ),
    ];
  }

  /// Why this group cannot be left from here, or null when it can.
  String? _locked(AmathubaGroup group, AmathubaGroupList value, DateTime now) {
    final rules = value.categories[group.categoryId];
    if (rules?.canSelfEnroll(DateTime.now()) == true) return null;
    if (value.categoryError != null) {
      return 'You can’t leave from here right now. The group’s rules didn’t load.';
    }
    final end = rules?.end;
    return end != null && uctTime(end).isBefore(now)
        ? 'You can’t leave any more. This closed '
              '${inSentence(plainDeadline(end, now))}.'
        : 'You can’t leave this group yourself. Ask your lecturer to move you.';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final value = data;
    return RidgeRefresh(
      onRefresh: refresh,
      refreshing: busy && value != null && changing == null,
      refreshLabel: 'Checking groups',
      child: ListView(
        controller: scroll,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: widget.padding,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _part(
            'note',
            stamp: error,
            child: error == null || value == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(bottom: RidgeSpace.l),
                    child: RidgeNote(
                      error!,
                      tone: RidgeTone.caution,
                      action: 'Refresh groups',
                      onAction: busy ? null : refresh,
                    ),
                  ),
          ),
          if (value != null)
            ..._content(value, ClockScope.now(context))
          else ...[
            _part(
              'answer',
              stamp: error,
              child: error == null
                  ? const _GroupsLoading()
                  : LearningBlank.failed(
                      error!,
                      title: 'Couldn’t load your groups',
                      action: 'Refresh groups',
                      onRetry: busy ? null : refresh,
                      doors: [
                        LearningWebButton.row(
                          orgUnitId: widget.orgUnitId,
                          tool: 'Groups',
                          bare: true,
                        ),
                      ],
                    ),
            ),
            // Where the groups will be.
            for (final name in _later) _part(name),
          ],
        ],
      ),
    );
  }
}

/// What the groups of one category are, and until when they are open.
class _CategoryHeading extends StatelessWidget {
  const _CategoryHeading({
    required this.name,
    required this.category,
    required this.mine,
    required this.now,
  });

  final String name;
  final AmathubaGroupCategory? category;

  /// The student's group in this category already, if any.
  final String? mine;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final end = category?.end;
    final facts = [
      if (end != null && uctTime(end).isAfter(now))
        'Open to join until ${inSentence(plainDeadline(end, now))}'
      else
        'Open to join',
      if (mine != null) 'You are in $mine',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RidgeSection(name, first: true),
        Padding(
          padding: const EdgeInsets.only(bottom: RidgeSpace.m),
          child: Text(facts.join(' · '), style: context.type.meta),
        ),
      ],
    );
  }
}

class _OpenGroups extends StatelessWidget {
  const _OpenGroups({
    required this.groups,
    required this.inset,
    required this.expanded,
    required this.onExpand,
    required this.builder,
  });

  final List<AmathubaGroup> groups;
  final double inset;
  final bool expanded;
  final VoidCallback onExpand;
  final Widget Function(AmathubaGroup group) builder;

  @override
  Widget build(BuildContext context) {
    final folds = groups.length > 7 && !expanded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RidgeResize(
          child: RidgeGroup(
            inset: inset,
            children: [
              for (final group in folds ? groups.take(5) : groups)
                builder(group),
            ],
          ),
        ),
        if (folds)
          RidgeButton(
            label: 'Show all ${groups.length}',
            variant: RidgeButtonStyle.quiet,
            small: true,
            onPressed: onExpand,
          ),
      ],
    );
  }
}

class _GroupsLoading extends StatelessWidget {
  const _GroupsLoading();

  @override
  Widget build(BuildContext context) => const RidgeSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: 9),
        SkeletonBlock(width: 148, height: 26, radius: RidgeRadius.tag),
        SizedBox(height: 13),
        SkeletonBlock(width: 176),
        SizedBox(height: 26),
        SkeletonBlock(
          width: double.infinity,
          height: 268,
          radius: RidgeRadius.card,
        ),
        SizedBox(height: 40),
        SkeletonBlock(width: 120, height: 20, radius: RidgeRadius.tag),
        SizedBox(height: 18),
        SkeletonBlock(
          width: double.infinity,
          height: 230,
          radius: RidgeRadius.card,
        ),
      ],
    ),
  );
}
