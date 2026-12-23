import 'dart:async';

import '../../api/amathuba/amathuba_client.dart';
import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../api/transport/field_log.dart';
import '../../api/transport/reading.dart';
import '../../api/transport/request_log.dart';
import '../portal/student_models.dart';
import 'student_numbers.dart';

/// The student's own Amathuba account, as Amathuba describes it.
typedef AmathubaSelf = ({String userName, String name});

/// Where the numbers on the card come from. Ridge already makes each of these
/// requests elsewhere, with the student's own session.
class CardSources {
  CardSources(this.portal, {AmathubaClient? amathuba})
    : _amathuba = amathuba ?? AmathubaClient.instance;

  final StudentPortal portal;
  final AmathubaClient _amathuba;

  /// Every `EMPLID` in the answer about the student's fee account. Not only of
  /// its balances: there are none for a part of the year.
  Future<Set<String>> feeIds() async => numbersIn(await portal.fees());

  /// What UCT says about whose session this is, as far as it is certain.
  Future<Set<String>> sessionNumbers() async {
    final reply = await portal.contentJson('/campusm/sso/state');
    // The cookies can already be those of the next student.
    if (scalar(reply['personID']) != portal.personId) return const {};
    return {
      ...numbersIn(reply),
      ?StudentNumber.inStudentMail(scalar(reply['email'])),
    };
  }

  /// The values in a [reply] about the student that are one of the numbers:
  /// under a name UCT uses for the PeopleSoft ID, or in the form of a student
  /// number. Other digits stay out, whatever their length. `personID` is
  /// CampusM's own.
  static Set<String> numbersIn(Object? reply) => switch (reply) {
    final Map<dynamic, dynamic> fields => {
      for (final MapEntry(:key, :value) in fields.entries)
        if (value is Map || value is List)
          ...numbersIn(value)
        else if (_emplIdNames.contains(
              '$key'.toLowerCase().replaceAll(RegExp('[^a-z]'), ''),
            ) ||
            StudentNumber.of(scalar(value)) == StudentNumber.student)
          scalar(value),
    },
    final List<dynamic> items => {for (final item in items) ...numbersIn(item)},
    _ => const {},
  };

  static const _emplIdNames = {'emplid', 'peoplesoftid', 'peoplesoftemplid'};

  /// Asks the rest of what Ridge reads for a student once, so that [logFields]
  /// sees every answer when the card is opened. Does nothing without the log.
  Future<void> lookEverywhere() async {
    if (!requestLogging || _looked) return;
    _looked = true;

    Future<void> look(String name, Future<Object?> Function() ask) async {
      try {
        await ask();
      } on Object catch (error) {
        logAnswer(name, error);
      }
    }

    await look('results', () async {
      final terms = (await portal.terms())['terms'];
      if (terms is! List) return null;
      for (final term in terms.whereType<Map<dynamic, dynamic>>().take(3)) {
        await portal.grades(scalar(term['code']));
      }
      return null;
    });
    final now = DateTime.now();
    await look(
      'timetable',
      () => portal.timetable(
        now.subtract(const Duration(days: 120)),
        now.add(const Duration(days: 60)),
      ),
    );
    // The first step of the library's sign-in names its reader.
    await look(
      'library',
      () => portal.productJson(
        '/cmauth/almaprimo/token',
        query: {'productInstanceId': '2062'},
        secondary: true,
      ),
    );
  }

  static bool _looked = false;

  /// The address of the student's UCT mailbox. Throws a
  /// [MailConnectionRequired] when Outlook is not connected.
  Future<String> mailAddress() async {
    final client = OutlookClient(
      portal: portal,
      client: requestLogging ? MailFieldLog(keptBriefly()) : null,
    );
    try {
      return (await client.identity()).address;
    } on Object catch (error) {
      logAnswer('mail', error);
      rethrow;
    } finally {
      client.close();
    }
  }

  /// Null when Amathuba is not connected.
  Future<AmathubaSelf?> amathubaSelf() async {
    await _amathuba.restore();
    if (!_amathuba.connected) return null;

    final session = _amathuba.sessionRevision;
    final value = await _amathuba.lms(
      'GET',
      await _amathuba.lmsPath('lp', 'users/whoami'),
      expectedSession: session,
    );
    logFieldsOf('Amathuba', value);
    if (value is! Map) return null;
    return (
      userName: scalar(value['UniqueName']),
      name: '${scalar(value['FirstName'])} ${scalar(value['LastName'])}',
    );
  }
}
