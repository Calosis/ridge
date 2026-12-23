import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/library/library_client.dart';
import '../../api/portal/student_portal.dart';
import '../../data/content_json.dart';
import 'library_details.dart';

/// One part of the library account, with its own loading and failure state.
class LibrarySection {
  LibrarySection(this.key);

  /// The Primo service that supplies it.
  final String key;
  List<Map<String, dynamic>> rows = const [];
  bool loading = false;
  bool loaded = false;
  bool more = false;

  /// What the last load threw.
  Object? trouble;

  /// The student changed something, and the list that would show it did not
  /// load.
  bool unsure = false;

  /// Has something to say for itself. A list that is there and did not get
  /// newer has not.
  bool get missing => trouble != null && (!loaded || unsure);

  /// What a page says about [trouble].
  String? get words => switch (trouble) {
    null => null,
    MailConnectionRequired() || LibraryConnectionRequired() =>
      'Your library account didn’t open. Search still works.',
    final trouble => troubleWords(trouble, who: 'the library'),
  };

  /// When the library last answered.
  DateTime? at;
  int _offset = 1;
  int _revision = 0;

  /// The newest load: whether the library answered it.
  Future<bool>? _latest;

  /// Drops what is under way and keeps what is on screen.
  void _stop() {
    _revision++;
    _latest = null;
    loading = false;
    trouble = null;
  }

  void _clear() {
    _stop();
    rows = const [];
    loaded = more = false;
    at = null;
    _offset = 1;
  }

  Map<String, dynamic>? _row(String field, String id) =>
      rows.where((row) => libraryText(row[field]) == id).firstOrNull;
}

/// What became of a renewal or a cancellation.
enum LibraryAnswer {
  done,

  /// Renewing everything reached some of the loans.
  partly,
  refused,

  /// The library did not say, and its list does not tell either.
  unclear,
}

typedef LibraryOutcome = ({LibraryAnswer answer, String message});

/// The signed-in student's loans, requests, charges and notices. Nothing here
/// is written to the device.
class LibraryAccount extends ChangeNotifier {
  LibraryAccount(this.client)
    : _generation = client.portal.generation,
      _owner = client.portal.account {
    client.portal.addListener(_session);
  }

  final LibraryClient client;
  int _generation;

  /// Whose loans these are.
  String? _owner;
  bool _historyWanted = false;
  bool _disposed = false;

  final loans = LibrarySection('loans');
  final history = LibrarySection('loans');
  final requests = LibrarySection('requests');
  final charges = LibrarySection('fines');
  final notices = LibrarySection('blocks_messages');

  final _renewing = <String>{};
  final _cancelling = <String>{};
  final _refusals = <String, String>{};
  bool _renewingAll = false;

  bool get renewingAll => _renewingAll;

  /// Being renewed now, by itself or with all the others.
  bool renewing(Map<String, dynamic> loan) =>
      _renewingAll && canRenew(loan) ||
      _renewing.contains(libraryText(loan['id']));

  bool cancelling(Map<String, dynamic> request) =>
      _cancelling.contains(libraryText(request['requestid']));

  /// Why the library did not renew this loan when it was last asked to.
  String? refusal(Map<String, dynamic> loan) =>
      _refusals[libraryText(loan['id'])];

  static bool canRenew(Map<String, dynamic> loan) =>
      loan['renew'] == 'Y' && libraryText(loan['id']).isNotEmpty;

  static bool canCancel(Map<String, dynamic> request) =>
      request['cancel'] == 'Y' && libraryText(request['requestid']).isNotEmpty;

  /// Whether several loans may be renewed at once, and nothing is in the way.
  bool get canRenewAll =>
      !_renewingAll &&
      _renewing.isEmpty &&
      signedIn &&
      !loans.loading &&
      loans.rows.where(canRenew).length > 1;

  bool get signedIn => client.portal.authenticated;

  /// UCT was asked who is signed in and did not answer.
  bool get offline => client.portal.offline && !_asking;
  bool _asking = false;

  List<LibrarySection> get _overview => [loans, requests, charges, notices];

  /// What went wrong with the first part that did not load.
  Object? get trouble =>
      [for (final section in _overview) ?section.trouble].firstOrNull;

  void _session() {
    final portal = client.portal;
    if (_disposed || _generation == portal.generation) return;
    _generation = portal.generation;
    // Only UCT ending the sign-in, or somebody else, takes the loans away. No
    // answer from UCT does neither.
    final same = _known(portal.session) && portal.account == _owner;
    _owner = portal.account;
    for (final section in [..._overview, history]) {
      same ? section._stop() : section._clear();
    }
    _renewing.clear();
    _cancelling.clear();
    _refusals.clear();
    _renewingAll = false;
    notifyListeners();
    if (signedIn) {
      unawaited(load());
      if (_historyWanted) unawaited(loadSection(history));
    }
  }

  static bool _known(StudentSession session) =>
      session == StudentSession.active || session == StudentSession.unconfirmed;

  /// Asks UCT again who is signed in. The loans follow by themselves.
  Future<void> reconnect() async {
    if (_asking) return;
    _asking = true;
    notifyListeners();
    await client.portal.restore();
    _asking = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (!signedIn) return;
    _refusals.clear();
    await Future.wait([for (final section in _overview) loadSection(section)]);
  }

  /// Whether the library answered, so that the rows are what it holds now.
  Future<bool> loadSection(LibrarySection section, {bool append = false}) {
    if (identical(section, history)) _historyWanted = true;
    if (!signedIn) return Future.value(false);
    return section._latest = _load(section, append: append);
  }

  /// The library's sign-in runs out by itself, and asking again starts a new
  /// one. Only for reading: a change is never sent twice.
  Future<Map<String, dynamic>> _read(LibrarySection section, int offset) async {
    Future<Map<String, dynamic>> ask() => client.account(
      section.key,
      offset: offset,
      history: identical(section, history),
    );
    try {
      return await ask();
    } on LibraryConnectionRequired {
      if (_disposed || !signedIn) rethrow;
      return ask();
    }
  }

  /// With [again], as many pages as are on screen already.
  Future<bool> _load(
    LibrarySection section, {
    bool append = false,
    bool again = false,
  }) async {
    final current = ++section._revision;
    final end = again ? section._offset : 1;
    var offset = append ? section._offset : 1;
    var rows = append ? section.rows : const <Map<String, dynamic>>[];
    // A newer load of the section answers for this one.
    Future<bool> newer() async => await section._latest ?? false;
    section
      ..loading = true
      ..trouble = null;
    notifyListeners();
    try {
      bool more;
      do {
        final value = await _read(section, offset);
        if (_disposed) return false;
        if (current != section._revision) return await newer();
        rows = [...rows, ...accountItems(value, section.key)];
        offset += 20;
        more = libraryText(object(value[section.key])['showmore']) == 'Y';
      } while (more && offset < end);
      section
        ..rows = rows
        .._offset = offset
        ..more = more
        ..at = DateTime.now()
        ..unsure = false
        ..loaded = true;
    } catch (error) {
      // UCT turned down the pass it gives to the library, so the UCT sign-in
      // itself may have ended. Then the page asks for that instead.
      if (error is MailConnectionRequired && !_disposed) {
        await client.portal.restore();
      }
      if (_disposed) return false;
      if (current != section._revision) return await newer();
      section.trouble = error;
    }
    section.loading = false;
    notifyListeners();
    return section.trouble == null;
  }

  /// Null when there is nothing to tell: it is being renewed already, or it is
  /// no longer on the list.
  Future<LibraryOutcome?> renew(Map<String, dynamic> loan) async {
    final id = libraryText(loan['id']);
    if (_renewingAll || loans._row('id', id) == null || !_renewing.add(id)) {
      return null;
    }
    final before = _due(id);
    _refusals.remove(id);
    return _change(
      loans,
      send: () => client.renew(id),
      settle: () => _renewing.remove(id),
      judge: (reply, error, checked) {
        final rows = _loansIn(reply);
        final row =
            rows.where((row) => libraryText(row['id']) == id).firstOrNull ??
            rows.firstOrNull;
        if (row?['renewed'] == 'Y' || _extended(id, before)) {
          return (
            answer: LibraryAnswer.done,
            message: checked
                ? 'Loan renewed'
                : 'Loan renewed. The new due date didn’t load.',
          );
        }
        if (row != null) {
          _refuse(id, row);
          return (
            answer: LibraryAnswer.refused,
            message: 'The library didn’t renew this loan',
          );
        }
        final due = libraryDay(loans._row('id', id)?['duedate']);
        return _unanswered(
          error,
          checked: checked && due.isNotEmpty,
          nothing: 'the loan wasn’t renewed',
          unchanged: 'The loan is still due $due.',
          question: 'the loan was renewed',
        );
      },
    );
  }

  Future<LibraryOutcome?> renewAll() async {
    if (!canRenewAll) return null;
    _renewingAll = true;
    _refusals.clear();
    final before = {
      for (final loan in loans.rows.where(canRenew))
        libraryText(loan['id']): _due(libraryText(loan['id'])),
    };
    return _change(
      loans,
      send: client.renewAll,
      settle: () => _renewingAll = false,
      judge: (reply, error, checked) {
        final rows = _loansIn(reply);
        for (final row in rows) {
          if (row['renewed'] != 'Y') _refuse(libraryText(row['id']), row);
        }
        // Without an answer for each loan, the due dates tell.
        final asked = rows.isEmpty ? before.length : rows.length;
        final renewed = rows.isEmpty
            ? before.entries.where((e) => _extended(e.key, e.value)).length
            : rows.where((row) => row['renewed'] == 'Y').length;
        if (renewed == 0) {
          return rows.isEmpty
              ? _unanswered(
                  error,
                  checked: checked,
                  nothing: 'no loans were renewed',
                  unchanged: 'Your due dates haven’t changed.',
                  question: 'your loans were renewed',
                )
              : (
                  answer: LibraryAnswer.refused,
                  message: 'The library didn’t renew any of your loans',
                );
        }
        final count = renewed < asked
            ? '$renewed of $asked loans renewed'
            : asked == 2
            ? 'Both loans renewed'
            : 'All $asked loans renewed';
        return (
          answer: renewed < asked ? LibraryAnswer.partly : LibraryAnswer.done,
          message: checked ? count : '$count. The new due dates didn’t load.',
        );
      },
    );
  }

  /// Null when there is nothing to tell, as for [renew]. The list may have
  /// changed while the student was asked to confirm.
  Future<LibraryOutcome?> cancel(Map<String, dynamic> request) async {
    final id = libraryText(request['requestid']);
    final row = requests._row('requestid', id);
    if (row == null || !canCancel(row) || !_cancelling.add(id)) return null;
    return _change(
      requests,
      send: () => client.cancelRequest(id, libraryText(row['type'])),
      settle: () => _cancelling.remove(id),
      judge: (reply, error, checked) {
        if (checked && requests._row('requestid', id) == null) {
          return (answer: LibraryAnswer.done, message: 'Request cancelled');
        }
        if (reply == null) {
          return _unanswered(
            error,
            checked: checked,
            nothing: 'the request wasn’t cancelled',
            unchanged: 'The request is still on your list.',
            question: 'the request was cancelled',
          );
        }
        // An answer alone does not prove it. Being off the list does.
        return (
          answer: LibraryAnswer.unclear,
          message: checked
              ? 'The library still lists this request, so it may not be cancelled'
              : 'Cancellation sent. Your requests didn’t load, so it isn’t confirmed.',
        );
      },
    );
  }

  /// The library sent no usable answer. Tells apart a sign-in it turned away,
  /// where nothing was changed, from a question that only its list can settle.
  static LibraryOutcome _unanswered(
    Object? error, {
    required bool checked,
    required String nothing,
    required String unchanged,
    required String question,
  }) {
    if (_turnedAway(error)) {
      return (
        answer: LibraryAnswer.refused,
        message: 'Your library sign-in had ended, so $nothing. Try again.',
      );
    }
    if (!checked) {
      return (
        answer: LibraryAnswer.unclear,
        message: 'The library didn’t answer. Check whether $question.',
      );
    }
    return (
      answer: LibraryAnswer.refused,
      message: error is TimeoutException
          ? 'The library didn’t answer in time. $unchanged'
          : 'The library couldn’t do this. $unchanged',
    );
  }

  /// Refused before the library did anything.
  static bool _turnedAway(Object? error) =>
      error is LibraryConnectionRequired ||
      error is MailConnectionRequired ||
      error is PortalException && error.requiresLogin;

  static List<Map<String, dynamic>> _loansIn(Map<String, dynamic>? reply) =>
      switch (object(reply?['loans'])['loan']) {
        final Map row => [object(row)],
        final rows => records(rows),
      };

  void _refuse(String id, Map<String, dynamic> row) {
    final reason = libraryText(row['renewmessage']);
    _refusals[id] = ['Not renewed', if (reason.isNotEmpty) reason].join('. ');
  }

  DateTime? _due(String id) => switch (loans._row('id', id)) {
    final row? => LoanDue(row, DateTime(0)).at,
    null => null,
  };

  bool _extended(String id, DateTime? before) =>
      before != null && (_due(id)?.isAfter(before) ?? false);

  /// Sends one change, reads the list again and only then says what happened.
  Future<LibraryOutcome?> _change(
    LibrarySection section, {
    required Future<Map<String, dynamic>> Function() send,
    required VoidCallback settle,
    required LibraryOutcome Function(
      Map<String, dynamic>? reply,
      Object? error,
      bool checked,
    )
    judge,
  }) async {
    final generation = _generation, owner = _owner;
    notifyListeners();
    Map<String, dynamic>? reply;
    Object? failure;
    try {
      reply = await send();
    } catch (error) {
      failure = error;
    }
    if (_disposed) return null;
    var checked = false;
    if (generation == _generation) {
      checked = await (section._latest = _load(section, again: true));
      if (_disposed) return null;
      if (!checked) section.unsure = true;
    }
    if (generation != _generation) {
      // Nothing to tell whoever signed in since, or signed out by hand.
      final session = client.portal.session;
      if (session == StudentSession.visitor || client.portal.account != owner) {
        return null;
      }
      final ended = session == StudentSession.ended;
      return _turnedAway(failure)
          ? (
              answer: LibraryAnswer.refused,
              message: ended
                  ? 'Your UCT sign-in had ended, so nothing was changed'
                  : 'UCT didn’t confirm your sign-in, so nothing was changed',
            )
          : (
              answer: LibraryAnswer.unclear,
              message: ended
                  ? 'Your UCT sign-in ended before this was confirmed. Sign in again to check.'
                  : 'UCT stopped answering before this was confirmed.',
            );
    }
    settle();
    final outcome = judge(reply, failure, checked);
    notifyListeners();
    return outcome;
  }

  @override
  void dispose() {
    _disposed = true;
    client.portal.removeListener(_session);
    super.dispose();
  }
}

/// Catalogue records and searches the student kept, on this device only.
class LibraryReadingList extends ChangeNotifier {
  LibraryReadingList(this.preferences);

  final SharedPreferences preferences;
  static const _key = 'librarySaved';
  static const _searches = 'libraryHistory';

  String? _source;
  Map<String, dynamic> _values = const {};
  bool _disposed = false;

  Map<String, dynamic> get _saved {
    final source = preferences.getString(_key);
    if (source != _source) {
      _source = source;
      try {
        _values = source == null ? const {} : object(jsonDecode(source));
      } on FormatException {
        _values = const {};
      }
    }
    return _values;
  }

  List<LibraryRecord> get items => [
    for (final value in _saved.values) LibraryRecord.fromJson(object(value)),
  ];

  int get length => _saved.length;

  bool contains(LibraryRecord record) => _saved.containsKey(record.id);

  Future<void> toggle(LibraryRecord record) async {
    final values = {..._saved};
    if (values.remove(record.id) == null) values[record.id] = record.raw;
    await preferences.setString(_key, jsonEncode(values));
    _changed();
  }

  List<String> get searches => preferences.getStringList(_searches) ?? const [];

  Future<void> remember(String term) async {
    await preferences.setStringList(
      _searches,
      [term, ...searches.where((value) => value != term)].take(25).toList(),
    );
    _changed();
  }

  Future<void> forgetSearches() async {
    await preferences.remove(_searches);
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
