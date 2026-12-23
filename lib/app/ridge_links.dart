import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Where something outside Ridge can lead: a home-screen widget, a
/// notification or a launcher shortcut.
enum RidgePlace {
  today,
  schedule,
  amathuba,
  hub,
  campus,
  jammie,
  exams(session: true),
  mail(session: true),
  notices(session: true);

  const RidgePlace({this.session = false});

  /// Shows a student's own information, so it waits for a saved session.
  final bool session;
}

/// One tap from outside, written as `ridge://open/<place>?date=2026-10-20`.
///
/// A link says where to go and nothing about what is there. Titles, names and
/// messages never travel in one.
@immutable
class RidgeLink {
  const RidgeLink(this.place, {this.id, this.date});

  final RidgePlace place;

  /// The item to show there, when the place knows how.
  final String? id;

  /// The campus day to show.
  final DateTime? date;

  /// Null for anything that is not a link Ridge made.
  static RidgeLink? parse(String? value) {
    final uri = value == null ? null : Uri.tryParse(value);
    if (uri == null || uri.scheme != 'ridge' || uri.host != 'open') return null;

    final place = uri.pathSegments.length == 1
        ? RidgePlace.values.asNameMap()[uri.pathSegments.single]
        : null;
    if (place == null) return null;

    final id = uri.queryParameters['id'];
    final day = DateTime.tryParse(uri.queryParameters['date'] ?? '');
    return RidgeLink(
      place,
      id: id == null || id.isEmpty || id.length > 200 ? null : id,
      date: day == null ? null : DateTime.utc(day.year, day.month, day.day),
    );
  }

  @override
  String toString() => Uri(
    scheme: 'ridge',
    host: 'open',
    path: '/${place.name}',
    queryParameters: id == null && date == null
        ? null
        : {
            'id': ?id,
            if (date case final date?)
              'date': date.toIso8601String().substring(0, 10),
          },
  ).toString();
}

/// The native side of links. It answers `initialLink` once with the link that
/// started the app, and calls `openLink` for every tap after that.
class RidgeLinks {
  static const channel = MethodChannel('ridge/links');

  void listen(ValueChanged<RidgeLink> onLink) =>
      channel.setMethodCallHandler((call) async {
        if (call.method != 'openLink') return;

        final link = RidgeLink.parse(call.arguments as String?);
        if (link != null) onLink(link);
      });

  Future<RidgeLink?> initial() async {
    try {
      return RidgeLink.parse(await channel.invokeMethod<String>('initialLink'));
    } on MissingPluginException {
      return null; // Not every platform can start Ridge from a link.
    } on PlatformException {
      return null; // The app is still useful when routing fails.
    }
  }

  void dispose() => channel.setMethodCallHandler(null);
}
