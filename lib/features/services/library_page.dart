import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/library/library_client.dart';
import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/campus_clock.dart';
import '../../data/campus_info/campus_sources.dart';
import '../../data/campus_info/campus_today.dart';
import '../../data/content_json.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../campus_info/library_hours_page.dart';
import '../student/student_login_page.dart';
import 'library_account.dart';
import 'library_loans.dart';
import 'library_record_page.dart';
import 'library_results.dart';
import 'service_widgets.dart';

export 'library_record_page.dart';

/// The catalogue, with the student's own loans under the search field until
/// they look for something.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.store, this.productId = '2062'});

  final CampusStore store;
  final String productId;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final LibraryClient client;
  late final LibraryAccount account;
  late final list = LibraryReadingList(widget.store.preferences);
  final query = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();

  String field = 'any';
  String sort = 'rank';
  String scope = 'MyInst_and_CI';
  String type = '';

  bool busy = false;
  Object? error;
  int revision = 0;
  int total = 0;
  List<LibraryRecord> results = [];

  /// What the results on screen are for. Null while the page shows the account.
  String? term;
  bool allSearches = false;
  static const _fewSearches = 5;

  /// What is open in the detail side.
  Object? opened;

  static const _types = {
    '': 'Everything',
    'books': 'Books',
    'articles': 'Articles',
    'journals': 'Journals',
    'dissertations': 'Theses',
    'videos': 'Video',
  };
  static const _fields = {
    'any': 'Anywhere',
    'title': 'Title',
    'creator': 'Author',
    'sub': 'Subject',
    'isbn': 'ISBN',
    'issn': 'ISSN',
  };
  static const _sorts = {
    'rank': 'Best match',
    'date_d': 'Newest first',
    'date_a': 'Oldest first',
    'title': 'Title',
    'author': 'Author',
  };

  bool get refined => field != 'any' || sort != 'rank' || scope != client.scope;

  @override
  void initState() {
    super.initState();
    final config = object(
      object(widget.store.content.config['productContent'])[widget.productId],
    );
    client = LibraryClient(
      widget.store.studentPortal,
      baseUrl:
          config['baseUrl']?.toString() ??
          'https://uct.primo.exlibrisgroup.com',
      vid: config['vid']?.toString() ?? '27UCT_INST:27UCT',
      productId: widget.productId,
    );
    account = LibraryAccount(client);
    client
        .configuration()
        .then((_) {
          if (mounted) setState(() => scope = client.scope);
        })
        .catchError((_) {
          /* Verified defaults remain available offline. */
        });
    account.signedIn ? account.load() : account.reconnect();
    unawaited(widget.store.live.libraryHours.open());
  }

  @override
  void dispose() {
    revision++;
    account.dispose();
    client.dispose();
    list.dispose();
    query.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> search({bool append = false}) async {
    final wanted = append ? term : query.text.trim();
    if (wanted == null || wanted.isEmpty) {
      focus.requestFocus();
      return;
    }

    final current = ++revision;
    if (!append) {
      focus.unfocus();
      if (scroll.hasClients) scroll.jumpTo(0);
    }
    setState(() {
      busy = true;
      error = null;
      term = wanted;
      if (!append) {
        results = [];
        total = 0;
      }
    });
    try {
      final response = await client.search(
        wanted,
        offset: append ? results.length : 0,
        field: field,
        sort: sort,
        type: type,
        searchScope: scope,
      );
      if (!mounted || current != revision) return;
      setState(() {
        results = [if (append) ...results, ...response.records];
        total = response.total;
      });
      if (!append) await list.remember(wanted);
    } catch (e) {
      if (mounted && current == revision) {
        setState(() => error = e);
      }
    } finally {
      if (mounted && current == revision) setState(() => busy = false);
    }
  }

  void searchFor(String value) {
    query.text = value;
    search();
  }

  /// Back to loans and recent searches.
  void clear() {
    revision++;
    query.clear();
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      term = null;
      busy = false;
      error = null;
      results = [];
      total = 0;
      type = '';
    });
  }

  Future<void> signIn() async {
    await StudentLoginPage.open(context, widget.store.studentPortal);
    // Signing in as somebody loads their account by itself.
    if (!mounted || !account.signedIn) return;
    if (!account.loans.loaded && !account.loans.loading) account.load();
  }

  Future<void> refine() async {
    var draft = (field: field, scope: scope, sort: sort);
    final applied = await showRidgeSheet<bool>(
      context,
      title: 'Search options',
      builder: (context) => StatefulBuilder(
        builder: (context, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Choices(
              label: 'Look in',
              value: draft.field,
              values: _fields,
              onChanged: (value) => update(
                () => draft = (
                  field: value,
                  scope: draft.scope,
                  sort: draft.sort,
                ),
              ),
            ),
            _Choices(
              label: 'Collection',
              value: draft.scope,
              values: client.scopes,
              onChanged: (value) => update(
                () => draft = (
                  field: draft.field,
                  scope: value,
                  sort: draft.sort,
                ),
              ),
            ),
            _Choices(
              label: 'Order',
              value: draft.sort,
              values: _sorts,
              onChanged: (value) => update(
                () => draft = (
                  field: draft.field,
                  scope: draft.scope,
                  sort: value,
                ),
              ),
            ),
          ],
        ),
      ),
      footer: (context) => RidgeButton(
        label: 'Show results',
        expand: true,
        onPressed: () => Navigator.pop(context, true),
      ),
    );
    if (applied != true || !mounted) return;
    setState(() {
      field = draft.field;
      scope = draft.scope;
      sort = draft.sort;
    });
    search();
  }

  void open(BuildContext context, int index) {
    final record = results[index];
    show(
      context,
      LibraryRecordPage(
        key: ValueKey(record.id),
        record: record,
        store: widget.store,
        list: list,
        onSave: () => list.toggle(record),
        saved: list.contains(record),
      ),
      record.id,
    );
  }

  void openSaved(BuildContext context, int index) {
    final record = list.items[index];
    show(
      context,
      savedRecordPage(widget.store, list, record, onSearch: lookUp),
      record.id,
    );
  }

  LibraryReadingListPage get readingList =>
      LibraryReadingListPage(store: widget.store, list: list, onSearch: lookUp);

  /// Comes back to the catalogue from a saved record.
  void lookUp(BuildContext detail, String title) {
    if (insideDetail(context)) {
      final route = ModalRoute.of(context);
      Navigator.of(context).popUntil((other) => other == route);
    } else {
      RidgeListDetail.close(detail);
    }
    searchFor(title);
  }

  /// Opens [page] and remembers that it is there, so that Back closes it
  /// before it clears the search.
  Future<void> show(BuildContext context, Widget page, Object id) async {
    final again = opened == id;
    opened = id;
    await RidgeListDetail.open(context, page, id: id);
    if (!again && opened == id) opened = null;
  }

  @override
  Widget build(BuildContext context) {
    final searching = term != null;
    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && opened == null) clear();
      },
      child: ServicePanes(
        placeholder: ListenableBuilder(
          listenable: list,
          builder: (context, _) => list.length == 0
              ? const PanePlaceholder(
                  title: 'Choose a book or article',
                  message: 'You’ll see where to find it here.',
                )
              : readingList,
        ),
        builder: (context, split) => RidgePage(
          title: 'Libraries',
          controller: scroll,
          onRefresh: () async {
            if (searching) {
              await search();
            } else {
              await refreshLibrary(context, account);
            }
          },
          refreshLabel: searching ? 'Searching again' : 'Checking your loans',
          pinnedHeight: searchHeaderHeight(context, filters: searching),
          pinned: SearchHeader(
            field: RidgeSearchField(
              hint: 'Title, author or subject',
              controller: query,
              focusNode: focus,
              onChanged: (value) {
                if (value.isEmpty && searching) clear();
              },
              onSubmitted: (_) => search(),
            ),
            trailing: RidgeRoundButton(
              icon: PhosphorIconsBold.arrowRight,
              label: 'Search the library',
              size: 48,
              color: context.rc.onPrimary,
              background: context.rc.primary,
              onTap: search,
            ),
            filters: !searching
                ? null
                : (bleed) => RidgeChipBar<String>(
                    bleed: bleed,
                    gutter: bleed ? RidgeSpace.gutter : 0,
                    value: type,
                    values: _types,
                    leading: [
                      RidgeRoundButton(
                        icon: PhosphorIconsRegular.slidersHorizontal,
                        label: 'Search options',
                        size: 40,
                        badge: refined,
                        onTap: refine,
                      ),
                    ],
                    onChanged: (value) {
                      if (value == type) return;
                      setState(() => type = value);
                      search();
                    },
                  ),
          ),
          slivers: searching ? _results(context) : _landing(context, split),
        ),
      ),
    );
  }

  List<Widget> _landing(BuildContext context, bool split) => [
    ServiceSliver(
      children: [
        LibraryAccountView(account: account, onSignIn: signIn),
        ListenableBuilder(
          listenable: Listenable.merge([
            list,
            widget.store.studentPortal,
            widget.store.live.libraryHours,
          ]),
          builder: (context, _) {
            final chosen = RidgeListDetail.selected(context);
            // Beside the list, the books already stand in the next pane.
            final shelf = !split && list.length > 0;
            void all() => show(context, readingList, 'reading-list');
            return Column(
              children: [
                if (shelf)
                  LibraryShelf(
                    records: list.items,
                    onOpen: (index) => openSaved(context, index),
                    onAll: all,
                  ),
                const SizedBox(height: 24),
                RidgeGroup(
                  inset: 16,
                  children: [
                    RidgeRow(
                      title: 'Opening hours',
                      // Only on a day that differs from the usual ones.
                      subtitle: widget.store.live
                          .libraryLine(ClockScope.now(context))
                          ?.text,
                      onTap: () => openLibraryHours(context, widget.store),
                    ),
                    if (!shelf)
                      RidgeRow(
                        title: 'Reading list',
                        value: list.length == 0 ? null : '${list.length}',
                        selected: chosen == 'reading-list',
                        onTap: all,
                      ),
                    if (account.signedIn)
                      RidgeRow(
                        title: 'Loan history',
                        selected: chosen == 'history',
                        onTap: () => show(
                          context,
                          LibraryHistoryPage(
                            account: account,
                            onSignIn: signIn,
                          ),
                          'history',
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        ListenableBuilder(
          listenable: list,
          builder: (context, _) => _searches(context),
        ),
      ],
    ),
  ];

  Widget _searches(BuildContext context) {
    // What was just looked for stands in the search field.
    final searches = [
      for (final value in list.searches)
        if (value != term) value,
    ];
    if (searches.isEmpty) return const SizedBox.shrink();
    final shown = allSearches ? searches : searches.take(_fewSearches);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeSection(
          'Recent searches',
          action: 'Clear',
          onAction: list.forgetSearches,
        ),
        Wrap(
          spacing: RidgeSpace.s,
          runSpacing: RidgeSpace.s,
          children: [
            for (final value in shown)
              RidgeChip(
                value,
                icon: PhosphorIconsRegular.clockCounterClockwise,
                selected: false,
                onSelected: () => searchFor(value),
              ),
            if (searches.length > shown.length)
              RidgeChip(
                '${searches.length - shown.length} more',
                selected: false,
                onSelected: () => setState(() => allSearches = true),
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _results(BuildContext context) {
    if (results.isEmpty) {
      return [
        ServiceSliver(
          children: [
            if (busy)
              const ResultsSkeleton()
            else if (error != null)
              RidgeTrouble(
                error!,
                what: 'the results',
                who: 'the library',
                onRetry: search,
              )
            else
              RidgeEmpty(
                title: 'Nothing found for “$term”',
                message: type.isEmpty && !refined
                    ? 'Check the spelling, or try fewer words.'
                    : 'Try fewer words, or search everything.',
                action: type.isEmpty && !refined
                    ? null
                    : RidgeButton(
                        label: 'Search everything',
                        onPressed: () {
                          setState(() {
                            type = '';
                            field = 'any';
                            sort = 'rank';
                            scope = client.scope;
                          });
                          search();
                        },
                      ),
              ),
            if (!busy) _searches(context),
          ],
        ),
      ];
    }
    final gutters = ridgeGutters(context);
    return [
      SliverPadding(
        padding: gutters.copyWith(top: 6, bottom: 8),
        sliver: SliverToBoxAdapter(
          child: Text(
            total == 1 ? '1 result' : '${groupedNumber(total)} results',
            style: context.type.meta,
          ),
        ),
      ),
      SliverPadding(
        padding: gutters,
        sliver: ListenableBuilder(
          listenable: list,
          builder: (context, _) => RidgeSliverGroup(
            key: ValueKey(term),
            inset: LibraryResult.inset,
            itemCount: results.length,
            itemBuilder: (context, index) => LibraryResult(
              record: results[index],
              list: list,
              onTap: () => open(context, index),
            ),
          ),
        ),
      ),
      if (error != null || results.length < total)
        SliverPadding(
          padding: gutters.copyWith(top: 12),
          sliver: SliverToBoxAdapter(
            child: error != null
                ? RidgeNote(
                    troubleWords(error!, who: 'the library'),
                    title: 'Couldn’t load more results',
                    action: 'Try again',
                    onAction: () => search(append: true),
                  )
                : RidgeButton(
                    label: 'Show more results',
                    variant: RidgeButtonStyle.tonal,
                    loading: busy,
                    onPressed: () => search(append: true),
                  ),
          ),
        ),
    ];
  }
}

class _Choices extends StatelessWidget {
  const _Choices({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final String value;
  final Map<String, String> values;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.type.label),
        const SizedBox(height: 10),
        Wrap(
          spacing: RidgeSpace.s,
          runSpacing: RidgeSpace.s,
          children: [
            for (final entry in values.entries)
              RidgeChip(
                entry.value,
                selected: entry.key == value,
                onSelected: () => onChanged(entry.key),
              ),
          ],
        ),
      ],
    ),
  );
}
