import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ridge/api/portal/student_portal.dart';
import 'package:ridge/data/student_card/card_photo.dart';
import 'package:ridge/data/student_card/card_sources.dart';
import 'package:ridge/data/student_card/student_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/student_card_fixtures.dart';

const student = StudentNumber.student, peopleSoft = StudentNumber.peopleSoft;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CardPortal portal;
  late FakeCardSources sources;
  late CardVault vault;
  late SharedPreferences preferences;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    vault = CardVault()..install();
    portal = CardPortal();
    sources = FakeCardSources(portal);
    now = DateTime.utc(2027, 3, 1, 8);
  });

  StudentCard newCard() {
    final card = StudentCard(
      preferences,
      portal,
      sources: sources,
      now: () => now,
    );
    addTearDown(card.dispose);
    return card;
  }

  /// Ridge was closed and opened again, on the same phone.
  StudentCard afterRestart({bool signedIn = false}) {
    portal = CardPortal();
    sources = FakeCardSources(portal);
    if (signedIn) portal.open('1');
    return newCard();
  }

  String? shown(StudentCard card, StudentNumber number) =>
      card.facts(number).value;

  group('a value is what it looks like', () {
    test('the forms UCT uses', () {
      expect(StudentNumber.of('XXXYYY001'), student);
      expect(StudentNumber.of(' xmptha 001 '), student);
      expect(StudentNumber.of('1234567'), peopleSoft);
    });

    test('anything else is neither', () {
      for (final value in [
        '',
        '01234567', // A staff number.
        '123456',
        '0211234567',
        '9001015009087',
        'XMPTHA01',
        'XMPTH0001',
        'thandiwe.example',
        'T001',
      ]) {
        expect(StudentNumber.of(value), isNull, reason: value);
      }
    });

    test('what a student may type', () {
      expect(student.accepts('xmptha001'), isTrue);
      expect(student.accepts('1234567'), isFalse);
      expect(peopleSoft.accepts('123 4567'), isTrue);
      expect(peopleSoft.accepts('XMPTHA001'), isFalse);
      // UCT does not publish how long a PeopleSoft ID is.
      expect(peopleSoft.accepts('12345678'), isTrue);
      expect(peopleSoft.unusual('12345678'), isTrue);
      expect(peopleSoft.unusual('1234567'), isFalse);
      // A cell number and an identity number.
      expect(peopleSoft.accepts('0821234567'), isFalse);
      expect(peopleSoft.accepts('9001015009087'), isFalse);
    });
  });

  test('both numbers come from UCT and say from where', () async {
    portal.open('1');
    final card = newCard();
    expect(card.gap, NumberGap.looking);
    await card.refresh();

    expect(card.name, 'Thandiwe Example');
    expect(shown(card, student), studentNumber);
    expect(card.facts(student).source, NumberSource.mail);
    expect(shown(card, peopleSoft), peopleSoftId);
    expect(card.facts(peopleSoft).source, NumberSource.fees);
  });

  test('a value counts by its form, not by its field', () async {
    portal.open('1');
    sources
      ..fees = (() async => {studentNumber})
      ..mail = () async => 'thandiwe.example@uct.ac.za';
    final card = newCard();
    await card.refresh();

    expect(shown(card, student), studentNumber);
    expect(card.facts(student).source, NumberSource.fees);
    expect(shown(card, peopleSoft), isNull);
  });

  test('the fee account decides by the field and the form', () async {
    expect(StudentNumber.ofEmplId('1234567'), peopleSoft);
    expect(StudentNumber.ofEmplId('12345678'), peopleSoft);
    expect(StudentNumber.ofEmplId(studentNumber), student);
    expect(StudentNumber.ofEmplId('T001'), isNull);

    portal.open('1');
    sources.fees = () async => {'12345678'};
    final card = newCard();
    await card.refresh();
    expect(shown(card, peopleSoft), '12345678');
  });

  test('the fee account is read as a whole', () async {
    Object? reply;
    final portal = _FeesPortal(() => reply);
    addTearDown(portal.dispose);
    final sources = CardSources(portal);

    reply = {
      'data': {
        'query': {
          'rows': [
            {'BUSINESS_UNIT': '1234', 'EMPLID': peopleSoftId, 'EXP6_3': '10'},
          ],
        },
      },
    };
    expect(await sources.feeIds(), {peopleSoftId});
    // No balances, as in the vacation.
    reply = {
      'data': {
        'EMPLID': peopleSoftId,
        'query': {'rows': <Object>[], 'reference': '7654321'},
      },
    };
    expect(await sources.feeIds(), {peopleSoftId});
    reply = null;
    expect(await sources.feeIds(), isEmpty);
  });

  group('the session', () {
    test('fills in for an empty fee account', () async {
      portal.open('1');
      sources
        ..fees = (() async => {})
        ..session = () async => {peopleSoftId};
      final card = newCard();
      await card.refresh();
      expect(shown(card, peopleSoft), peopleSoftId);
      expect(card.facts(peopleSoft).source, NumberSource.session);
    });

    test('has to agree with the fee account', () async {
      portal.open('1');
      sources.session = () async => {'7654321'};
      final card = newCard();
      await card.refresh();
      expect(card.facts(peopleSoft).disputed, isTrue);
      expect(shown(card, peopleSoft), isNull);
    });

    test('counts only what UCT names or what has a certain form', () {
      expect(
        CardSources.numbersIn({
          'personID': 7654321,
          'profileID': '13307',
          'phone': '1111111',
          'authUserInfo': {'EmplID': 1234567, 'profileGroupId': '11769'},
          'accounts': [
            {'login': 'xmptha001'},
          ],
        }),
        {peopleSoftId, 'xmptha001'},
      );
      expect(CardSources.numbersIn({'personID': 7654321}), isEmpty);
      expect(CardSources.numbersIn(null), isEmpty);
    });

    test('of somebody else says nothing', () async {
      var person = 5;
      final portal = StudentPortal(
        client: MockClient((request) async {
          expect(request.url.path, '/campusm/sso/state');
          return http.Response(
            jsonEncode({'personID': person, 'EMPLID': peopleSoftId}),
            200,
          );
        }),
        cookieReader: () async => 'test-session=opaque',
        cookieClearer: () async {},
      )..personId = '5';
      addTearDown(portal.dispose);
      final sources = CardSources(portal);
      expect(await sources.sessionNumbers(), {peopleSoftId});
      person = 6;
      expect(await sources.sessionNumbers(), isEmpty);
    });

    test('has the student number in the address of a student', () async {
      Object? address = '$studentNumber@myuct.ac.za';
      final portal = StudentPortal(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'personID': '7654321', 'email': address}),
            200,
          ),
        ),
        cookieReader: () async => 'test-session=opaque',
        cookieClearer: () async {},
      )..personId = '7654321';
      addTearDown(portal.dispose);
      final sources = CardSources(portal);
      expect(await sources.sessionNumbers(), {studentNumber});
      for (address in <Object?>[
        '$studentNumber@example.com',
        '$studentNumber@wf.uct.ac.za',
        '$studentNumber@myuct.ac.za.example.com',
        '$studentNumber@x@myuct.ac.za',
        '01234567@myuct.ac.za',
        'thandiwe.example@myuct.ac.za',
        studentNumber.substring(1),
        '',
        null,
      ]) {
        expect(await sources.sessionNumbers(), isEmpty, reason: '$address');
      }
    });
  });

  group('without a PeopleSoft ID', () {
    test('the card has no place for it', () async {
      portal
        ..open('1')
        ..personId = '7654321';
      sources.fees = () async => {};
      final card = newCard();
      expect(card.shown, [student]);
      await card.refresh();
      expect(card.shown, [student]);
      expect(card.gap, isNull);
      expect(card.answered, isTrue);
      expect(vault.values.values.join(), isNot(contains('7654321')));

      sources.fees = () async => {peopleSoftId};
      await card.refresh(force: true);
      expect(card.shown, [student, peopleSoft]);
    });

    test('a fee account that fails is not a problem of the card', () async {
      portal.open('1');
      sources.fees = () async => throw const PortalException('Down.');
      final card = newCard();
      await card.refresh();
      expect(card.shown, [student]);
      expect(shown(card, student), studentNumber);
      expect(card.answered, isTrue);
    });

    test('UCT is asked again another day, not each time', () async {
      portal.open('1');
      sources.fees = () async => {};
      final card = newCard();
      await card.refresh();
      await card.refresh();
      expect(sources.asked, 1);
      now = now.add(const Duration(days: 2));
      await card.refresh();
      expect(sources.asked, 2);
    });

    test('one that was typed in can be taken off again', () async {
      portal.open('1');
      sources.fees = () async => {};
      final card = newCard();
      await card.refresh();
      await card.setNumber(peopleSoft, peopleSoftId);
      expect(card.shown, [student, peopleSoft]);
      await card.setNumber(peopleSoft, null);
      expect(card.shown, [student]);
    });
  });

  group('a card saved by an older Ridge', () {
    /// Changes what is saved about the PeopleSoft ID.
    Future<StudentCard> saved(Map<String, Object> entry) async {
      portal.open('1');
      sources.fees = () async => {};
      await newCard().refresh();
      final MapEntry(:key, :value) = vault.values.entries.single;
      final card = jsonDecode(value) as Map<String, dynamic>;
      (card['numbers'] as Map)['peopleSoft'] = entry;
      vault.values[key] = jsonEncode(card);
      final again = afterRestart();
      await again.open();
      return again;
    }

    test('keeps a number the student typed in', () async {
      final card = await saved({'own': peopleSoftId});
      expect(card.shown, [student, peopleSoft]);
      expect(shown(card, peopleSoft), peopleSoftId);
      expect(card.facts(peopleSoft).source, NumberSource.student);
    });

    test('loses a number of CampusM that was said to match', () async {
      final card = await saved({'own': '7654321', 'matched': true});
      expect(card.shown, [student]);
      expect(shown(card, student), studentNumber);
    });

    test('opens with a number of CampusM that was refused', () async {
      final card = await saved({
        'refused': ['7654321'],
      });
      expect(card.shown, [student]);
      expect(shown(card, student), studentNumber);
    });
  });

  test('digits in an address are never a PeopleSoft ID', () async {
    portal.open('1');
    sources
      ..fees = (() async => {})
      ..mail = (() async => '1234567@wf.uct.ac.za')
      ..amathuba = () async => (userName: '01234567', name: 'Thandiwe Example');
    final card = newCard();
    await card.refresh();
    expect(shown(card, peopleSoft), isNull);
    expect(shown(card, student), isNull);
  });

  test('an address from outside UCT is not a student number', () async {
    portal.open('1');
    sources.mail = () async => '$studentNumber@example.com';
    final card = newCard();
    await card.refresh();

    expect(shown(card, student), isNull);
    expect(card.gap, NumberGap.notSent);
  });

  test('different IDs in one fee account are not guessed between', () async {
    portal.open('1');
    sources.fees = () async => {'1234567', '7654321'};
    final card = newCard();
    await card.refresh();

    expect(shown(card, peopleSoft), isNull);
    expect(card.shown, [student]);
  });

  group('Amathuba', () {
    Future<void> as(StudentCard card, String name, String userName) {
      sources.amathuba = () async => (userName: userName, name: name);
      return card.refresh(force: true);
    }

    test('gives the number when Outlook is not connected', () async {
      portal.open('1');
      sources.mail = () async => throw const MailConnectionRequired();
      final card = newCard();
      await as(card, 'Thandiwe Example', 'xmptha001@wf.uct.ac.za');
      expect(shown(card, student), studentNumber);
      expect(card.facts(student).source, NumberSource.amathuba);
    });

    test('is not believed when it is somebody else', () async {
      portal.open('1');
      sources.mail = () async => throw const MailConnectionRequired();
      final card = newCard();
      await as(card, 'Sipho Other', 'THRSIP002');
      expect(shown(card, student), isNull);
      expect(card.facts(student).isEmpty, isTrue);
    });

    test('that disagrees leaves the question to the student', () async {
      portal.open('1');
      final card = newCard();
      await as(card, 'Thandiwe Example', 'XMPTHA002');

      final facts = card.facts(student);
      expect(facts.value, isNull);
      expect(facts.disputed, isTrue);
      expect(facts.candidates.keys, {studentNumber, 'XMPTHA002'});

      await card.setNumber(student, 'XMPTHA002');
      expect(shown(card, student), 'XMPTHA002');

      // It stays settled, also after a restart and another look.
      await card.refresh(force: true);
      expect(shown(card, student), 'XMPTHA002');
      final again = afterRestart();
      await again.open();
      expect(shown(again, student), 'XMPTHA002');
    });
  });

  group('without an answer', () {
    test('a failed request is not the same as no number', () async {
      portal.open('1');
      sources.offline();
      final card = newCard();
      await card.refresh();
      expect(card.gap, NumberGap.unreachable);
    });

    test('says when nothing is connected', () async {
      portal.open('1');
      sources
        ..mail = (() async => throw const MailConnectionRequired())
        ..fees = () async => {};
      final card = newCard();
      await card.refresh();
      expect(card.gap, NumberGap.notConnected);
    });

    test('one source failing does not hide the other', () async {
      portal.open('1');
      sources.fees = () async => throw const PortalException('Down.');
      final card = newCard();
      await card.refresh();
      expect(shown(card, student), studentNumber);
    });

    test('a saved number outlives a source that stops answering', () async {
      portal.open('1');
      final card = newCard();
      await card.refresh();
      sources.offline();
      await card.refresh(force: true);
      expect(shown(card, student), studentNumber);
      expect(shown(card, peopleSoft), peopleSoftId);
    });
  });

  group('entered by hand', () {
    test('is kept, tidied and marked', () async {
      portal.open('1');
      sources.offline();
      final card = newCard();
      await card.refresh();
      await card.setNumber(student, ' xmptha 001');
      expect(shown(card, student), studentNumber);
      expect(card.facts(student).source, NumberSource.student);
      expect(card.gap, isNull);
    });

    test('gives way to the same number from UCT', () async {
      portal.open('1');
      final card = newCard();
      await card.open();
      await card.setNumber(peopleSoft, peopleSoftId);
      await card.refresh();
      expect(card.facts(peopleSoft).source, NumberSource.fees);
    });

    test('is questioned when UCT says something else', () async {
      portal.open('1');
      final card = newCard();
      await card.open();
      await card.setNumber(peopleSoft, '7654321');
      await card.refresh();
      expect(card.facts(peopleSoft).disputed, isTrue);
      expect(shown(card, peopleSoft), isNull);

      await card.setNumber(peopleSoft, null);
      expect(shown(card, peopleSoft), peopleSoftId);
    });

    test('is not shown when the phone did not save it', () async {
      portal.open('1');
      sources.offline();
      final card = newCard();
      await card.refresh();
      vault.refusesWrites = true;
      await expectLater(
        card.setNumber(peopleSoft, peopleSoftId),
        throwsA(isA<CardSaveException>()),
      );
      expect(shown(card, peopleSoft), isNull);
      await expectLater(
        card.setName('Thandi'),
        throwsA(isA<CardSaveException>()),
      );
      expect(card.name, 'Thandiwe Example');
    });

    test('is not overwritten when it could not be read', () async {
      portal.open('1');
      final card = newCard();
      await card.open();
      await card.setNumber(peopleSoft, '7654321');

      vault.refusesReads = true;
      final again = afterRestart(signedIn: true);
      await again.refresh();
      expect(shown(again, student), studentNumber);

      vault.refusesReads = false;
      final later = afterRestart();
      await later.open();
      expect(later.facts(peopleSoft).own, '7654321');
    });
  });

  group('offline', () {
    test('the saved card opens without a session or a connection', () async {
      portal.open('1');
      await newCard().refresh();
      final card = afterRestart();
      sources.offline();
      expect(card.exists, isTrue);
      await card.refresh();
      expect(card.name, 'Thandiwe Example');
      expect(shown(card, student), studentNumber);
      expect(shown(card, peopleSoft), peopleSoftId);
      expect(sources.asked, 0);
    });

    test('no connection is not the end of the session', () async {
      portal.unconfirmed('1');
      final card = newCard();
      await card.refresh();
      expect(card.exists, isTrue);
      expect(card.gap, NumberGap.offline);
      expect(sources.asked, 0);

      portal.open('1');
      await card.refresh();
      expect(shown(card, peopleSoft), peopleSoftId);
      portal.unconfirmed('1');
      expect(shown(card, peopleSoft), peopleSoftId);
      expect(card.gap, isNull);
    });

    test('UCT ending the session is not signing out', () async {
      portal.open('1');
      sources.mail = () async => throw const MailConnectionRequired();
      final card = newCard();
      await card.refresh();
      portal.end();
      expect(card.exists, isTrue);
      expect(shown(card, peopleSoft), peopleSoftId);
      expect(card.gap, NumberGap.signedOut);
    });
  });

  test('a complete card asks UCT again only after a long time', () async {
    portal.open('1');
    final card = newCard();
    await card.refresh();
    await card.refresh();
    expect(sources.asked, 1);
    now = now.add(const Duration(days: 91));
    await card.refresh();
    expect(sources.asked, 2);
  });

  group('signing out', () {
    test('hides everything at once and removes what UCT sent', () async {
      portal.open('1');
      final card = newCard();
      await card.refresh();
      final done = card.signedOut();
      expect(card.exists, isFalse);
      expect(card.name, isNull);
      expect(shown(card, student), isNull);
      portal.leave();
      await done;

      expect(vault.values, isEmpty);
      expect(card.exists, isFalse);
      expect(afterRestart().exists, isFalse);
    });

    test('works when the card was not opened in this run', () async {
      portal.open('1');
      await newCard().refresh();
      final card = afterRestart(signedIn: true);
      final done = card.signedOut();
      portal.leave();
      await done;
      expect(sources.asked, 0);
      expect(vault.values, isEmpty);
    });

    test('keeps what the student entered, out of sight', () async {
      portal.open('1');
      final card = newCard();
      await card.refresh();
      await card.setNumber(peopleSoft, peopleSoftId);
      await card.setName('Thandi');
      final done = card.signedOut();
      portal.leave();
      await done;
      expect(card.exists, isFalse);
      expect(vault.values.values.join(), isNot(contains(studentNumber)));

      portal.open('1');
      sources.offline();
      await card.refresh();
      expect(card.name, 'Thandi');
      expect(shown(card, peopleSoft), peopleSoftId);
      expect(shown(card, student), isNull);
    });

    test('an answer that arrives later is thrown away', () async {
      final answer = Completer<Set<String>>();
      portal.open('1');
      sources.fees = () => answer.future;
      final card = newCard();
      final asking = card.refresh();
      await pumpEventQueue();
      final done = card.signedOut();
      portal.leave();
      answer.complete({peopleSoftId});
      await Future.wait([asking, done]);
      expect(card.exists, isFalse);
      expect(shown(card, peopleSoft), isNull);
      expect(vault.values, isEmpty);
    });

    test('deleting takes everything of that account only', () async {
      portal.open('2', name: 'Sipho Other');
      final card = newCard();
      await card.open();
      await card.setNumber(peopleSoft, '7654321');
      portal.open('1');
      await card.open();
      await card.setNumber(peopleSoft, peopleSoftId);
      await card.setName('Thandi');
      expect(await card.find('1'), [
        'typed-in student numbers',
        'name on the student card',
      ]);

      await card.delete('1');
      expect(await card.find('1'), isEmpty);
      expect(await card.find('2'), ['typed-in student numbers']);
      expect(shown(card, peopleSoft), isNull);
    });

    test('deleting says so when the phone refuses', () async {
      portal.open('1');
      final card = newCard();
      await card.refresh();
      vault.refusesWrites = true;
      await expectLater(card.delete(), throwsA(anything));
    });
  });

  group('another account', () {
    test('never sees the first one', () async {
      portal.open('1');
      final card = newCard();
      await card.refresh();
      sources
        ..fees = (() async => {'7654321'})
        ..mail = () async => 'THRSIP002@myuct.ac.za';
      portal.open('2', name: 'Sipho Other');
      expect(shown(card, student), isNull);
      expect(card.name, 'Sipho Other');
      await card.refresh();
      expect(shown(card, student), 'THRSIP002');
      expect(shown(card, peopleSoft), '7654321');
      // The first one never signed out, but is gone from this phone too.
      expect(vault.values.values.join(), isNot(contains(studentNumber)));
    });

    test('does not get an answer meant for the first one', () async {
      final answer = Completer<Set<String>>();
      portal.open('1');
      sources.fees = () => answer.future;
      final card = newCard();
      final first = card.refresh();
      await pumpEventQueue();
      sources
        ..fees = (() async => {})
        ..mail = () async => 'THRSIP002@myuct.ac.za';
      portal.open('2', name: 'Sipho Other');
      final second = card.refresh();
      answer.complete({peopleSoftId});
      await Future.wait([first, second]);
      expect(shown(card, peopleSoft), isNull);
      expect(vault.values.values.join(), isNot(contains(peopleSoftId)));
    });
  });

  group('the photo', () {
    Future<Uint8List> picture(int width, int height) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const ui.Color(0xFF336699), .src);
      final image = await recorder.endRecording().toImage(width, height);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    }

    test('becomes a small square', () async {
      for (final (width, height) in [(1200, 900), (300, 2000), (40, 60)]) {
        final square = await squarePhoto(await picture(width, height));
        final codec = await ui.instantiateImageCodec(square);
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (288, 288));
      }
    });

    test('has to be a picture', () async {
      portal.open('1');
      final card = newCard();
      await card.open();
      await expectLater(
        card.setPhoto(utf8.encode('not a picture')),
        throwsFormatException,
      );
      expect(card.photo, isNull);
    });

    test('stays until the student removes it', () async {
      portal.open('1');
      final card = newCard();
      await card.refresh();
      expect(card.photo, isNull);
      expect(await card.find('1'), isEmpty);

      await card.setPhoto(await picture(500, 700));
      final chosen = card.photo;
      expect(chosen, isNotNull);
      await card.refresh(force: true);
      expect(card.photo, chosen);
      expect(await card.find('1'), ['student card photo']);

      final done = card.signedOut();
      portal.leave();
      await done;
      expect(card.photo, isNull);
      expect(await card.find('1'), ['student card photo']);

      portal.open('1');
      await card.open();
      expect(card.photo, chosen);
      await card.setPhoto(null);
      expect(card.photo, isNull);
      expect(vault.values.keys.where((key) => key.contains('photo')), isEmpty);
    });

    test('that came from Amathuba is gone at the next start', () async {
      // How the first Ridge with a card kept it.
      final scope = sha256.convert(utf8.encode('ridge-card|1'));
      final key = 'studentCard.photo.v1.$scope';
      String kept({required bool own, String? image}) =>
          jsonEncode({'own': own, 'image': image});
      final image = base64Encode(await picture(288, 288));

      portal.open('1');
      for (final old in [
        kept(own: false, image: image),
        // The student had chosen to show none.
        kept(own: true),
        'broken',
      ]) {
        vault.values[key] = old;
        final card = newCard();
        await card.open();
        expect(card.photo, isNull, reason: old);
        expect(vault.values, isNot(contains(key)), reason: old);
      }

      vault.values[key] = kept(own: true, image: image);
      final card = newCard();
      await card.open();
      expect(card.photo, isNotNull);
      expect(vault.values, contains(key));
    });
  });

  test('storage names nobody', () async {
    portal.open('1234');
    final card = newCard();
    await card.refresh();
    final names = [...vault.values.keys, ...preferences.getKeys()].join();
    for (final secret in [studentNumber, peopleSoftId, 'Thandiwe']) {
      expect(names, isNot(contains(secret)));
      expect(
        preferences.getKeys().map(preferences.get).join(),
        isNot(contains(secret)),
      );
    }
  });
}

class _FeesPortal extends StudentPortal {
  _FeesPortal(this.reply)
    : super(cookieReader: () async => '', cookieClearer: () async {});

  final Object? Function() reply;

  @override
  Future<dynamic> fees() async => reply();
}
