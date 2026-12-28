import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../personal/personal_calendar.dart';
import '../shuttles/shuttle_journeys.dart';
import '../shuttles/shuttle_places.dart';

/// Where a student leaves from on the day of an exam. They choose it, Ridge
/// does not look. It can be their home, so it stays on this phone, belongs to
/// one account and is gone when they sign out.
class ExamStart extends ChangeNotifier {
  ExamStart(this.preferences, this._personal) {
    _space = _personal.space;
    _place = _read();
    _personal.addListener(_moved);
    if (_place == null) _forget();
  }

  static const _key = 'exams.from';

  final SharedPreferences preferences;
  final PersonalCalendar _personal;
  late String _space;
  JourneyPlace? _place;

  /// Null until they choose one.
  JourneyPlace? get place => _place;

  Future<void> choose(JourneyPlace place) async {
    _place = place;
    notifyListeners();
    await preferences.setString(
      _key,
      jsonEncode({
        'of': _space,
        'id': place.id,
        'name': place.name,
        'detail': place.detail,
        'stop': ?place.stopId,
        if (place.point case final point?) ...{
          'latitude': point.latitude,
          'longitude': point.longitude,
        },
      }),
    );
  }

  JourneyPlace? _read() {
    try {
      if (jsonDecode(preferences.getString(_key) ?? 'null')
          case {
                'of': final String of,
                'id': final String id,
                'name': final String name,
                'detail': final String detail,
              } &&
              final Map<String, Object?> saved
          when of == _space) {
        return JourneyPlace(
          id: id,
          name: name,
          detail: detail,
          stopId: saved['stop'] as String?,
          point: switch ((saved['latitude'], saved['longitude'])) {
            (final num latitude, final num longitude) => ShuttlePoint(
              latitude.toDouble(),
              longitude.toDouble(),
            ),
            _ => null,
          },
        );
      }
    } catch (_) {
      // Damaged. They can choose again.
    }
    return null;
  }

  /// Somebody else is here now, or nobody.
  void _moved() {
    if (_personal.space == _space) return;
    _space = _personal.space;
    _place = null;
    _forget();
    notifyListeners();
  }

  void _forget() {
    if (preferences.containsKey(_key)) preferences.remove(_key);
  }

  @override
  void dispose() {
    _personal.removeListener(_moved);
    super.dispose();
  }
}
