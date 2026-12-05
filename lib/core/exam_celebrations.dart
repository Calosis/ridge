import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/portal/student_portal.dart';
import '../data/exams/exam_details.dart';
import '../data/portal/student_models.dart';

/// A local, account-scoped receipt for each completed exam's first opening.
/// Keys contain a digest, never a student number, subject, venue or seat.
class ExamCelebrations {
  ExamCelebrations(this.preferences, this.portal);

  final SharedPreferences preferences;
  final StudentPortal portal;
  final Set<String> _pending = {};

  Future<bool> claim(StudentEvent event, DateTime instant) async {
    final owner = portal.personId;
    final generation = portal.generation;
    if (!portal.authenticated ||
        owner == null ||
        owner.isEmpty ||
        !isExamComplete(event, instant)) {
      return false;
    }

    final identity = jsonEncode([
      owner,
      event.courseCode.isEmpty
          ? event.title.trim()
          : event.courseCode.toUpperCase(),
      ExamDetails(event).paper?.toLowerCase() ?? '',
      event.start!.toUtc().toIso8601String(),
    ]);
    final key = 'examCelebration.v1.${sha256.convert(utf8.encode(identity))}';
    if (!_pending.add(key)) return false;

    try {
      if (preferences.getBool(key) == true) return false;
      final saved = await preferences.setBool(key, true);
      return saved &&
          portal.authenticated &&
          portal.personId == owner &&
          portal.generation == generation;
    } catch (_) {
      // Without a saved receipt, skip the effect rather than replaying it.
      return false;
    } finally {
      _pending.remove(key);
    }
  }
}
