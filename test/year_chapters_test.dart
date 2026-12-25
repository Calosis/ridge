import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ridge/data/campus_info/academic_dates.dart';
import 'package:ridge/data/campus_info/campus_sources.dart';
import 'package:ridge/data/campus_info/year_chapters.dart';
import 'package:ridge/features/campus_info/academic_pictures.dart';
import 'package:ridge/features/campus_info/year_chapter_card.dart';
import 'package:ridge/ui/landscape/posters/poster_painter.dart';
import 'package:ridge/ui/landscape/year/year_ground.dart';

import 'support/campus_info_fixtures.dart';

DateTime _day(int month, int day, [int year = 2027]) =>
    DateTime.utc(year, month, day);

void main() {
  late AcademicYear year;
  setUpAll(() async {
    final live = campusInfoLive(
      instead: {'academic-calendar': () => summerCalendar()},
    );
    await live.openAcademicYear();
    year = live.academicYear!;
  });

  group('The year in chapters', () {
    test('begins with what is on, and has each date once', () {
      final now = DateTime.utc(2026, 12, 25, 10);
      final chapters = YearChapter.of(year, now);
      expect(chapters.first.season!.kind, AcademicKind.vacation);
      expect(chapters.first.dates.map((date) => date.name), [
        'Christmas Day',
        'Day of Goodwill',
        'New Year’s Day',
        'Supplementary and deferred exams',
        'Results',
        'Orientation & registration',
      ]);
      final all = [
        for (final chapter in chapters) ...[?chapter.season, ...chapter.dates],
      ];
      expect(all.toSet(), hasLength(all.length));
      expect(
        all.toSet(),
        year.dates.where((date) => !date.last.isBefore(_day(12, 25, 2026))),
      );
      expect(
        chapters.map((chapter) => chapter.first),
        [...chapters.map((chapter) => chapter.first)]..sort(),
      );
    });

    test('still has the day that is today, until midnight', () {
      bool christmas(DateTime now) => YearChapter.of(year, now)
          .expand((chapter) => chapter.dates)
          .any((date) => date.name == 'Christmas Day');
      expect(christmas(DateTime.utc(2026, 12, 25, 23, 59)), isTrue);
      expect(christmas(DateTime.utc(2026, 12, 26)), isFalse);
      expect(
        YearChapter.of(year, _day(12, 26, 2026), earlier: true)
            .expand((chapter) => chapter.dates)
            .any((date) => date.name == 'Christmas Day'),
        isTrue,
      );
    });

    test('says where dates are missing, but not of what is over', () async {
      final live = campusInfoLive(
        instead: {
          // From December to April.
          'academic-calendar': () => http.Response.bytes(
            utf8.encode(
              academicPage([...summerMonths(), ...academicMonths().take(2)]),
            ),
            200,
          ),
        },
      );
      await live.openAcademicYear();
      final half = live.academicYear!;
      List<String> partly(DateTime now, {bool earlier = false}) => [
        for (final chapter in YearChapter.of(half, now, earlier: earlier))
          if (chapter.partly) chapter.season!.name,
      ];
      final now = DateTime.utc(2026, 12, 25, 10);
      expect(partly(now).first, '2nd quarter');
      expect(partly(now), contains('Mid-year vacation'));
      expect(partly(now, earlier: true), partly(now));
      expect(YearChapter.hasGaps(half, now), isTrue);
      expect(YearChapter.hasGaps(year, now), isFalse);
    });

    test('of one kind only stands together by its year', () {
      final chapters = YearChapter.of(
        year,
        DateTime.utc(2026, 12, 25),
        includes: (kind) => kind == AcademicKind.holiday,
      );
      expect(chapters.map((chapter) => chapter.season), [null, null]);
      expect(chapters.map((chapter) => chapter.first.year), [2026, 2027]);
      expect(chapters.first.dates, hasLength(2));
    });
  });

  test('Every day of the year is in the season that Cape Town has', () {
    for (final (month, day, season) in const [
      (1, 1, CapeSeason.summer),
      (3, 14, CapeSeason.summer),
      (3, 15, CapeSeason.autumn),
      (5, 31, CapeSeason.autumn),
      (6, 1, CapeSeason.winter),
      (8, 20, CapeSeason.winter),
      (8, 21, CapeSeason.spring),
      (11, 30, CapeSeason.spring),
      (12, 1, CapeSeason.summer),
      (12, 31, CapeSeason.summer),
    ]) {
      expect(CapeSeason.on(_day(month, day)), season, reason: '$day/$month');
    }
  });

  test('A quarter is on campus and a vacation outside', () {
    final places = {
      for (final date in year.dates)
        if (date.first.year == 2027 &&
            (date.kind == AcademicKind.quarter ||
                date.kind == AcademicKind.vacation))
          date.name: placeOf(date),
    };
    expect(places, {
      '1st quarter': (season: CapeSeason.summer, away: false),
      '1st vacation': (season: CapeSeason.autumn, away: true),
      '2nd quarter': (season: CapeSeason.autumn, away: false),
      'Mid-year vacation': (season: CapeSeason.winter, away: true),
      '3rd quarter': (season: CapeSeason.winter, away: false),
      'Mid-term vacation': (season: CapeSeason.spring, away: true),
      '4th quarter': (season: CapeSeason.spring, away: false),
    });
    expect(placeNow(year, _day(1, 3)).away, isTrue);
    expect(placeNow(year, _day(2, 20)).away, isFalse);
    expect(placeNow(null, _day(2, 20)).away, isFalse);
  });

  test('A public holiday has a picture that is true for its day', () {
    expect(
      {
        for (final name in const [
          'New Year’s Day',
          'Human Rights Day',
          'Good Friday',
          'Family Day',
          'Freedom Day',
          'Workers’ Day',
          'Youth Day',
          'National Women’s Day',
          'Heritage Day',
          'Day of Reconciliation',
          'Christmas Day',
          'Day of Goodwill',
          'Public holiday',
          'A day nobody has heard of',
        ])
          name: holidayPoster(name).name,
      },
      {
        'New Year’s Day': 'newYear',
        'Human Rights Day': 'holiday',
        'Good Friday': 'plain',
        'Family Day': 'picnic',
        'Freedom Day': 'flag',
        'Workers’ Day': 'tools',
        'Youth Day': 'holiday',
        'National Women’s Day': 'holiday',
        'Heritage Day': 'braai',
        'Day of Reconciliation': 'holiday',
        'Christmas Day': 'festive',
        'Day of Goodwill': 'festive',
        'Public holiday': 'plain',
        'A day nobody has heard of': 'holiday',
      },
    );
  });

  test('Every date has a picture, but not what is a chapter itself', () {
    for (final date in year.dates) {
      final chapter =
          date.kind == AcademicKind.quarter ||
          date.kind == AcademicKind.vacation;
      expect(posterOf(date), chapter ? isNull : isA<Poster>());
    }
  });

  test('Short stretches are counted in days, long ones in weeks', () {
    expect(lengthWords(9), '9 days');
    expect(lengthWords(20), '20 days');
    expect(lengthWords(21), '3 weeks');
    expect(lengthWords(40), '6 weeks');
  });
}
