import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/documents/public_documents.dart';
import '../../api/transport/public_http_client.dart';
import '../../api/transport/request_log.dart';
import '../trouble.dart';
import 'pdf/pdf_file.dart';
import 'pdf/timetable_pdf.dart';
import 'shuttle_advice.dart';
import 'shuttle_editions.dart';
import 'shuttle_stops.dart';
import 'shuttle_timetable.dart';

/// A PDF that Ridge has opened, and the times in it. Without [tabs] it was not
/// understood, for [reason].
@immutable
class ShuttlePdf {
  const ShuttlePdf({
    required this.sheet,
    required this.readAt,
    required this.tabs,
    this.ends = const {},
    this.reason,
  });

  factory ShuttlePdf.fromJson(Map<String, dynamic> json) => ShuttlePdf(
    sheet: (
      title: json['title'] as String,
      numbers: (json['numbers'] as List).cast<String>().toSet(),
      dates: ShuttleServicePeriod.fromJson(
        (json['dates'] as Map).cast<String, dynamic>(),
      ),
      link: Uri.parse(json['link'] as String),
    ),
    readAt: DateTime.parse(json['readAt'] as String),
    tabs: [
      for (final tab in json['tabs'] as List)
        Timetable.fromJson((tab as Map).cast<String, dynamic>()),
    ],
    ends: (json['ends'] as List).cast<String>().toSet(),
    reason: json['reason'] as String?,
  );

  /// As UCT's page had it when the file was read. The times count for these
  /// dates and this route only, since that is what they were checked against.
  final JammieSheet sheet;
  final DateTime readAt;
  final List<Timetable> tabs;

  /// See [ShuttleRoute.ends].
  final Set<String> ends;

  /// For tests and logs. No student sees it.
  final String? reason;

  Map<String, dynamic> toJson() => {
    'title': sheet.title,
    'numbers': sheet.numbers.toList(),
    'dates': sheet.dates.toJson(),
    'link': '${sheet.link}',
    'readAt': readAt.toIso8601String(),
    'tabs': [for (final tab in tabs) tab.toJson()],
    'ends': ends.toList(),
    'reason': ?reason,
  };

  bool isOf(JammieSheet other) =>
      sheet.link == other.link &&
      sheet.dates == other.dates &&
      setEquals(sheet.numbers, other.numbers);
}

/// The timetables that UCT publishes as PDFs: fetches them, reads the times and
/// keeps those on the phone. See [TimetablePdf] for what it takes.
class ShuttlePdfs {
  ShuttlePdfs({
    required this.preferences,
    http.Client? client,
    required this.now,
  }) : _documents = PublicDocuments(client: client);

  final SharedPreferences preferences;
  final DateTime Function() now;
  final PublicDocuments _documents;

  /// What UCT's page lists, or did when it was last read.
  List<JammieSheet> get sheets => _sheets;
  List<JammieSheet> _sheets = const [];
  Map<Uri, ShuttlePdf> _read = {};
  bool _closed = false;

  /// Count up when the reader learns something, so that every PDF is read
  /// again. Kept is what was understood, and not the file.
  static const _saved = 'shuttlePdfs:v2';

  /// A file can change at the same address, so it is asked for again a day
  /// later, or sooner when the student wants to know.
  static const _freshFor = Duration(days: 1);
  static const _freshWhenAsked = Duration(minutes: 10);

  /// UCT's have 60 kB.
  static const _maxBytes = 2 * 1000 * 1000;
  static const _together = 2;

  /// A page with more than this is not a list of timetables.
  static const _most = 30;

  void load() {
    final saved = preferences.getString(_saved);
    if (saved == null) return;

    try {
      final pdfs = [
        for (final pdf in jsonDecode(saved) as List)
          ShuttlePdf.fromJson((pdf as Map).cast<String, dynamic>()),
      ];
      _read = {for (final pdf in pdfs) pdf.sheet.link: pdf};
      _sheets = [for (final pdf in pdfs) pdf.sheet];
    } catch (_) {
      // From another version of Ridge, or damaged. They are read again.
    }
  }

  /// Whatever UCT's page no longer links to is no longer published.
  void list(List<JammieSheet> sheets) {
    _sheets = sheets.take(_most).toList();
  }

  /// How far ahead the times are fetched: as far as any page looks for the next
  /// bus, and some days without a network.
  static const _ahead = 14;

  /// The PDFs to fetch now: those that count on one of the coming days, given
  /// the timetables in [base]. While UCT's sheets cover those there are none.
  List<JammieSheet> due(List<ShuttleRoute> base, {required bool asked}) {
    final today = _campusDay;
    final limit = asked ? _freshWhenAsked : _freshFor;
    bool counts(JammieSheet sheet) {
      final route = _routeOf(sheet, base);
      for (var ahead = 0; ahead <= _ahead; ahead++) {
        final day = today.add(Duration(days: ahead));
        if (!sheet.dates.contains(day)) continue;
        final own = route?.datesOn(day);
        if (own == null ||
            !own.contains(day) ||
            sheet.dates.start.isAfter(own.start)) {
          return true;
        }
      }
      return false;
    }

    bool isFresh(JammieSheet sheet) {
      final pdf = _read[sheet.link];
      return pdf != null &&
          pdf.isOf(sheet) &&
          now().difference(pdf.readAt) < limit;
    }

    return [
      for (final sheet in _sheets)
        if (_isSingle(sheet) && !isFresh(sheet) && counts(sheet)) sheet,
    ];
  }

  static ShuttleRoute? _routeOf(JammieSheet sheet, List<ShuttleRoute> base) =>
      base
          .where((route) => _numbersOf(route).any(sheet.numbers.contains))
          .firstOrNull;

  static Set<String> _numbersOf(ShuttleRoute route) =>
      jammieNumbers(route.number.replaceAll(' ', ''));

  /// Two files for the same route and days are half of a timetable each, or one
  /// too many. Either way nobody can say which one counts.
  bool _isSingle(JammieSheet sheet) =>
      _sheets
          .where(
            (other) =>
                other.dates == sheet.dates &&
                other.numbers.any(sheet.numbers.contains),
          )
          .length ==
      1;

  DateTime get _campusDay =>
      shuttleDay(now().toUtc().add(const Duration(hours: 2)));

  /// Fetches and reads what is [due]. Returns what stood in the way, if
  /// anything did; the times from before then stay as they are.
  ///
  /// The timetables in [base] may have a stop that the reader does not know.
  Future<Object?> refresh(
    List<ShuttleRoute> base, {
    required bool asked,
    required void Function() onChange,
  }) async {
    final todo = due(base, asked: asked);
    final stops = _stopsIn(base);
    Object? trouble;
    var next = 0;
    Future<void> work() async {
      while (!_closed && next < todo.length) {
        final sheet = todo[next++];
        try {
          final pdf = await _fetch(sheet, stops);
          if (_closed) return;
          _read[sheet.link] = pdf;
          onChange();
        } catch (error) {
          trouble = error;
          logAnswer('shuttles.pdf', error);
        }
      }
    }

    await Future.wait([for (var i = 0; i < _together; i++) work()]);
    if (_closed) return trouble;

    // In the order of the page, which is the one after the next start too.
    final kept = {for (final sheet in _sheets) sheet.link: ?_read[sheet.link]};
    if (todo.isNotEmpty || kept.length != _read.length) {
      _read = kept;
      await preferences.setString(
        _saved,
        jsonEncode([for (final pdf in kept.values) pdf.toJson()]),
      );
    }
    return trouble;
  }

  Future<ShuttlePdf> _fetch(JammieSheet sheet, Set<String> stops) async {
    TimetablePdf? times;
    String? reason;
    try {
      final document = await _documents.read(
        sheet.link,
        onProgress: (progress) {
          if (progress.here > _maxBytes || (progress.all ?? 0) > _maxBytes) {
            throw TooBigException(_maxBytes, '${sheet.link}');
          }
        },
      );
      (times, reason) = await compute(_readPdf, (
        bytes: document.bytes,
        claim: (numbers: sheet.numbers, dates: sheet.dates, stops: stops),
      ));
    } on FormatException catch (error) {
      // Whatever is wrong with the file, it is UCT's timetable now, and the
      // times from the one before it no longer hold.
      reason = error.message;
    } on NotADocument {
      reason = 'not a file';
    } on Trouble catch (trouble) {
      if (trouble != Trouble.gone) rethrow;
      reason = 'no longer there';
    }
    if (reason != null) logAnswer('shuttles.pdf', reason);
    return ShuttlePdf(
      sheet: sheet,
      readAt: now(),
      tabs: times?.tabs ?? const [],
      ends: times?.ends ?? const {},
      reason: reason,
    );
  }

  /// [base], each with the PDFs that UCT has for it, and after them the routes
  /// that only have a PDF, read or not. Those get the id that [idOf] knows for
  /// their numbers.
  List<ShuttleRoute> addTo(
    List<ShuttleRoute> base, {
    required String? Function(Set<String> numbers) idOf,
  }) {
    if (_sheets.isEmpty) return base;

    final today = _campusDay;
    final editions = <String, List<ShuttleRoute>>{};
    final alone = <ShuttleRoute>[];
    for (final sheet in _sheets) {
      var route = _routeOf(sheet, base);
      // A route of the sheets with two PDFs for the same days, one for each of
      // its numbers, is two routes on those days.
      if (editions[route?.id]?.any(
            (other) =>
                _overlap(other.dates!, sheet.dates) &&
                !setEquals(jammieNumbers(other.number), sheet.numbers),
          ) ??
          false) {
        route = null;
      }
      final edition = _edition(sheet, route, (numbers) {
        final id = idOf(numbers);
        final taken = alone.any(
          (other) =>
              other.id == id && !setEquals(_numbersOf(other), sheet.numbers),
        );
        return taken ? null : id;
      });
      if (route != null) {
        (editions[route.id] ??= []).add(edition);
      } else if (!sheet.dates.end.isBefore(today)) {
        final index = alone.indexWhere((other) => other.id == edition.id);
        if (index < 0) {
          alone.add(edition);
        } else {
          alone[index] = alone[index].withEditions([
            ...alone[index].editions,
            edition,
          ]);
        }
      }
    }
    return [
      for (final route in base)
        switch (editions[route.id]) {
          null => route,
          final mine => route.withEditions(mine),
        },
      ...alone,
    ];
  }

  static bool _overlap(ShuttleServicePeriod a, ShuttleServicePeriod b) =>
      !a.end.isBefore(b.start) && !b.end.isBefore(a.start);

  ShuttleRoute _edition(
    JammieSheet sheet,
    ShuttleRoute? base,
    String? Function(Set<String> numbers) idOf,
  ) {
    final pdf = _read[sheet.link];
    final sorted = sheet.numbers.toList()
      ..sort((a, b) => _number(a).compareTo(_number(b)));
    final same = base != null && setEquals(_numbersOf(base), sheet.numbers);
    return ShuttleRoute(
      id: base?.id ?? idOf(sheet.numbers) ?? 'uct-${sorted.join('-')}',
      number: same ? base.number : sorted.join('/'),
      name: same
          ? base.name
          : sheet.title.replaceFirst(RegExp('^[^:]*: *'), ''),
      notice: '',
      sourceUrl: '${sheet.link}',
      tabs: pdf != null && pdf.isOf(sheet) && _isSingle(sheet)
          ? pdf.tabs
          : const [],
      checkedAt: pdf?.readAt,
      dates: sheet.dates,
      ends: pdf?.ends ?? const {},
    );
  }

  static int _number(String text) =>
      int.parse(RegExp(r'\d+').firstMatch(text)![0]!);

  /// What Ridge made of each PDF on the page, for tests.
  List<ShuttlePdf> get opened => [
    for (final sheet in _sheets) ?_read[sheet.link],
  ];

  void close() {
    _closed = true;
    _documents.close();
  }
}

(TimetablePdf?, String?) _readPdf(
  ({Uint8List bytes, TimetablePdfClaim claim}) job,
) {
  try {
    return (TimetablePdf.read(job.bytes, job.claim), null);
  } on PdfRefused catch (refused) {
    return (null, refused.message);
  } catch (error) {
    // Nothing in a file may do more than have it refused.
    return (null, '${error.runtimeType}');
  }
}

Set<String> _stopsIn(List<ShuttleRoute> routes) => {
  for (final route in routes)
    for (final table in route.tabs)
      for (final section in table.sections)
        for (final column in section.stopColumns)
          shuttleStopId(section.headers[column]),
};
