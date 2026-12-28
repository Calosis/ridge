import 'dart:convert';

import 'package:http/testing.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/live/live_storage.dart';

import 'campus_info_fixtures.dart';

/// UCT's academic pages as they stand in the summer vacation, read a moment
/// before [at] on the campus clock: no lectures from 19 December 2026 to
/// 7 February 2027, with public holidays, supplementary exams, results and
/// registration in between. Nothing is asked of the network.
Future<LiveData> summerYearLive({required DateTime at}) async {
  final storage = LiveStorage.memory();
  final instant = at.subtract(const Duration(hours: 2));
  for (final (source, bytes) in [
    (termsSource, utf8.encode(termsPage())),
    (academicDaysSource, summerCalendar().bodyBytes),
  ]) {
    await storage.write(
      source.id,
      SavedReply(
        address: source.uri,
        checkedAt: instant.subtract(const Duration(minutes: 5)),
        bytes: bytes,
      ),
    );
  }
  return LiveData(
    storage: storage,
    client: MockClient((_) async => throw Exception('No connection')),
    now: () => instant,
  );
}
