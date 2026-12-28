import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/features/shuttles/timetables/day_parts.dart';

/// "06:30 07:05" as times of one day.
List<DateTime> _at(String times) => [
  for (final time in times.split(' '))
    DateTime.utc(
      2026,
      11,
      16,
      int.parse(time.substring(0, 2)),
      int.parse(time.substring(3)),
    ),
];

List<DateTime> _every(int minutes, {required String from, required int count}) {
  final first = _at(from).single;
  return [
    for (var i = 0; i < count; i++) first.add(Duration(minutes: minutes * i)),
  ];
}

void main() {
  test('a day has its parts in order, and only those with a bus', () {
    final parts = byDayPart(
      _at('00:15 03:59 04:00 11:59 12:00 17:59 18:00 23:50'),
      (at) => at,
    );
    expect(parts.map((part, times) => MapEntry(part.label, times.length)), {
      'After midnight': 2,
      'Morning': 2,
      'Afternoon': 2,
      'Evening': 2,
    });
    expect(byDayPart(_at('12:05 13:10'), (at) => at).keys, [DayPart.afternoon]);
  });

  group('A rhythm', () {
    test('is exact where every gap is the same', () {
      expect(dayRhythm(_every(10, from: '06:39', count: 9)), 'Every 10 min');
      expect(dayRhythm(_every(45, from: '18:27', count: 3)), 'Every 45 min');
      expect(dayRhythm(_every(120, from: '08:00', count: 4)), 'Every 2 hr');
      expect(
        dayRhythm(_every(60, from: '09:05', count: 8)),
        'Every hour, at 5 past',
      );
      expect(
        dayRhythm(_every(60, from: '09:00', count: 3)),
        'Every hour, on the hour',
      );
      expect(
        dayRhythm(_every(60, from: '09:30', count: 3)),
        'Every hour, at half past',
      );
    });

    test('says from when and until when it holds', () {
      expect(
        dayRhythm(_at('12:01 12:21 12:41 13:01 13:21 14:02')),
        'Every 20 min until 13:21',
      );
      expect(
        dayRhythm(_at('18:09 18:39 19:24 20:09 20:54 21:39')),
        'Every 45 min from 18:39',
      );
      expect(
        dayRhythm(_at('12:00 12:05 12:25 12:45 13:05 13:25 13:35')),
        'Every 20 min from 12:05 to 13:25',
      );
    });

    test('is about right only when no gap is far from it', () {
      // UCT's afternoon from Claremont in the vacation of December 2026.
      expect(
        dayRhythm(_at('12:05 13:10 14:05 15:05 16:05 17:00')),
        'About every hour',
      );
      expect(dayRhythm(_at('08:00 08:14 08:30 08:45')), 'About every 15 min');
    });

    test('is not claimed when there is none', () {
      // Its morning, with 35 to 60 minutes in between.
      expect(
        dayRhythm(_at('06:30 07:05 07:45 08:25 09:05 10:05 11:05')),
        isNull,
      );
      expect(dayRhythm(_at('08:00 08:10 10:00')), isNull);
      // Two buses are no rhythm.
      expect(dayRhythm(_at('08:00 08:10')), isNull);
      expect(dayRhythm(_at('08:00')), isNull);
      expect(dayRhythm(const []), isNull);
      // Nor is the same time twice.
      expect(dayRhythm(_at('08:00 08:00 08:10')), isNull);
    });
  });

  test('columns keep their minute where the room allows it', () {
    int columns(int every, int fit) =>
        dayColumns(_every(every, from: '06:39', count: 40), fit);
    expect(columns(10, 6), 6);
    expect(columns(10, 5), 3);
    expect(columns(12, 6), 5);
    expect(columns(15, 6), 4);
    expect(columns(15, 3), 3);
    expect(columns(20, 6), 3);
    expect(columns(30, 6), 4);
    expect(columns(60, 6), 4);
    // Nothing regular.
    final vacation = _at('06:30 07:05 07:45 08:25 09:05 10:05 11:05 12:05');
    expect(dayColumns(vacation, 6), 4);
    expect(dayColumns(vacation, 3), 3);
    // Very large text.
    expect(dayColumns(vacation, 2), 2);
    expect(dayColumns(vacation, 1), 1);
    expect(dayColumns(const [], 5), 4);
  });
}
