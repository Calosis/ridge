import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/student_card/card_sources.dart';

// Made up, like every number in the tests.
const studentNumber = 'XMPTHA001';
const peopleSoftId = '1234567';

/// A session that can be opened, lost, ended and handed to someone else.
class CardPortal extends StudentPortal {
  CardPortal()
    : super(cookieReader: () async => '', cookieClearer: () async {});

  int _sessions = 0;
  String? _person;
  StudentSession _state = StudentSession.visitor;

  /// What [restore] finds. Null when there is still no connection.
  void Function()? onRestore;

  @override
  int get generation => super.generation + _sessions;

  @override
  StudentSession get session => _state;

  @override
  bool get offline => _state == StudentSession.unconfirmed;

  @override
  String? get account => _person;

  void _become(StudentSession state, String? person, [String? name]) {
    _state = state;
    _person = person;
    authenticated = state == StudentSession.active;
    personId = authenticated ? person : null;
    displayName = name;
    _sessions++;
    notifyListeners();
  }

  void open(String person, {String name = 'Thandiwe Example'}) =>
      _become(StudentSession.active, person, name);

  /// Ridge started without a connection.
  void unconfirmed(String person) =>
      _become(StudentSession.unconfirmed, person);

  /// UCT ends the session. The student did nothing.
  void end() => _become(StudentSession.ended, _person);

  /// The student signs out.
  void leave() => _become(StudentSession.visitor, null);

  @override
  Future<bool> restore() async {
    onRestore?.call();
    return authenticated;
  }

  @override
  Future<void> signOut() async => leave();
}

/// Answers for the services that carry a number. A thrown error stands for
/// what goes wrong with one of them.
class FakeCardSources implements CardSources {
  FakeCardSources(this.portal);

  @override
  final StudentPortal portal;

  Future<Set<String>> Function() fees = () async => {peopleSoftId};
  Future<Set<String>> Function() session = () async => {};
  Future<String> Function() mail = () async => '$studentNumber@myuct.ac.za';
  Future<AmathubaSelf?> Function() amathuba = () async => null;
  int asked = 0;

  /// Nothing can be reached.
  void offline() {
    Never fail() => throw const PortalException('No connection.');
    fees = () async => fail();
    session = () async => fail();
    mail = () async => fail();
    amathuba = () async => fail();
  }

  @override
  Future<Set<String>> feeIds() {
    asked++;
    return fees();
  }

  @override
  Future<Set<String>> sessionNumbers() => session();

  @override
  Future<void> lookEverywhere() async {}

  @override
  Future<String> mailAddress() => mail();

  @override
  Future<AmathubaSelf?> amathubaSelf() => amathuba();
}

/// The phone's encrypted storage, which can refuse.
class CardVault {
  final values = <String, String>{};
  bool refusesReads = false;
  bool refusesWrites = false;

  static const _channel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  /// Use it for the rest of the test.
  void install() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, _answer);
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  Future<Object?> _answer(MethodCall call) async {
    final arguments = call.arguments as Map;
    final key = arguments['key'] as String?;
    if (call.method == 'read' ? refusesReads : refusesWrites) {
      throw PlatformException(code: 'locked');
    }
    switch (call.method) {
      case 'read':
        return values[key];
      case 'write':
        values[key!] = arguments['value'] as String;
      case 'delete':
        values.remove(key);
    }
    return null;
  }
}
