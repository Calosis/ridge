import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/portal/student_portal.dart';
import '../../api/transport/request_log.dart';
import '../amathuba/amathuba_exception.dart';
import 'card_photo.dart';
import 'card_sources.dart';
import 'student_numbers.dart';

export 'student_numbers.dart';

/// Why the student number is not on the card yet.
enum NumberGap {
  /// UCT is being asked now.
  looking,

  /// UCT did not answer.
  unreachable,

  /// UCT has not been reached since Ridge started.
  offline,

  /// The services that carry it are not connected to Ridge.
  notConnected,

  /// UCT answered, without a number that can be recognised.
  notSent,

  /// UCT ended the session.
  signedOut,
}

/// The phone did not save what the student entered. Nothing has changed.
class CardSaveException implements Exception {
  const CardSaveException();
}

/// The student's name, photo and two UCT numbers, for looking them up.
///
/// They stay on this phone, encrypted and apart for each account, and work
/// without a connection. Nothing here may go into search, notifications, logs
/// or home-screen widgets. Without a connection, or when UCT ends the session,
/// the card stays: it is still the same student. [signedOut] hides it and
/// removes what came from UCT.
class StudentCard extends ChangeNotifier {
  StudentCard(
    this.preferences,
    this.portal, {
    FlutterSecureStorage? storage,
    CardSources? sources,
    DateTime Function()? now,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _sources = sources ?? CardSources(portal),
       _now = now ?? DateTime.now {
    portal.addListener(_account);
    _account();
  }

  final SharedPreferences preferences;
  final StudentPortal portal;
  final FlutterSecureStorage _storage;
  final CardSources _sources;
  final DateTime Function() _now;

  static const _ownerKey = 'studentCard.owner';

  /// The numbers do not change, so they are asked for again only now and then.
  static const _goodFor = Duration(days: 90);

  String? _scope;

  /// Changes with the account. An answer from before that is thrown away.
  int _turn = 0;
  int get turn => _turn;

  _Document _document = const _Document();
  Uint8List? _photo;
  bool _loaded = false;
  bool _unreadable = false;
  bool _disposed = false;
  Future<void>? _opening;
  Future<void>? _checking;
  int? _checkingSession;
  Future<void> _writes = Future.value();
  NumberGap? _gap;

  /// Someone's card can be shown. False for a visitor and after signing out.
  bool get exists => _scope != null;

  /// What is saved has been read, or could not be.
  bool get loaded => _loaded;
  bool get checking => _checking != null;

  /// The name the student put on the card, or else the one UCT has.
  /// Null without a card, also while the session is still being closed.
  String? get name =>
      exists ? _document.ownName ?? _document.name ?? _portalName : null;
  String? get ownName => _document.ownName;
  String? get _portalName => switch (portal.displayName?.trim()) {
    final name? when portal.authenticated && name.isNotEmpty => name,
    _ => null,
  };

  /// The same for an account on every phone, and says nothing about it. Picks
  /// the colour of the card and its stretch of mountain.
  String get seed => _scope ?? '';

  /// The picture the student chose, as a square PNG.
  Uint8List? get photo => _photo;

  NumberFacts facts(StudentNumber number) =>
      _document.numbers[number] ?? const NumberFacts();

  /// What belongs on the card. Every student knows their student number, so its
  /// place is always there. UCT sends the PeopleSoft ID to some only, and its
  /// place comes with it.
  List<StudentNumber> get shown => [
    StudentNumber.student,
    if (!facts(StudentNumber.peopleSoft).isEmpty) StudentNumber.peopleSoft,
  ];

  /// Why there is no student number. Null when it is known, or when sources
  /// differ.
  NumberGap? get gap {
    if (!facts(StudentNumber.student).isEmpty) return null;
    if (!_loaded || checking) return NumberGap.looking;
    return switch (portal.session) {
      StudentSession.active => _gap ?? NumberGap.looking,
      StudentSession.unconfirmed =>
        portal.offline ? NumberGap.offline : NumberGap.looking,
      StudentSession.ended || StudentSession.visitor => NumberGap.signedOut,
    };
  }

  /// UCT answered the last time it was asked.
  bool get answered => _answered;
  bool _answered = true;

  // Accounts

  /// Accounts are told apart by a digest, never by a number of the student.
  static String _scopeOf(String account) =>
      sha256.convert(utf8.encode('ridge-card|$account')).toString();

  static String _key(String scope) => 'studentCard.v1.$scope';
  static String _photoKey(String scope) => 'studentCard.photo.v1.$scope';

  void _account() {
    if (_disposed) return;
    final account = portal.account;
    // Right after a start the portal has not read yet whose phone this is.
    if (account == null || account.isEmpty) {
      _use(preferences.getString(_ownerKey));
      _changed();
      return;
    }

    final scope = _scopeOf(account);
    final before = preferences.getString(_ownerKey);
    if (before != scope) {
      unawaited(preferences.setString(_ownerKey, scope));
      // Someone else signed in without the other one signing out.
      if (before != null) unawaited(_forgetUct(before).catchError((_) {}));
    }
    _use(scope);
    _changed();
  }

  void _use(String? scope) {
    if (_scope == scope) return;
    _scope = scope;
    _turn++;
    _document = const _Document();
    _photo = null;
    _loaded = false;
    _unreadable = false;
    _opening = null;
    _checking = null;
    _gap = null;
    if (hasListeners && scope != null) unawaited(open());
  }

  /// Hides the card at once, then removes from this phone what came from UCT.
  /// What the student added returns when they sign in again.
  Future<void> signedOut() async {
    final scope = _scope;
    _use(null);
    _changed();
    await preferences.remove(_ownerKey);
    if (scope != null) await _forgetUct(scope);
  }

  Future<void> _forgetUct(String scope) => _queue(() async {
    final document = await _read(scope).onError((_, _) => const _Document());
    final own = document.onlyOwn;
    if (own.isEmpty) {
      await _storage.delete(key: _key(scope));
    } else {
      await _storage.write(key: _key(scope), value: jsonEncode(own.toJson()));
    }
    await _readPhoto(scope).onError((_, _) => null);
  });

  /// What the student added, in words that follow "your". Without [account] it
  /// is about whoever's card is in use.
  Future<List<String>> find([String? account]) async {
    final scope = account == null ? _scope : _scopeOf(account);
    if (scope == null) return const [];
    await _writes;
    final document = await _read(scope);
    final photo = await _readPhoto(scope);
    return [
      if (document.numbers.values.any((facts) => facts.own != null))
        'typed-in student numbers',
      if (document.ownName != null) 'name on the student card',
      if (photo != null) 'student card photo',
    ];
  }

  /// Deletes the whole card of an account. Throws when the phone does not.
  Future<void> delete([String? account]) {
    final scope = account == null ? _scope : _scopeOf(account);
    if (scope == null) return Future.value();
    return _queue(() async {
      await _storage.delete(key: _key(scope));
      await _storage.delete(key: _photoKey(scope));
      if (scope != _scope) return;
      _turn++;
      _document = const _Document();
      _photo = null;
      _loaded = true;
      _unreadable = false;
      _checking = null;
      _changed();
    });
  }

  // What is saved

  /// Shows what is saved, then asks UCT for what is missing.
  Future<void> refresh({bool force = false}) async {
    await open();
    await check(force: force || requestLogging);
  }

  Future<void> open() =>
      _loaded ? Future.value() : _opening ??= _open(_scope, _turn);

  Future<void> _open(String? scope, int turn) async {
    if (scope == null) return;
    var document = const _Document();
    Uint8List? photo;
    var failed = false;
    try {
      await _writes;
      document = await _read(scope);
      photo = await _readPhoto(scope);
    } on Exception {
      failed = true;
    }
    if (_disposed || turn != _turn) return;
    _document = document;
    _photo = photo;
    _unreadable = failed;
    _loaded = true;
    _opening = null;
    _changed();
  }

  Future<_Document> _read(String scope) async {
    final text = await _storage.read(key: _key(scope));
    if (text == null) return const _Document();
    try {
      return _Document.fromJson(jsonDecode(text));
    } on FormatException {
      return const _Document();
    }
  }

  /// Only what the student chose. The first Ridge with a card also kept the
  /// picture from Amathuba, which often is a logo. It is deleted here.
  Future<Uint8List?> _readPhoto(String scope) async {
    final text = await _storage.read(key: _photoKey(scope));
    if (text == null) return null;
    try {
      if (jsonDecode(text) case {'own': true, 'image': final String image}) {
        return base64Decode(image);
      }
    } on FormatException {
      // Nothing that can be shown.
    }
    await _storage.delete(key: _photoKey(scope));
    return null;
  }

  Future<void> _queue(Future<void> Function() work) {
    final done = _writes.then((_) => work());
    _writes = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// Runs [edit] on the card and saves it.
  ///
  /// What came from UCT ([learnt]) shows even when the phone cannot save it.
  /// What the student enters is shown once it is saved.
  Future<void> _edit(
    _Document Function(_Document) edit, {
    bool learnt = false,
  }) {
    final scope = _scope, turn = _turn;
    if (scope == null) return Future.value();
    if (learnt) {
      _document = edit(_document);
      _changed();
    }
    return _queue(() async {
      if (turn != _turn) return;
      try {
        // A copy that could not be read may hold what the student entered.
        final base = _unreadable ? await _read(scope) : _document;
        final next = edit(base);
        if (turn != _turn) return;
        await _storage.write(
          key: _key(scope),
          value: jsonEncode(next.toJson()),
        );
        if (_disposed || turn != _turn) return;
        // Learning runs while this is written, so the change goes on top.
        _document = _unreadable ? next : edit(_document);
        _unreadable = false;
        _changed();
      } on Exception {
        if (!learnt) throw const CardSaveException();
      }
    });
  }

  // What the student adds

  /// Enters [number], or settles which of two it is. Null takes it back. All
  /// changes by the student throw a [CardSaveException] when not saved.
  Future<void> setNumber(StudentNumber kind, String? number) => _edit(
    (document) => document.withNumber(
      kind,
      (facts) =>
          facts.choose(number == null ? null : StudentNumber.tidy(number)),
    ),
  );

  Future<void> setName(String? name) {
    final text = name?.trim() ?? '';
    return _edit(
      (document) =>
          document.copyWith(ownName: () => text.isEmpty ? null : text),
    );
  }

  /// Keeps a small square of [picture]. Null removes the photo. Throws a
  /// [FormatException] when it is not a picture this phone can open.
  Future<void> setPhoto(Uint8List? picture) async {
    final turn = _turn;
    final square = picture == null ? null : await squarePhoto(picture);
    if (turn != _turn) return;
    try {
      await _savePhoto(square);
    } on Exception {
      throw const CardSaveException();
    }
  }

  Future<void> _savePhoto(Uint8List? square) {
    final scope = _scope, turn = _turn;
    if (scope == null) return Future.value();
    return _queue(() async {
      if (turn != _turn) return;
      if (square == null) {
        await _storage.delete(key: _photoKey(scope));
      } else {
        await _storage.write(
          key: _photoKey(scope),
          value: jsonEncode({'own': true, 'image': base64Encode(square)}),
        );
      }
      if (_disposed || turn != _turn) return;
      _photo = square;
      _changed();
    });
  }

  // What UCT says

  bool get _due {
    final checked = _document.checked;
    if (checked == null || facts(StudentNumber.student).isEmpty) return true;
    // The fee account can have the PeopleSoft ID another day.
    final goodFor = facts(StudentNumber.peopleSoft).isEmpty
        ? const Duration(days: 1)
        : _goodFor;
    return _now().difference(checked).abs() > goodFor;
  }

  /// Asks UCT for the numbers when they are missing or old.
  Future<void> check({bool force = false}) {
    final turn = _turn, session = portal.generation;
    if (_checking case final running? when _checkingSession == session) {
      return running;
    }
    if (!_loaded || !portal.authenticated || !(force || _due)) {
      return Future.value();
    }
    late final Future<void> run;
    run = _check(turn).whenComplete(() {
      if (identical(_checking, run)) _checking = null;
      if (turn == _turn) _changed();
    });
    _checking = run;
    _checkingSession = session;
    _changed();
    return run;
  }

  Future<void> _check(int turn) async {
    final session = portal.generation;
    bool current() =>
        !_disposed &&
        turn == _turn &&
        portal.authenticated &&
        session == portal.generation;

    if (requestLogging) unawaited(_sources.lookEverywhere());
    if (_portalName case final name? when name != _document.name) {
      unawaited(
        _edit((document) => document.copyWith(name: () => name), learnt: true),
      );
    }

    void learn(
      NumberSource source,
      Iterable<String> found,
      StudentNumber? Function(String) kindOf,
    ) {
      for (final kind in StudentNumber.values) {
        // Several different ones in one reply cannot all be the student's.
        final numbers = {
          for (final value in found)
            if (kindOf(value) == kind) StudentNumber.tidy(value),
        };
        if (numbers.length != 1) continue;
        unawaited(
          _edit(
            (document) => document.withNumber(
              kind,
              (facts) => facts.report({source: numbers.single}),
            ),
            learnt: true,
          ),
        );
      }
    }

    // Digits in an address or username are a staff number, never an EmplID.
    StudentNumber? account(String value) =>
        StudentNumber.of(value) == StudentNumber.student
        ? StudentNumber.student
        : null;

    /// Null when UCT answered.
    Future<NumberGap?> ask(Future<void> Function() source) async {
      try {
        await source();
        return null;
      } on MailConnectionRequired {
        return NumberGap.notConnected;
      } on PortalException catch (error) {
        return error.requiresLogin
            ? NumberGap.signedOut
            : NumberGap.unreachable;
      } on AmathubaException catch (error) {
        return error.signInRequired
            ? NumberGap.notConnected
            : NumberGap.unreachable;
      } catch (_) {
        return NumberGap.unreachable;
      }
    }

    final name = _portalName;
    var amathubaConnected = false;
    final [_, own, mail, amathuba] = await Future.wait([
      ask(() async {
        final ids = await _sources.feeIds();
        if (current()) learn(NumberSource.fees, ids, StudentNumber.ofEmplId);
      }),
      ask(() async {
        final numbers = await _sources.sessionNumbers();
        if (current()) {
          learn(NumberSource.session, numbers, StudentNumber.ofEmplId);
        }
      }),
      ask(() async {
        final address = _accountName(await _sources.mailAddress());
        if (current()) learn(NumberSource.mail, [?address], account);
      }),
      ask(() async {
        final self = await _sources.amathubaSelf();
        if (self == null || !current()) return;
        amathubaConnected = true;
        // Amathuba keeps its own session, which can be somebody else's.
        if (!_sharesName(self.name, name)) return;
        learn(NumberSource.amathuba, [?_accountName(self.userName)], account);
      }),
    ]);
    if (!current()) return;

    _gap = switch ((mail, amathuba)) {
      _ when own == NumberGap.unreachable => NumberGap.unreachable,
      (NumberGap.unreachable, _) ||
      (_, NumberGap.unreachable) => NumberGap.unreachable,
      (final gap?, _) when !amathubaConnected => gap,
      _ => NumberGap.notSent,
    };
    // The fee account is only looked at for the PeopleSoft ID. Without that the
    // card is whole, so its silence is not the student's problem.
    _answered = ![own, mail].contains(NumberGap.unreachable);
    if (_answered && amathuba != NumberGap.unreachable) {
      final checked = _now().toUtc();
      await _edit(
        (document) => document.copyWith(checked: () => checked),
        learnt: true,
      );
    }
  }

  /// "XMPTHA001@myuct.ac.za" is the account XMPTHA001. Null for an address
  /// that UCT did not give out.
  static String? _accountName(String address) {
    final [account, ...host] = address.trim().split('@');
    if (host.isEmpty) return account;
    final at = host.join('@').toLowerCase();
    // Student mail is at myuct.ac.za, other accounts are at wf.uct.ac.za.
    return at == 'myuct.ac.za' || at == 'uct.ac.za' || at.endsWith('.uct.ac.za')
        ? account
        : null;
  }

  /// UCT and Amathuba may shorten or reorder a name, but not all of it.
  static bool _sharesName(String first, String? second) {
    Set<String> words(String text) => {
      for (final word in text.toLowerCase().split(RegExp(r'[\s\-,.]+')))
        if (word.length > 1) word,
    };
    return second != null &&
        words(first).intersection(words(second)).isNotEmpty;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _turn++;
    portal.removeListener(_account);
    super.dispose();
  }
}

@immutable
class _Document {
  const _Document({
    this.name,
    this.ownName,
    this.numbers = const {},
    this.checked,
  });

  factory _Document.fromJson(Object? json) {
    if (json is! Map) return const _Document();
    String? text(Object? value) =>
        value is String && value.isNotEmpty ? value : null;
    final numbers = json['numbers'];
    return _Document(
      name: text(json['name']),
      ownName: text(json['ownName']),
      numbers: {
        if (numbers is Map)
          for (final kind in StudentNumber.values)
            kind: NumberFacts.fromJson(kind, numbers[kind.name]),
      },
      checked: DateTime.tryParse(text(json['checked']) ?? ''),
    );
  }

  final String? name;
  final String? ownName;
  final Map<StudentNumber, NumberFacts> numbers;
  final DateTime? checked;

  _Document copyWith({
    String? Function()? name,
    String? Function()? ownName,
    Map<StudentNumber, NumberFacts>? numbers,
    DateTime? Function()? checked,
  }) => _Document(
    name: name == null ? this.name : name(),
    ownName: ownName == null ? this.ownName : ownName(),
    numbers: numbers ?? this.numbers,
    checked: checked == null ? this.checked : checked(),
  );

  _Document withNumber(
    StudentNumber kind,
    NumberFacts Function(NumberFacts) change,
  ) => copyWith(
    numbers: {...numbers, kind: change(numbers[kind] ?? const NumberFacts())},
  );

  _Document get onlyOwn => _Document(
    ownName: ownName,
    numbers: {
      for (final MapEntry(:key, :value) in numbers.entries)
        if (value.own != null) key: value.onlyOwn,
    },
  );

  bool get isEmpty =>
      name == null &&
      ownName == null &&
      numbers.values.every((facts) => facts.isEmpty);

  Map<String, dynamic> toJson() => {
    'name': ?name,
    'ownName': ?ownName,
    'numbers': {
      for (final MapEntry(:key, :value) in numbers.entries)
        if (!value.isEmpty) key.name: value.toJson(),
    },
    'checked': ?checked?.toIso8601String(),
  };
}
