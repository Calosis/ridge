import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../data/amathuba/amathuba_exception.dart';
import '../transport/request_log.dart';

/// One page of a list, and where the one after it is. Null at the end.
typedef TrailPage<T> = ({List<T> items, String? next});

/// Reads a list whose pages each say where the next one is.
///
/// One after another, three pages take three times as long as one. So Ridge
/// remembers where the pages were, and while one is on its way it asks for the
/// one after it at the place it had the last time. That page only counts once
/// the one before has named the same place, so the list is the same as if it
/// had been read in turn, and so is the number of requests. When a place has
/// changed, one request was in vain, and the next time the pages are read in
/// turn again.
///
/// The places are in memory only, and gone with the sign-in: see [forget].
class PageTrail extends ChangeNotifier {
  List<String> _places = const [];
  bool _steady = true;
  int _run = 0;
  int _read = 0;

  /// Pages that are in. Goes back to none when the list is complete.
  int get read => _read;

  /// How many there are, as far as anybody knows by now.
  int get expected => math.max(_places.length, _read) + 1;

  void forget() {
    _run++;
    _read = 0;
    _places = const [];
    _steady = true;
  }

  Future<List<T>> walk<T>(
    String what,
    Future<TrailPage<T>> Function(String? place) load,
  ) async {
    final run = ++_run, before = _places;
    final items = <T>[], places = <String>[];
    final ahead = <String, Future<TrailPage<T>>>{};
    var steady = _steady;
    _read = 0;
    try {
      for (String? place; ;) {
        final coming = ahead.remove(place) ?? load(place);
        if (steady && places.length < before.length) {
          final next = before[places.length];
          // Nobody may ever need it, and then nobody asks how it went.
          ahead[next] = load(next)..ignore();
        }
        final page = await coming;
        items.addAll(page.items);
        final next = page.next;
        if (next == null || next.isEmpty) break;
        if (places.contains(next)) {
          throw AmathubaException.of(
            Trouble.noAnswer,
            detail: 'The list of $what does not end',
          );
        }
        if (places.length < before.length && before[places.length] != next) {
          steady = false;
        }
        places.add(next);
        place = next;
        if (run == _run) {
          _read = places.length;
          notifyListeners();
        }
      }
      if (run == _run) {
        _steady =
            places.length >= before.length &&
            listEquals(places.sublist(0, before.length), before);
        _places = places;
      }
      logAnswer(
        what,
        '${items.length} on ${places.length + 1} pages, '
        '${before.length + 1} the last time, '
        '${_steady ? 'same' : 'other'} places'
        '${places.isEmpty ? '' : ', like ${_shape(places.first)}'}',
      );
      return items;
    } finally {
      if (run == _run) _read = 0;
    }
  }

  /// What a place looks like, without saying where it is.
  static String _shape(String place) {
    final shape = place
        .replaceAll(RegExp('[A-Za-z]+'), 'x')
        .replaceAll(RegExp(r'\d+'), '#')
        .replaceAll(RegExp(r'[^x#/?&=.:_-]'), '*');
    return shape.length > 60 ? '${shape.substring(0, 60)}...' : shape;
  }
}
