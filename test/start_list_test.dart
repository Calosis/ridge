import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/personal/personal_calendar.dart';
import 'package:ridge/data/start/start_list.dart';
import 'package:ridge/data/start/start_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/personal_fixture.dart';
import 'support/start_fixtures.dart';

void main() {
  late SharedPreferences preferences;
  late PersonalPortal portal;
  late PersonalCalendar personal;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    portal = PersonalPortal();
    personal = PersonalCalendar(preferences, portal);
  });

  StartList open() => StartList(preferences, personal);

  test('from July on it is about the next year', () {
    expect(startYear(DateTime.utc(2026, 6, 30)), 2026);
    expect(startYear(DateTime.utc(2026, 12, 28)), 2027);
    expect(startYear(DateTime.utc(2027, 2, 10)), 2027);
  });

  test('what is ticked is there after a restart', () async {
    final list = open();
    var told = 0;
    list.addListener(() => told++);
    await list.setWho(2027, scienceFirstYear);
    await list.tick(2027, StartTask.fees, done: true);
    await list.tick(2027, StartTask.wifi, done: true);
    await list.tick(2027, StartTask.wifi, done: false);
    await list.skip(2027, StartTask.parking, skipped: true);
    expect(told, 5);

    final again = open();
    expect(again.who(2027), scienceFirstYear);
    expect(again.done(2027), {StartTask.fees});
    expect(again.skipped(2027), {StartTask.parking});
  });

  test('something is done or left out, never both', () async {
    final list = open();
    await list.skip(2027, StartTask.card, skipped: true);
    await list.tick(2027, StartTask.card, done: true);
    expect(list.skipped(2027), isEmpty);
    await list.skip(2027, StartTask.card, skipped: true);
    expect(list.done(2027), isEmpty);
  });

  test('another year starts with an empty list', () async {
    final list = open();
    await list.setWho(2027, scienceFirstYear);
    await list.tick(2027, StartTask.fees, done: true);
    await list.putAway(2027, away: true);

    expect(list.who(2028), isNull);
    expect(list.done(2028), isEmpty);
    expect(list.isAway(2028), isFalse);

    await list.setWho(2028, commerceReturning);
    expect(open().done(2028), isEmpty);
  });

  test('saying who they are keeps what is ticked and shows it again', () async {
    final list = open();
    await list.setWho(2027, scienceFirstYear);
    await list.tick(2027, StartTask.fees, done: true);
    await list.putAway(2027, away: true);
    await list.setWho(2027, commerceReturning);
    expect(list.done(2027), {StartTask.fees});
    expect(list.isAway(2027), isFalse);
  });

  test('a file that was damaged is an empty list', () async {
    await preferences.setString(StartList.keyOf(personal.space), '{"year": ');
    expect(open().who(2027), isNull);
    await preferences.setString(
      StartList.keyOf(personal.space),
      '{"year": 2027, "who": {"faculty": "alchemy"}, "done": ["fees", "x"]}',
    );
    final list = open();
    expect(list.who(2027), isNull);
    expect(list.done(2027), {StartTask.fees});
  });

  group('whose list it is', () {
    test('a visitor’s goes on with the account they sign in to', () async {
      final list = open();
      await list.setWho(2027, scienceFirstYear);
      await list.tick(2027, StartTask.fees, done: true);

      portal.signIn('example student');
      expect(list.who(2027), scienceFirstYear);
      expect(list.done(2027), {StartTask.fees});
      expect(await list.find('example student'), hasLength(1));
      expect(
        preferences.containsKey(StartList.keyOf(PersonalCalendar.visitor)),
        isFalse,
      );
    });

    test('but not when the account has one for this year', () async {
      portal.signIn('example student');
      final list = open();
      await list.setWho(2027, commerceReturning);
      portal.leave();
      personal.signedOut();
      expect(list.who(2027), isNull, reason: 'hidden after signing out');

      await list.setWho(2027, scienceFirstYear);
      portal.signIn('example student');
      expect(list.who(2027), commerceReturning);
    });

    test('another student never sees it', () async {
      portal.signIn('example student');
      final list = open();
      await list.setWho(2027, scienceFirstYear);
      portal.leave();
      personal.signedOut();
      portal.signIn('another student');
      expect(list.who(2027), isNull);
      portal.leave();
      personal.signedOut();
      portal.signIn('example student');
      expect(list.who(2027), scienceFirstYear);
    });

    test('deleting takes it off the phone, and no other one', () async {
      portal.signIn('another student');
      final list = open();
      await list.setWho(2027, commerceReturning);
      portal.leave();
      personal.signedOut();
      portal.signIn('example student');
      await list.setWho(2027, scienceFirstYear);

      expect(await list.find(), ['list for the start of the year']);
      await list.delete();
      expect(list.who(2027), isNull);
      expect(await list.find(), isEmpty);
      expect(await list.find('another student'), hasLength(1));
      await list.delete('another student');
      expect(await list.find('another student'), isEmpty);
    });
  });
}
