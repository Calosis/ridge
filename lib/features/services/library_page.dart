import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/library/library_client.dart';
import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../data/content_json.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_select.dart';
import '../student/student_login_page.dart';
import 'library_record_page.dart';

export 'library_record_page.dart';

const libraryAccountSections = {
  'Loans': 'loans',
  'Requests': 'requests',
  'Charges': 'fines',
  'Notices': 'blocks_messages',
};

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.store, this.productId = '2062'});

  final CampusStore store;
  final String productId;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final LibraryClient client;
  final query = TextEditingController();
  String section = 'Search';
  String field = 'any';
  String sort = 'rank';
  String scope = 'MyInst_and_CI';
  String type = '';
  bool busy = false;
  bool advanced = false;
  bool searched = false;
  bool historic = false;
  bool more = false;
  String? error;
  int revision = 0;
  int total = 0;
  int accountOffset = 1;
  List<LibraryRecord> results = [];
  Map<String, dynamic> account = {};
  List<Map<String, dynamic>> accountRows = [];
  String? _savedJson;
  Map<String, dynamic> _savedRecords = const {};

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
    client
        .configuration()
        .then((_) {
          if (mounted) setState(() => scope = client.scope);
        })
        .catchError((_) {
          /* Verified defaults remain available offline. */
        });
  }

  @override
  void dispose() {
    revision++;
    client.dispose();
    query.dispose();
    super.dispose();
  }

  List<String> get history =>
      widget.store.preferences.getStringList('libraryHistory') ?? [];

  Map<String, dynamic> get saved {
    final source = widget.store.preferences.getString('librarySaved');
    if (source != _savedJson) {
      _savedJson = source;
      try {
        _savedRecords = source == null ? const {} : object(jsonDecode(source));
      } on FormatException {
        _savedRecords = const {};
      }
    }
    return _savedRecords;
  }

  Future<void> toggle(LibraryRecord record) async {
    final values = {...saved};
    if (values.containsKey(record.id)) {
      values.remove(record.id);
    } else {
      values[record.id] = record.raw;
    }
    await widget.store.preferences.setString(
      'librarySaved',
      jsonEncode(values),
    );
    if (mounted) setState(() {});
  }

  Future<void> search({bool append = false}) async {
    if (query.text.trim().isEmpty) return;

    final current = ++revision;
    setState(() {
      busy = true;
      error = null;
      searched = true;
      if (!append) results = [];
    });
    try {
      final response = await client.search(
        query.text,
        offset: append ? results.length : 0,
        field: field,
        sort: sort,
        type: type,
        searchScope: scope,
      );
      if (!mounted || current != revision) return;
      await widget.store.preferences.setStringList(
        'libraryHistory',
        [
          query.text.trim(),
          ...history.where((s) => s != query.text.trim()),
        ].take(25).toList(),
      );
      setState(() {
        results = [if (append) ...results, ...response.records];
        total = response.total;
      });
    } catch (e) {
      if (mounted && current == revision) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'The catalogue couldn’t load. Please retry.',
        );
      }
    } finally {
      if (mounted && current == revision) setState(() => busy = false);
    }
  }

  Future<void> loadAccount({bool append = false}) async {
    final current = ++revision;
    setState(() {
      busy = true;
      error = null;
      if (!append) {
        accountRows = [];
        accountOffset = 1;
      }
    });
    final key = libraryAccountSections[section]!;
    try {
      final value = await client.account(
        key,
        offset: accountOffset,
        history: historic,
      );
      if (!mounted || current != revision) return;
      final rows = accountItems(value, key);
      setState(() {
        account = value;
        accountRows = [if (append) ...accountRows, ...rows];
        accountOffset += 20;
        more = libraryText(object(value[key])['showmore']) == 'Y';
      });
    } catch (e) {
      if (mounted && current == revision) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'Your library account didn’t load. Please retry.',
        );
      }
    } finally {
      if (mounted && current == revision) setState(() => busy = false);
    }
  }

  void choose(String value) {
    revision++;
    setState(() {
      section = value;
      error = null;
      busy = false;
    });
    if (libraryAccountSections.containsKey(value)) loadAccount();
  }

  Future<void> cancelLibraryRequest(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this library request?'),
        content: Text(libraryText(row['title'])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => busy = true);
    try {
      await client.cancelRequest(
        libraryText(row['requestid']),
        libraryText(row['type']),
      );
      if (mounted) await loadAccount();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'The request could not be cancelled.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> renewAll() async {
    setState(() => busy = true);
    try {
      final result = await client.renewAll();
      final rows = records(object(result['loans'])['loan']);
      final count = rows.where((r) => r['renewed'] == 'Y').length;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count of ${rows.length} loans renewed.')),
        );
        await loadAccount();
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is PortalException
              ? e.message
              : 'The loans could not be renewed.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return RidgePage(
      title: 'UCT Libraries',
      subtitle: 'A world of ideas, in reach',
      actions: [
        IconButton(
          tooltip: 'Refresh library',
          onPressed: () => section == 'Search'
              ? search()
              : libraryAccountSections.containsKey(section)
              ? loadAccount()
              : setState(() {}),
          icon: const Icon(Icons.refresh),
        ),
      ],
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final name in [
                'Search',
                'Loans',
                'Requests',
                'Charges',
                'Notices',
                'Saved',
                'History',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: RidgeChip(
                    name,
                    selected: section == name,
                    onSelected: () => choose(name),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (section == 'Search') ...[
          TextField(
            controller: query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => search(),
            decoration: InputDecoration(
              hintText: 'Books, articles, journals…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Search catalogue',
                onPressed: busy ? null : () => search(),
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => advanced = !advanced),
              icon: Icon(advanced ? Icons.tune : Icons.tune_outlined, size: 18),
              label: const Text('Search options'),
            ),
          ),
          if (advanced)
            RidgeCard(
              child: Column(
                children: [
                  picker('Search in', field, const {
                    'any': 'All fields',
                    'title': 'Title',
                    'creator': 'Author',
                    'sub': 'Subject',
                    'isbn': 'ISBN',
                    'issn': 'ISSN',
                  }, (v) => setState(() => field = v)),
                  const SizedBox(height: 14),
                  picker(
                    'Collection',
                    scope,
                    client.scopes,
                    (v) => setState(() => scope = v),
                  ),
                  const SizedBox(height: 14),
                  picker('Sort results', sort, const {
                    'rank': 'Relevance',
                    'date_d': 'Newest first',
                    'date_a': 'Oldest first',
                    'title': 'Title',
                    'author': 'Author',
                  }, (v) => setState(() => sort = v)),
                  const SizedBox(height: 14),
                  picker('Resource type', type, const {
                    '': 'All resources',
                    'books': 'Books',
                    'articles': 'Articles',
                    'journals': 'Journals',
                    'dissertations': 'Dissertations',
                    'videos': 'Video',
                  }, (v) => setState(() => type = v)),
                  const SizedBox(height: 18),
                  RidgeButton(
                    label: 'Apply & search',
                    onPressed: () => search(),
                  ),
                ],
              ),
            ),
          if (!searched) ...[
            const SizedBox(height: 32),
            Icon(PhosphorIconsDuotone.books, size: 54, color: c.kelp),
            const SizedBox(height: 18),
            Text(
              'Follow your curiosity.',
              style: RidgeType.display(28),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Search UCT’s catalogue for books, journal articles, research and more. Open a result for its details and available reading links.',
              style: TextStyle(color: c.ink2, height: 1.6),
              textAlign: TextAlign.center,
            ),
          ],
          if (searched && !busy && error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                '$total results',
                style: RidgeType.mono(color: c.ink2),
              ),
            ),
          ...results.map(book),
          if (searched && !busy && results.isEmpty && error == null)
            const RidgeEmpty(
              title: 'No matching resources.',
              message: 'Try another title, author or collection.',
            ),
          if (results.length < total && results.isNotEmpty)
            RidgeButton(
              label: 'Load more results',
              variant: RidgeButtonStyle.tonal,
              onPressed: busy ? null : () => search(append: true),
            ),
        ],
        if (section == 'Saved') ...[
          Text('Saved on this device', style: TextStyle(color: c.ink2)),
          const SizedBox(height: 16),
          if (saved.isEmpty)
            const RidgeEmpty(
              title: 'Build your reading list.',
              message: 'Save catalogue records to find them here.',
            ),
          ...saved.values.map((r) => book(LibraryRecord.fromJson(object(r)))),
        ],
        if (section == 'History') ...[
          if (history.isEmpty)
            const RidgeEmpty(
              title: 'Start exploring.',
              message: 'Your catalogue searches will appear here.',
            ),
          RidgeGroup(
            children: history
                .map(
                  (term) => RidgeRow(
                    title: term,
                    icon: PhosphorIconsRegular.clockCounterClockwise,
                    color: c.kelp,
                    onTap: () {
                      query.text = term;
                      choose('Search');
                      search();
                    },
                  ),
                )
                .toList(),
          ),
          if (history.isNotEmpty)
            TextButton(
              onPressed: () async {
                await widget.store.preferences.remove('libraryHistory');
                if (mounted) setState(() {});
              },
              child: const Text('Clear search history'),
            ),
        ],
        if (libraryAccountSections.containsKey(section)) ...[
          if (section == 'Loans')
            RidgeSegment(
              value: historic,
              values: const {false: 'Current loans', true: 'Loan history'},
              onChanged: (v) {
                setState(() => historic = v);
                loadAccount();
              },
            ),
          if (section == 'Loans' &&
              !historic &&
              accountRows.any((r) => r['renew'] == 'Y'))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: RidgeButton(
                label: 'Renew all eligible loans',
                variant: RidgeButtonStyle.tonal,
                onPressed: busy ? null : renewAll,
              ),
            ),
          if (!widget.store.studentPortal.authenticated)
            RidgeButton(
              label: 'Sign in with UCT',
              onPressed: () async {
                await ridgePush(
                  context,
                  StudentLoginPage(portal: widget.store.studentPortal),
                );
                if (mounted) loadAccount();
              },
            ),
          if (!busy && error == null && accountRows.isEmpty)
            RidgeEmpty(
              title: section == 'Loans'
                  ? 'No ${historic ? 'previous' : 'current'} loans.'
                  : section == 'Requests'
                  ? 'No current requests.'
                  : section == 'Notices'
                  ? 'No library notices.'
                  : 'No charges returned.',
              message: 'This is the library’s current account response.',
            ),
          for (final row in accountRows)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: RidgeCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      libraryText(row['title']).isEmpty
                          ? section
                          : libraryText(row['title']),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final key in [
                      'author',
                      'library',
                      'location',
                      'duedate',
                      'duehour',
                      'loandate',
                      'requeststatus',
                      'holdstatus',
                      'expirydate',
                      'description',
                      'text',
                      'mainlocationname',
                      'finesum',
                      'currency',
                      'finestatus',
                    ])
                      if (libraryText(row[key]).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(
                            '${labels[key] ?? key}: ${libraryText(row[key])}',
                            style: TextStyle(color: c.ink2, fontSize: 13),
                          ),
                        ),
                    if (section == 'Loans' && !historic && row['renew'] == 'Y')
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                setState(() => busy = true);
                                try {
                                  final value = await client.renew(
                                    libraryText(row['id']),
                                  );
                                  final status = records(
                                    object(value['loans'])['loan'],
                                  ).firstOrNull;
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          status?['renewed'] == 'Y'
                                              ? 'Loan renewed.'
                                              : libraryText(
                                                  status?['renewmessage'],
                                                ).isNotEmpty
                                              ? libraryText(
                                                  status?['renewmessage'],
                                                )
                                              : 'The library did not approve this renewal.',
                                        ),
                                      ),
                                    );
                                    await loadAccount();
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    setState(
                                      () => error = e is PortalException
                                          ? e.message
                                          : 'Renewal failed.',
                                    );
                                  }
                                } finally {
                                  if (mounted) setState(() => busy = false);
                                }
                              },
                        icon: const Icon(Icons.autorenew, size: 18),
                        label: const Text('Renew loan'),
                      ),
                    if (section == 'Requests' && row['cancel'] == 'Y')
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => cancelLibraryRequest(row),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Cancel request'),
                      ),
                  ],
                ),
              ),
            ),
          if (more)
            RidgeButton(
              label: 'Load more',
              onPressed: busy ? null : () => loadAccount(append: true),
            ),
        ],
        if (busy)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: RidgeLoader()),
          ),
        if (error != null)
          RidgeNote(
            error!,
            action: 'Retry',
            onAction: () => section == 'Search' ? search() : loadAccount(),
          ),
      ],
    );
  }

  Widget picker(
    String label,
    String value,
    Map<String, String> values,
    ValueChanged<String> change,
  ) => RidgeSelect<String>(
    label: label,
    value: values.containsKey(value) ? value : values.keys.firstOrNull,
    options: [
      for (final entry in values.entries) RidgeOption(entry.key, entry.value),
    ],
    onChanged: change,
  );

  Widget book(LibraryRecord r) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: RidgeEntrance(
      child: RidgeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.type.toUpperCase(),
                    style: RidgeType.mono(size: 10, color: context.rc.kelp),
                  ),
                ),
                IconButton(
                  tooltip: saved.containsKey(r.id)
                      ? 'Remove saved resource'
                      : 'Save resource',
                  onPressed: () => toggle(r),
                  icon: Icon(
                    saved.containsKey(r.id)
                        ? PhosphorIconsFill.bookmarkSimple
                        : PhosphorIconsRegular.bookmarkSimple,
                    size: 20,
                  ),
                ),
              ],
            ),
            RidgePress(
              onTap: () => ridgePush(
                context,
                LibraryRecordPage(
                  record: r,
                  store: widget.store,
                  onSave: () => toggle(r),
                  saved: saved.containsKey(r.id),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    r.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (r.author.isNotEmpty)
                    Text(r.author, style: TextStyle(color: context.rc.ink2)),
                  const SizedBox(height: 8),
                  Text(
                    [
                      r.date,
                      r.publisher,
                    ].where((s) => s.isNotEmpty).join(' · '),
                    style: TextStyle(fontSize: 12, color: context.rc.ink3),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'View details →',
                    style: TextStyle(color: context.rc.atlantic, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const labels = {
  'duedate': 'Due',
  'duehour': 'Time',
  'loandate': 'Borrowed',
  'requeststatus': 'Status',
  'holdstatus': 'Status',
  'expirydate': 'Expires',
  'finesum': 'Amount',
  'finestatus': 'Status',
};

List<Map<String, dynamic>> accountItems(
  Map<String, dynamic> data,
  String area,
) {
  // Primo returns an empty object for an account section with no records.
  if (data.isEmpty) return [];
  if (area == 'blocks_messages') {
    final group = object(data['blocksmessages']);
    if (!data.containsKey('blocksmessages')) {
      throw const PortalException(
        'The library did not return account notices.',
      );
    }
    return [
      ...records(group['blockmessage']),
      if (libraryText(group['globalblocks']).isNotEmpty)
        {'text': libraryText(group['globalblocks'])},
    ];
  }

  final group = object(data[area]);
  final value =
      group[{'loans': 'loan', 'fines': 'fine', 'requests': 'request'}[area]];
  if (value is Map) return [object(value)];
  if (value is List) return records(value);
  // Primo groups some request types in separate arrays.
  if (area == 'requests') {
    final output = <Map<String, dynamic>>[];
    void visit(Object? node) {
      if (node is Map) {
        if (node.containsKey('requestid')) {
          output.add(object(node));
          return;
        }
        for (final child in node.values) {
          visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          visit(child);
        }
      }
    }

    visit(data);
    return output;
  }
  if (data.containsKey(area)) return [];

  throw const PortalException(
    'The library returned an unrecognised account response.',
  );
}
