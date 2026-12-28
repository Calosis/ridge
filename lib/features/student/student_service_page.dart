import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../core/campus_clock.dart';
import '../../data/freshness.dart';
import '../../data/portal/student_models.dart';
import '../../data/schedule/student_timetable.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_skeleton.dart';
import 'fees_view.dart';
import 'results_view.dart';
import 'service_states.dart';
import 'student_login_page.dart';
import 'timetable_view.dart';

enum StudentArea { results, fees, timetable }

extension StudentAreaLabel on StudentArea {
  String get label => switch (this) {
    StudentArea.results => 'Course results',
    StudentArea.fees => 'Fee account',
    StudentArea.timetable => 'Timetable',
  };

  IconData get icon => switch (this) {
    StudentArea.results => PhosphorIconsDuotone.certificate,
    StudentArea.fees => PhosphorIconsDuotone.receipt,
    StudentArea.timetable => PhosphorIconsDuotone.calendarDots,
  };

  /// Completes "sign in to see …" and "could not load …".
  String get _subject => switch (this) {
    StudentArea.results => 'your course results',
    StudentArea.fees => 'your fee account',
    StudentArea.timetable => 'your timetable',
  };

  /// What signing in gives here.
  String get _offer => switch (this) {
    StudentArea.results => 'Your results from every year',
    StudentArea.fees => 'What you owe on your fees',
    StudentArea.timetable => 'Your week at UCT',
  };

  DeskScene get _scene => switch (this) {
    StudentArea.results => DeskScene.results,
    StudentArea.fees => DeskScene.fees,
    StudentArea.timetable => DeskScene.timetable,
  };

  List<RidgeBenefit> get _gives => switch (this) {
    StudentArea.results => const [
      RidgeBenefit(
        PhosphorIconsDuotone.certificate,
        'New ones as UCT releases them',
        RidgeHue.disa,
      ),
      RidgeBenefit(
        PhosphorIconsDuotone.chartBar,
        'Your average, worked out for you',
        RidgeHue.atlantic,
      ),
      RidgeBenefit(
        PhosphorIconsDuotone.hourglassMedium,
        'Which ones are still to come',
        RidgeHue.erica,
      ),
    ],
    StudentArea.fees => const [
      RidgeBenefit(
        PhosphorIconsDuotone.receipt,
        'How much is on your account',
        RidgeHue.fynbos,
      ),
      RidgeBenefit(
        PhosphorIconsDuotone.hash,
        'How to pay, and with which reference',
        RidgeHue.atlantic,
      ),
    ],
    StudentArea.timetable => const [
      RidgeBenefit(
        PhosphorIconsDuotone.calendarDots,
        'Your classes, week by week',
        RidgeHue.atlantic,
      ),
      RidgeBenefit(
        PhosphorIconsDuotone.mapPin,
        'Where each one is',
        RidgeHue.disa,
      ),
      RidgeBenefit(
        PhosphorIconsDuotone.videoCamera,
        'Links to online classes',
        RidgeHue.erica,
      ),
    ],
  };
}

class StudentServicePage extends StatefulWidget {
  const StudentServicePage({
    super.key,
    required this.portal,
    required this.area,
    this.classes,
    this.onPay,
  }) : assert(area != StudentArea.fees || onPay != null);

  final StudentPortal portal;
  final StudentArea area;

  /// Adds the venues that the student wrote down to the timetable.
  final StudentTimetable? classes;

  /// Opens the guide to paying. Fees need it.
  final VoidCallback? onPay;

  @override
  State<StudentServicePage> createState() => _StudentServicePageState();
}

class _StudentServicePageState extends State<StudentServicePage> {
  bool loading = false;
  Object? error;
  Object? data;
  DateTime? loadedAt;
  List<AcademicTerm> terms = [];
  String? termCode;

  /// Years already read during this visit, so going back to one is instant.
  final _grades = <String, List<CourseResult>>{};

  int _request = 0;

  /// Read in initState. A lazy first read would happen after the session
  /// changed, and miss that it did.
  late int _generation;
  late DateTime week = _thisWeek();

  /// Asking UCT whether the last session still holds.
  bool _asking = false;

  DateTime _thisWeek() => weekOf(uctTime(DateTime.now()));

  @override
  void initState() {
    super.initState();
    _generation = widget.portal.generation;
    widget.portal.addListener(sessionChanged);
    if (widget.portal.authenticated) {
      load();
    } else {
      _ask();
    }
  }

  Future<void> _ask() async {
    setState(() => _asking = true);
    final ok = await widget.portal.restore();
    if (!mounted) return;

    setState(() => _asking = false);
    if (ok && !loading && data == null) unawaited(load());
  }

  /// Only a new generation takes records off the screen: UCT ended the session,
  /// or the account changed. No signal does neither.
  void sessionChanged() {
    if (_generation == widget.portal.generation) {
      // "UCT did not answer" may have turned into "ended".
      setState(() {});
      return;
    }

    _generation = widget.portal.generation;
    _request++;
    _grades.clear();
    setState(() {
      data = null;
      loadedAt = null;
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

  /// Keeps what is on screen while [refresh] runs. A failed refresh leaves it
  /// there and says so.
  Future<void> load({bool gradesOnly = false, bool refresh = false}) async {
    if (!widget.portal.authenticated) return;

    final request = ++_request;
    final generation = widget.portal.generation;
    setState(() {
      loading = true;
      error = null;
      if (!refresh) data = null;
    });
    try {
      Object result;
      switch (widget.area) {
        case StudentArea.fees:
          result = parseFees(await widget.portal.fees());
        case StudentArea.timetable:
          final feed = await widget.portal.timetable(
            week.subtract(const Duration(hours: 2)),
            week
                .add(const Duration(days: 7))
                .subtract(const Duration(hours: 2, seconds: 1)),
          );
          result = widget.classes?.placedFeed(feed) ?? feed;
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
          final term = termCode;
          if (term == null) {
            result = <CourseResult>[];
          } else {
            final response = await widget.portal.grades(term);
            result = objectList(response['grades'], 'course results')
                .map(CourseResult.fromJson)
                .where((g) => g.termCode == term)
                .toList();
          }
      }
      if (mounted &&
          request == _request &&
          generation == widget.portal.generation) {
        if (result is List<CourseResult> && termCode != null) {
          if (!gradesOnly) _grades.clear();
          _grades[termCode!] = result;
        }
        setState(() {
          data = result;
          loadedAt = DateTime.now();
        });
      }
    } catch (e) {
      if (mounted && request == _request) {
        setState(() => error = e);
        if (refresh && data != null) {
          showRidgeTrouble(context, e, onRetry: () => load(refresh: true));
        }
      }
    } finally {
      if (mounted && request == _request) setState(() => loading = false);
    }
  }

  void chooseTerm(String code) {
    if (code == termCode) return;
    final known = _grades[code];
    if (known == null) {
      setState(() => termCode = code);
      load(gradesOnly: true);
      return;
    }
    // Any request still running belongs to the year that was left.
    _request++;
    setState(() {
      termCode = code;
      data = known;
      loading = false;
      error = null;
    });
  }

  Future<void> login() async {
    await ridgePush<bool>(context, StudentLoginPage(portal: widget.portal));
    if (mounted && widget.portal.authenticated && data == null && !loading) {
      unawaited(load());
    }
  }

  /// Years stand beside the chosen one where three columns fit.
  bool get _besideYears =>
      widget.area == StudentArea.results &&
      context.window.expanded &&
      !context.window.short &&
      (loading || terms.isNotEmpty);

  double get _width => switch ((widget.area, data)) {
    (StudentArea.fees, final List<FeeBalance> balances) => feesWidth(balances),
    _ => RidgeSpace.maxWide,
  };

  @override
  Widget build(BuildContext context) {
    final signedIn = widget.portal.authenticated;
    final content = data;
    return RidgePage(
      title: widget.area.label,
      // Amathuba has marks too, and those are not the final ones.
      subtitle: widget.area == StudentArea.results && signedIn
          ? 'Your final course marks from PeopleSoft'
          : null,
      maxWidth: _width,
      actions: [
        if (signedIn)
          RidgeRoundButton(
            icon: PhosphorIconsRegular.arrowClockwise,
            label: 'Refresh ${widget.area.label.toLowerCase()}',
            onTap: loading ? null : () => load(refresh: data != null),
          ),
      ],
      onRefresh: signedIn ? () => load(refresh: data != null) : null,
      refreshing: loading && content != null,
      refreshLabel: 'Checking UCT',
      pinned: signedIn && !_besideYears ? _controls(content) : null,
      slivers: [
        if (!signedIn)
          _padded(context, [
            _asking ? _skeleton() : _signedOut(),
            if (!_asking) ..._anyway,
          ])
        else if (_besideYears)
          _padded(context, [_yearsBeside(context, content)])
        else if (content != null)
          ..._content(context, content)
        else if (error != null)
          _padded(context, [_failure(), ..._anyway])
        else
          _padded(context, [_skeleton()]),
      ],
    );
  }

  /// Why there is nothing to show. A phone without signal is not asked to sign
  /// in: UCT has not said that the session is over.
  Widget _signedOut() => switch (widget.portal.session) {
    StudentSession.active || StudentSession.unconfirmed => RidgeTrouble(
      Trouble.offline,
      what: widget.area._subject,
      onRetry: _ask,
    ),
    StudentSession.ended => RidgeSignIn(
      title: widget.area._offer,
      scene: widget.area._scene,
      ended: true,
      message: 'Sign in again to see ${widget.area._subject}.',
      onSignIn: login,
    ),
    StudentSession.visitor => RidgeSignIn(
      title: widget.area._offer,
      scene: widget.area._scene,
      gives: widget.area._gives,
      onSignIn: login,
    ),
  };

  /// What UCT publishes for everybody, also without the student's own record.
  List<Widget> get _anyway => [
    if (widget.area == StudentArea.fees) ...[
      const SizedBox(height: RidgeSpace.xl),
      FeesPaying(onOpen: widget.onPay!),
    ],
  ];

  Widget _failure() =>
      RidgeTrouble(error!, what: widget.area._subject, onRetry: load);

  Widget _padded(BuildContext context, List<Widget> children) => SliverPadding(
    padding: ridgeGutters(context, max: _width).copyWith(top: RidgeSpace.s),
    sliver: SliverList.list(children: ridgeCascade(children)),
  );

  Widget _yearsBeside(BuildContext context, Object? content) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: RidgeSpace.xl,
    children: [
      SizedBox(
        width:
            172 *
            (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.5),
        child: YearList(years: _years, value: termCode, onChanged: chooseTerm),
      ),
      Expanded(
        child: content is List<CourseResult>
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Fresh(id: termCode, child: resultsContent(context, content)),
                  _updated,
                ],
              )
            : error != null
            ? _failure()
            : _skeleton(),
      ),
    ],
  );

  /// UCT lists the oldest year first.
  Map<String, String> get _years => {
    for (final term in terms.reversed)
      term.code: term.description.isEmpty ? term.code : term.description,
  };

  Widget _skeleton() => switch (widget.area) {
    StudentArea.results => const ResultsSkeleton(),
    StudentArea.fees => Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: RidgeSpace.maxContent),
        child: const FeesSkeleton(),
      ),
    ),
    StudentArea.timetable => const DatedRowsSkeleton(),
  };

  Widget get _updated => Padding(
    padding: const EdgeInsets.only(top: RidgeSpace.l),
    child: RidgeUpdated(
      loadedAt,
      goodFor: GoodFor.days,
      loading: loading,
      onRetry: () => load(refresh: true),
    ),
  );

  Widget? _controls(Object? content) {
    switch (widget.area) {
      case StudentArea.timetable:
        return WeekBar(
          week: week,
          current: _thisWeek(),
          onChanged: loading
              ? null
              : (value) {
                  setState(() => week = value);
                  load();
                },
        );
      case StudentArea.results:
        if (terms.isEmpty) {
          return loading
              ? const RidgeSkeleton(
                  child: Row(
                    spacing: RidgeSpace.s,
                    children: [
                      SkeletonBlock(width: 72, height: 40, radius: 20),
                      SkeletonBlock(width: 72, height: 40, radius: 20),
                      SkeletonBlock(width: 72, height: 40, radius: 20),
                    ],
                  ),
                )
              : null;
        }
        return RidgeChipBar<String>(
          value: termCode,
          values: _years,
          onChanged: chooseTerm,
        );
      case StudentArea.fees:
        return null;
    }
  }

  List<Widget> _content(BuildContext context, Object content) {
    switch (widget.area) {
      case StudentArea.results:
        return [
          _padded(context, [
            _Fresh(
              id: termCode,
              child: resultsContent(context, content as List<CourseResult>),
            ),
            _updated,
          ]),
        ];
      case StudentArea.fees:
        return feesSlivers(
          context,
          content as List<FeeBalance>,
          checked: 'Today, ${hhmm(loadedAt ?? DateTime.now())}',
          onPay: widget.onPay!,
        );
      case StudentArea.timetable:
        return [
          _padded(context, [
            ...timetableContent(
              context,
              content as CalendarFeed,
              ClockScope.now(context),
              onRetry: () => load(refresh: true),
            ),
            _updated,
          ]),
        ];
    }
  }
}

/// Fades to the next year in place when another one is chosen.
class _Fresh extends StatelessWidget {
  const _Fresh({required this.id, required this.child});

  final Object? id;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.reduceMotion ? Duration.zero : RidgeMotion.standard,
    switchInCurve: RidgeMotion.curve,
    switchOutCurve: const Threshold(1),
    layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
    child: KeyedSubtree(key: ValueKey(id), child: child),
  );
}
