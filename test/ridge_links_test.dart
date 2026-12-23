import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/app/ridge_links.dart';

void main() {
  test('A link survives being written and read', () {
    final link = RidgeLink.parse(
      RidgeLink(
        RidgePlace.schedule,
        id: 'a b&c',
        date: DateTime.utc(2026, 10, 20),
      ).toString(),
    )!;
    expect(link.place, RidgePlace.schedule);
    expect(link.id, 'a b&c');
    expect(link.date, DateTime.utc(2026, 10, 20));
    expect(
      const RidgeLink(RidgePlace.jammie).toString(),
      'ridge://open/jammie',
    );
  });

  test('Anything Ridge did not write is ignored', () {
    for (final value in [
      null,
      '',
      'today',
      'https://open/today',
      'ridge://close/today',
      'ridge://open',
      'ridge://open/',
      'ridge://open/today/more',
      'ridge://open/unknown',
      '::not a link::',
    ]) {
      expect(RidgeLink.parse(value), isNull, reason: '$value');
    }
  });

  test('A bad day or id is dropped and the place still opens', () {
    final link = RidgeLink.parse(
      'ridge://open/notices?date=soon&id=${'x' * 201}',
    )!;
    expect(link.place, RidgePlace.notices);
    expect(link.date, isNull);
    expect(link.id, isNull);
  });
}
