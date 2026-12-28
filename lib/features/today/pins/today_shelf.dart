import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/campus_store.dart';
import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/personal/personal_calendar.dart';
import '../../amathuba/amathuba_account.dart';
import '../../amathuba/course_pins.dart';
import '../../amathuba/known_courses.dart';
import '../../hub/hub_services.dart';
import '../today_arrangement.dart';

/// Two wide places and two full rows on a phone. More is a list, not a shelf.
const maxTodayPins = 10;

/// What a pin leads to. The names are what the phone remembers.
enum PinKind { page, course, route, place }

/// One thing a student keeps on Today.
@immutable
class TodayPin {
  const TodayPin(this.kind, this.id, {this.title = '', this.course, this.owner})
    : _raw = null;

  const TodayPin.page(this.id, {this.title = ''})
    : kind = PinKind.page,
      course = null,
      owner = null,
      _raw = null;

  TodayPin.course(AmathubaCourse this.course, {required this.owner})
    : kind = PinKind.course,
      id = course.id,
      title = course.name,
      _raw = null;

  /// Saved by a later version of Ridge. Never shown, never thrown away.
  const TodayPin._unknown(Map<String, dynamic> this._raw)
    : kind = null,
      id = '',
      title = '',
      course = null,
      owner = null;

  /// Null for a kind that this version of Ridge does not know.
  final PinKind? kind;

  /// Stable within [kind]: a page's id, or what the course, route or place is
  /// called where it comes from.
  final String id;

  /// What it was called when it was pinned.
  final String title;

  /// Enough to open the course before Amathuba has answered.
  final AmathubaCourse? course;

  /// The Amathuba account that [course] belongs to.
  final String? owner;
  final Map<String, dynamic>? _raw;

  static TodayPin? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'], title = json['title'], owner = json['owner'];
    final kind = PinKind.values.asNameMap()[json['kind']];
    if (kind == null) return TodayPin._unknown(json);
    if (id is! String || id.isEmpty) return null;
    final course = courseFromJson(json['course']);
    if (kind == PinKind.course && course == null) return null;
    return TodayPin(
      kind,
      id,
      title: title is String ? title : '',
      course: course,
      owner: owner is String ? owner : null,
    );
  }

  Map<String, dynamic> toJson() =>
      _raw ??
      {
        'kind': kind!.name,
        'id': id,
        if (title.isNotEmpty) 'title': title,
        if (course case final course?) 'course': courseToJson(course),
        'owner': ?owner,
      };

  @override
  bool operator ==(Object other) =>
      other is TodayPin &&
      other.kind == kind &&
      other.id == id &&
      identical(other._raw, _raw);

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => '${kind?.name}:$id';
}

const _card = TodayPin.page('card');

/// The student card behind [pins], if it isn't among them and a place is free.
List<TodayPin> _withCard(List<TodayPin> pins) =>
    pins.contains(_card) || pins.length >= maxTodayPins
    ? pins
    : [...pins, _card];

/// Ridge's own choice of pages, behind up to two of [courses].
///
/// Amathuba itself is never in it: the dock leads there. A student has their
/// card in it. Without [card], because they had hidden it on Today, the library
/// has that place.
List<TodayPin> suggestedPins({
  required bool visitor,
  Iterable<TodayPin> courses = const [],
  List<String>? fromHub,
  bool card = true,
}) {
  final lead = courses.take(2).toList();
  final pages =
      fromHub ??
      [
        if (visitor) ...[
          'Jammie',
          'library-hours',
          'academic-dates',
          'clubs',
        ] else if (lead.isEmpty) ...[
          'Results',
          'Mail',
          'Jammie',
        ] else ...[
          'Mail',
          'Results',
          'Jammie',
        ],
        if (!visitor && !card) 'library',
      ];
  final pins = [...lead, for (final id in pages.toSet()) TodayPin.page(id)];
  return card && !visitor ? _withCard(pins) : pins;
}

/// The pins on Today, on this phone only.
///
/// Every account has a shelf of its own, and so has a visitor, in the same
/// spaces as the student's own calendar. A shelf nobody has changed follows
/// Ridge's choice. A pinned course also belongs to the Amathuba account it came
/// from and shows only while that account is connected.
class TodayShelf extends ChangeNotifier {
  TodayShelf(this._preferences, this._personal) {
    _space = _personal.space;
    _read();
    _personal.addListener(_moved);
    _account.addListener(notifyListeners);
    _courses.addListener(notifyListeners);
    _coursePins.addListener(notifyListeners);
    // From this phone. Amathuba is not asked.
    unawaited(_courses.load());
    unawaited(_coursePins.load());
  }

  /// One for the page, the sheet and every "Pin to Home".
  static TodayShelf of(CampusStore store) =>
      _known[store] ??= TodayShelf(store.preferences, store.personal);

  static final _known = Expando<TodayShelf>();

  /// Says which year it is.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static String keyOf(String space) => 'today.pins.v1.$space';

  /// Beside the pins once they were saved by a Ridge that has the student card
  /// among them, and no longer as a tile.
  static const _cardKey = 'card';

  /// The pins the Hub had before they moved here. Read, never written.
  static const hubKey = 'hubPins';

  final SharedPreferences _preferences;
  final PersonalCalendar _personal;
  final _account = AmathubaAccount.instance;
  final _courses = KnownCourses.instance;
  final _coursePins = CoursePins.instance;

  late String _space;

  /// The student had hidden the card while it was a tile. It doesn't come back
  /// as a pin by itself.
  late final _cardHidden = TodayArrangement(_preferences).hidCard;

  /// The student's own shelf. Null while it follows Ridge's choice.
  List<TodayPin>? _own;

  /// Asked for Ridge's choice, so the old pins of the Hub no longer count.
  bool _fresh = false;

  bool get isOwn => _own != null;

  /// Whose shelf it is. Changes at once when somebody else signs in.
  String get space => _space;

  /// Everything on the shelf now, in order. A pin whose page or place has gone
  /// is still in here: see `pinFace`.
  List<TodayPin> get pins => switch (_own) {
    final own? => own.where(_visible).toList(),
    null => suggestion,
  };

  List<TodayPin> get suggestion => suggestedPins(
    visitor: _personal.isVisitor,
    courses: [
      for (final course in _coursePins.shelf(_thisYear, const []))
        TodayPin.course(course, owner: _account.id),
    ],
    fromHub: _fresh ? null : _hubPins,
    card: !_cardHidden,
  );

  /// Courses on the shelf that wait for Amathuba to be connected again.
  bool get waitsForAmathuba =>
      _account.id == null &&
      !_personal.isVisitor &&
      (_own?.any((pin) => pin.kind == PinKind.course) ?? false);

  /// The courses of this calendar year, also after the exams: students still
  /// look for marks there.
  List<AmathubaCourse> get _thisYear => [
    for (final course in _courses.all ?? const <AmathubaCourse>[])
      if (course.year == clock().year) course,
  ];

  /// They were the phone's, not an account's. A visitor sees those that open
  /// without one.
  List<String>? get _hubPins {
    final saved = [
      for (final id in _preferences.getStringList(hubKey) ?? const <String>[])
        // Clubs and societies were two pins once.
        id == 'societies' ? 'clubs' : id,
    ];
    if (_personal.isVisitor) {
      saved.removeWhere(
        (id) => hubServices.any((s) => s.id == id && s.needsUct),
      );
    }
    return saved.isEmpty ? null : saved;
  }

  bool contains(TodayPin pin) => pins.contains(pin);

  /// Whether Ridge may still suggest [pin] to whoever uses it now.
  bool offers(TodayPin pin) => pin.kind != PinKind.course || _visible(pin);

  /// Today says it on the shelf, so its tile stays away.
  bool get showsMail => contains(const TodayPin.page('Mail'));

  TodayPin courseOf(AmathubaCourse course) =>
      TodayPin.course(course, owner: _account.id);

  /// What belongs to another Amathuba account, or to nobody known, stays out of
  /// sight.
  bool _visible(TodayPin pin) => switch (pin.kind) {
    null => false,
    PinKind.course =>
      pin.owner == null ? _nobodys(pin) : pin.owner == _account.id,
    _ => true,
  };

  /// Pinned before Amathuba had said whose courses these are. Whoever is
  /// connected sees it when the course is one of theirs.
  bool _nobodys(TodayPin pin) =>
      !_personal.isVisitor &&
      (_account.id == null ||
          (_courses.all?.any((course) => course.id == pin.id) ?? false));

  /// False when the phone could not keep the change.
  Future<bool> add(TodayPin pin) =>
      contains(pin) ? Future.value(true) : arrange([...pins, pin]);

  Future<bool> remove(TodayPin pin) => arrange([...pins]..remove(pin));

  /// Makes [shown] the student's own shelf. Pins that are out of sight keep
  /// their place between the others: those of an account that is not connected,
  /// and [away], which lead nowhere right now.
  Future<bool> arrange(
    List<TodayPin> shown, {
    Iterable<TodayPin> away = const [],
  }) {
    final before = _own ?? pins;
    final order = [
      ...{...shown},
    ];
    for (final (i, pin) in before.indexed) {
      if (order.contains(pin) || _visible(pin) && !away.contains(pin)) continue;
      final neighbour = before
          .take(i)
          .toList()
          .reversed
          .where(order.contains)
          .firstOrNull;
      order.insert(neighbour == null ? 0 : order.indexOf(neighbour) + 1, pin);
    }
    _own = List.unmodifiable(order);
    return _save();
  }

  /// Back to Ridge's choice.
  Future<bool> reset() {
    _own = null;
    _fresh = true;
    return _save();
  }

  /// Remembers the shelf as it is now, for an "Undo".
  Future<bool> Function() snapshot() {
    final space = _space, own = _own, fresh = _fresh;
    return () {
      if (_space != space) return Future.value(false);
      _own = own;
      _fresh = fresh;
      return _save();
    };
  }

  /// Whether [account], a `StudentPortal.personId`, arranged a shelf here, in
  /// words that fit after "your". Null is whoever uses Ridge now.
  Future<List<String>> find([String? account]) async => [
    if (_preferences.containsKey(_keyFor(account))) 'pins on Home',
  ];

  /// Forgets the shelf of [account], and nobody else's.
  Future<void> delete([String? account]) async {
    final key = _keyFor(account);
    if (!await _preferences.remove(key)) {
      throw StateError('The pins are still on this phone');
    }
    if (key == keyOf(_space)) {
      _read();
      notifyListeners();
    }
  }

  String _keyFor(String? account) =>
      keyOf(account == null ? _space : PersonalCalendar.spaceOf(account));

  void _moved() {
    if (_personal.space == _space) return;
    _space = _personal.space;
    _read();
    notifyListeners();
  }

  void _read() {
    _own = null;
    _fresh = false;
    final Object? saved;
    try {
      saved = jsonDecode(_preferences.getString(keyOf(_space)) ?? 'null');
    } on FormatException {
      return;
    }
    if (saved is! Map<String, dynamic>) return;
    _fresh = true;
    final pins = saved['pins'];
    if (pins is! List) return;
    final read = [for (final json in pins) ?TodayPin.fromJson(json)];
    // An empty shelf is a choice. One that could not be read is not.
    if (read.isEmpty && pins.isNotEmpty) return;
    final own = {...read}.toList();
    // The card was a tile when this was saved, and must not just vanish. The
    // next change is saved with the key, so whoever takes it away is not given
    // it again.
    final owed =
        saved[_cardKey] != true && !_personal.isVisitor && !_cardHidden;
    _own = List.unmodifiable(owed ? _withCard(own) : own);
  }

  Future<bool> _save() async {
    notifyListeners();
    try {
      return await _preferences.setString(
        keyOf(_space),
        jsonEncode({
          _cardKey: true,
          if (_own case final own?)
            'pins': [for (final pin in own) pin.toJson()],
        }),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _personal.removeListener(_moved);
    _account.removeListener(notifyListeners);
    _courses.removeListener(notifyListeners);
    _coursePins.removeListener(notifyListeners);
    super.dispose();
  }
}
