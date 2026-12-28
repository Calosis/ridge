import 'package:ridge/api/maps/map_service.dart';
import 'package:ridge/data/campus/building_source.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/exams/exam_release.dart';
import 'package:ridge/data/clubs/club_sources.dart';
import 'package:ridge/data/live/live.dart';
import 'package:ridge/data/practical/practical_sources.dart';
import 'package:ridge/data/status/status_sources.dart';
import 'package:ridge/data/start/start_sources.dart';
import 'package:ridge/features/shuttles/jammie_notes.dart';

/// Every source Ridge reads, for the checks that go over all of them. A new
/// `const x = LiveSource(...)` belongs in its feature's list or in this one;
/// `test/live_sources_test.dart` notices when it is in neither.
const allLiveSources = <LiveSource<Object>>[
  ...campusInfoSources,
  ...practicalSources,
  ...clubSources,
  ...examSources,
  ...startSources,
  ...statusSources,
  buildingDirectory,
  publicHolidays,
  jammieAdvice,
  mapService,
];
