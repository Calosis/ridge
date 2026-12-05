import 'package:material_ui/material_ui.dart';

import '../../api/portal/student_portal.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/results_summary.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';
import '../../ui/ridge_skeleton.dart';
import 'alert_detail_page.dart';
import 'student_login_page.dart';

export 'alert_detail_page.dart';

enum StudentArea { alerts, results, fees, timetable }

extension StudentAreaLabel on StudentArea {
  String get label => switch (this) {
    StudentArea.alerts => 'Alerts',
    StudentArea.results => 'Course results',
    StudentArea.fees => 'Fee account',
    StudentArea.timetable => 'Timetable',
  };

  IconData get icon => switch (this) {
    StudentArea.alerts => Icons.notifications_outlined,
    StudentArea.results => Icons.school_outlined,
    StudentArea.fees => Icons.account_balance_wallet_outlined,
    StudentArea.timetable => Icons.calendar_month_outlined,
  };
}

class StudentServicePage extends StatefulWidget {
  const StudentServicePage({
    super.key,
    required this.portal,
    required this.area,
  });

  final StudentPortal portal;
  final StudentArea area;

  @override
  State<StudentServicePage> createState() => _StudentServicePageState();
}

class _StudentServicePageState extends State<StudentServicePage> {
  bool loading = false;
  String? error;
  Object? data;
  List<AcademicTerm> terms = [];
  String? termCode;
  int _request = 0;
  late int _generation = widget.portal.generation;
  late DateTime week = _thisWeek();

  DateTime _thisWeek() {
    final now = uctTime(DateTime.now());
    return DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
  }

  @override
  void initState() {
    super.initState();
    widget.portal.addListener(sessionChanged);
    if (widget.portal.authenticated) {
      load();
    } else {
      widget.portal.restore().then((ok) {
        if (mounted && ok && !loading) load();
      });
    }
  }

  void sessionChanged() {
    if (_generation == widget.portal.generation) return;

    _generation = widget.portal.generation;
    _request++;
    setState(() {
      data = null;
      terms = [];
      termCode = null;
      error = null;
      loading = false;
    });
    if (widget.portal.authenticated) load();
  }

  @override
  void dispose() {
    widget.portal.removeListener(sessionChanged);
    super.dispose();
  }

  Future<void> load({bool gradesOnly = false}) async {
    if (!widget.portal.authenticated) return;

    final request = ++_request;
    final generation = widget.portal.generation;
    setState(() {
      loading = true;
      error = null;
      data = null;
    });
    try {
      Object result;
      switch (widget.area) {
        case StudentArea.alerts:
          result = await widget.portal.alerts();
        case StudentArea.fees:
          result = parseFees(await widget.portal.fees());
        case StudentArea.timetable:
          result = await widget.portal.timetable(
            week.subtract(const Duration(hours: 2)),
            week
                .add(const Duration(days: 7))
                .subtract(const Duration(hours: 2, seconds: 1)),
          );
        case StudentArea.results:
          if (!gradesOnly) {
            final response = await widget.portal.terms();
            if (!mounted ||
                request != _request ||
                generation != widget.portal.generation) {
              return;
            }
            terms = objectList(
              response['terms'],
              'academic terms',
            ).map(AcademicTerm.fromJson).toList();
            if (termCode == null || !terms.any((t) => t.code == termCode)) {
              termCode = terms.isEmpty ? null : terms.last.code;
            }
          }
          if (termCode == null) {
            result = <CourseResult>[];
          } else {
            final response = await widget.portal.grades(termCode!);
            result = objectList(response['grades'], 'course results')
                .map(CourseResult.fromJson)
                .where((g) => g.termCode == termCode)
                .toList();
          }
      }
      if (mounted &&
          request == _request &&
          generation == widget.portal.generation) {
        setState(() => data = result);
      }
    } on PortalException catch (e) {
      if (mounted && request == _request) setState(() => error = e.message);
    } catch (_) {
      if (mounted && request == _request) {
        setState(
          () => error = 'Could not load this UCT service. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted && request == _request) setState(() => loading = false);
    }
  }

  Future<void> login() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StudentLoginPage(portal: widget.portal),
      ),
    );
    if (mounted && widget.portal.authenticated && data == null && !loading) {
      load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.area.label),
      actions: [
        IconButton(
          tooltip: 'Refresh ${widget.area.label.toLowerCase()}',
          onPressed: loading || !widget.portal.authenticated
              ? null
              : () => load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: PageBody(
      children: [
        Text(
          widget.area.label,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'Connected to UCT • Personal information is not saved offline.',
        ),
        const SizedBox(height: 20),
        if (!widget.portal.authenticated) ...[
          const Notice(
            'Sign in with your UCT Microsoft account to access this service.',
          ),
          FilledButton.icon(
            onPressed: login,
            icon: const Icon(Icons.login),
            label: const Text('Sign in with UCT'),
          ),
        ] else ...[
          if (widget.area == StudentArea.timetable) _weekPicker(),
          if (widget.area == StudentArea.results && terms.isNotEmpty) ...[
            RidgeSelect<String>(
              label: 'Academic term',
              icon: Icons.calendar_today_outlined,
              value: termCode,
              options: [
                for (final term in terms)
                  RidgeOption(term.code, term.description),
              ],
              onChanged: loading
                  ? null
                  : (value) {
                      setState(() => termCode = value);
                      load(gradesOnly: true);
                    },
            ),
            const SizedBox(height: 18),
          ],
          if (loading) const RidgeLoadingCards(count: 3),
          if (error != null) ...[
            Notice(error!, icon: Icons.cloud_off_outlined),
            OutlinedButton.icon(
              onPressed: () => load(),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
          if (!loading && error == null && data != null) ...content(),
        ],
      ],
    ),
  );

  List<Widget> content() => switch (widget.area) {
    StudentArea.alerts => alertContent(data! as List<CampusAlert>),
    StudentArea.results => resultsContent(data! as List<CourseResult>),
    StudentArea.fees => feesContent(data! as List<FeeBalance>),
    StudentArea.timetable => timetableContent(data! as CalendarFeed),
  };

  List<Widget> alertContent(List<CampusAlert> alerts) => [
    SectionTitle(
      '${alerts.where((a) => !a.read).length} unread · ${alerts.length} total',
    ),
    if (alerts.isEmpty)
      const EmptyState(
        title: 'You’re all caught up',
        message: 'UCT has not returned any alerts for this account.',
        icon: Icons.notifications_none,
      ),
    ...alerts.map(
      (alert) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 12,
          ),
          leading: Icon(
            alert.read
                ? Icons.mark_email_read_outlined
                : Icons.mark_email_unread_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            alert.title.isEmpty ? 'UCT alert' : alert.title,
            style: TextStyle(
              fontWeight: alert.read ? FontWeight.w500 : FontWeight.w800,
            ),
          ),
          subtitle: Text(
            alert.date == null
                ? 'Date unavailable'
                : '${shortDate(uctTime(alert.date!))} · ${hhmm(alert.date!)} SAST',
          ),
          trailing: RidgeActionMenu<String>(
            label: 'Alert actions',
            onSelected: (action) =>
                action == 'delete' ? deleteAlert(alert) : readAlert(alert),
            options: [
              if (!alert.read)
                const RidgeOption(
                  'read',
                  'Mark as read',
                  icon: Icons.mark_email_read_outlined,
                ),
              const RidgeOption(
                'delete',
                'Delete alert',
                icon: Icons.delete_outline_rounded,
                destructive: true,
              ),
            ],
          ),
          onTap: () async {
            await Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    AlertDetailPage(alert: alert, portal: widget.portal),
              ),
            );
            if (mounted && widget.portal.authenticated) load();
          },
        ),
      ),
    ),
  ];

  Future<void> readAlert(CampusAlert alert) async {
    try {
      await widget.portal.markAlertRead(alert.code);
      if (mounted) load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update this alert. Please retry.'),
          ),
        );
      }
    }
  }

  Future<void> deleteAlert(CampusAlert alert) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this alert?'),
        content: const Text('This removes the alert from your UCT inbox.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await widget.portal.deleteAlert(alert.code);
      if (mounted) load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete this alert. Please retry.'),
          ),
        );
      }
    }
  }

  List<Widget> resultsContent(List<CourseResult> results) => [
    if (results.isEmpty)
      const RidgeEmpty(
        title: 'Not released yet',
        message:
            'Your course results will appear here when UCT publishes them.',
      ),
    ResultsSummary(results: results),
    if (results.isNotEmpty)
      RidgeGroup(
        children: results
            .map(
              (result) => Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GradeRing(result: result),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            result.title.isEmpty
                                ? 'Course result'
                                : result.title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            result.code,
                            style: RidgeType.mono(color: context.rc.ink2),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            result.finalGrade.isEmpty
                                ? 'Not released yet'
                                : 'Final grade: ${result.finalGrade}',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.rc.ink2,
                            ),
                          ),
                          if (result.midtermGrade.isNotEmpty)
                            Text(
                              'Midterm grade: ${result.midtermGrade}',
                              style: TextStyle(color: context.rc.ink2),
                            ),
                          if (result.details.isNotEmpty)
                            Text(
                              result.details,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.rc.ink2,
                              ),
                            ),
                          if (Uri.tryParse(result.link)?.scheme == 'https')
                            TextButton(
                              onPressed: () => openLink(context, result.link),
                              child: const Text('More information ↗'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    if (results.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
        child: Text(
          'Provisional until the faculty publishes final results. The average shown is unweighted; official academic standing is determined by UCT.',
          style: TextStyle(fontSize: 12.5, color: context.rc.ink2, height: 1.5),
        ),
      ),
  ];

  List<Widget> feesContent(List<FeeBalance> balances) => [
    const Notice(
      'Amounts below are returned directly by UCT. A missing record is not a zero balance.',
    ),
    if (balances.isEmpty)
      const EmptyState(
        title: 'No fee information returned',
        message: 'The UCT fee service did not return an account record. Refresh later or check the official student portal.',
        icon: Icons.account_balance_wallet_outlined,
      ),
    ...balances.map(
      (balance) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                balance.businessUnit.isEmpty
                    ? 'Student fee account'
                    : balance.businessUnit,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (balance.studentId.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Student ID: ${balance.studentId}'),
                ),
              const SizedBox(height: 24),
              const Text(
                'TERM BALANCE',
                style: TextStyle(letterSpacing: 1.5, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                balance.balance.isEmpty
                    ? 'Unavailable'
                    : 'R ${balance.balance}',
                style: Theme.of(context).textTheme.headlineLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    ),
  ];

  Widget _weekPicker() => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Previous week',
          onPressed: loading
              ? null
              : () {
                  setState(() => week = week.subtract(const Duration(days: 7)));
                  load();
                },
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            '${shortDate(week)} – ${shortDate(week.add(const Duration(days: 6)))}\nAfrica/Johannesburg (SAST)',
            textAlign: TextAlign.center,
          ),
        ),
        IconButton(
          tooltip: 'Next week',
          onPressed: loading
              ? null
              : () {
                  setState(() => week = week.add(const Duration(days: 7)));
                  load();
                },
          icon: const Icon(Icons.chevron_right),
        ),
        TextButton(
          onPressed: loading
              ? null
              : () {
                  setState(() => week = _thisWeek());
                  load();
                },
          child: const Text('Today'),
        ),
      ],
    ),
  );

  List<Widget> timetableContent(CalendarFeed feed) {
    final items = <Widget>[
      ...feed.errors.map((e) => Notice(e, icon: Icons.warning_amber_rounded)),
    ];
    if (feed.events.isEmpty && feed.errors.isEmpty) {
      items.add(
        const EmptyState(
          title: 'No events this week',
          message: 'UCT has not returned any timetable events for the selected week.',
          icon: Icons.event_available_outlined,
        ),
      );
    }
    String? previousDay;
    for (final event in feed.events) {
      final day = event.start == null
          ? 'Date unavailable'
          : shortDate(uctTime(event.start!));
      if (day != previousDay) {
        items.add(SectionTitle(day));
        previousDay = day;
      }
      items.add(
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 12,
            ),
            leading: const Icon(Icons.event_note_outlined),
            title: Text(
              event.title.isEmpty ? 'Timetable event' : event.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                [
                  event.allDay
                      ? 'All day'
                      : event.start == null
                      ? 'Time unavailable'
                      : '${hhmm(event.start!)}${event.end == null ? '' : ' – ${hhmm(event.end!)}'}',
                  if (event.location.isNotEmpty) event.location,
                  if (event.courseCode.isNotEmpty) event.courseCode,
                  event.calendar,
                ].join('\n'),
              ),
            ),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (c) => SafeArea(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          event.title,
                          style: Theme.of(c).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 18),
                        ...[
                              event.subtitle,
                              event.details,
                              event.location,
                              event.teacher,
                              event.calendar,
                            ]
                            .where((s) => s.isNotEmpty)
                            .map(
                              (s) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(s),
                              ),
                            ),
                        if (Uri.tryParse(event.meeting)?.scheme == 'https')
                          FilledButton.icon(
                            onPressed: () => openLink(c, event.meeting),
                            icon: const Icon(Icons.videocam_outlined),
                            label: const Text('Join meeting'),
                          ),
                        if (Uri.tryParse(event.locationUrl)?.scheme == 'https')
                          OutlinedButton.icon(
                            onPressed: () => openLink(c, event.locationUrl),
                            icon: const Icon(Icons.map_outlined),
                            label: const Text('Open location'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return items;
  }
}
