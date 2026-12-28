import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../app/campus_store.dart';
import '../../../core/campus_clock.dart';
import '../../../core/home_widgets/coursework_feed.dart';
import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/campus/building.dart';
import '../../../data/portal/student_models.dart' show uctTime;
import '../../../data/shuttles/shuttle_departures.dart';
import '../../../data/shuttles/shuttle_timetable.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_navigation.dart';
import '../../amathuba/amathuba_page.dart';
import '../../amathuba/course_labels.dart';
import '../../amathuba/courses/amathuba_course_page.dart';
import '../../amathuba/courses/course_cover.dart';
import '../../amathuba/known_courses.dart';
import '../../campus/live_campus_page.dart';
import '../../campus/places_page.dart';
import '../../hub/hub_services.dart';
import '../../mail/mail_glance.dart';
import '../../search/campus_destinations.dart';
import '../../shuttles/next_jammie.dart';
import '../../shuttles/shuttles_page.dart';
import '../today_plan.dart' show campusDaysBetween;
import 'today_shelf.dart';

/// What is new behind a pin, in a word or two. [count] says it on an icon.
typedef PinFact = ({String text, String? count});

/// What stands for a pin: an icon, or paint for what is the student's own.
sealed class PinPicture {
  const PinPicture();
}

class PinIcon extends PinPicture {
  const PinIcon(this.icon, this.hue);

  final IconData icon;

  /// Null for Campus Protection, which is always the signal colour.
  final RidgeHue? hue;
}

class PinCourse extends PinPicture {
  const PinCourse(this.seed);

  /// The course code, or the name of a site without one.
  final String seed;
}

class PinRoute extends PinPicture {
  const PinRoute(this.number);

  final String number;
}

typedef PinOpener = void Function(BuildContext context, PinPlace from);

/// Where a pin was tapped.
typedef PinPlace = ({Object tag, ValueChanged<int>? onNavigate});

/// A pin that leads somewhere right now, ready to be drawn.
@immutable
class PinFace {
  const PinFace({
    required this.pin,
    required this.title,
    required this.picture,
    required this.open,
    this.short,
    this.code = '',
    this.detail,
    this.fact,
    this.external = false,
  });

  final TodayPin pin;
  final String title;

  /// Fits under a picture. The same as [title] when that is short enough.
  final String? short;

  /// A course's code: its other name.
  final String code;

  /// Tells it apart in a list.
  final String? detail;
  final PinPicture picture;
  final PinFact? fact;

  /// Leaves Ridge for a browser or another app.
  final bool external;
  final PinOpener open;

  /// Stands on Today as a tile in its own colour.
  bool get painted => picture is! PinIcon;

  /// What a tile says over the name, the longest first.
  List<String> get marks => switch (picture) {
    PinRoute(:final number) => ['Route $number', number],
    _ => [if (code.isNotEmpty) code],
  };

  /// Everything about it, for a screen reader.
  String get spoken => [
    title,
    ?marks.firstOrNull,
    ?fact?.text,
    if (external) 'opens outside Ridge',
  ].join(', ');
}

/// Everything a pin can lead to, looked up once for a whole shelf or list.
class PinFaces {
  PinFaces(this.store, this.now);

  final CampusStore store;

  /// Campus time.
  final DateTime now;

  static const _amathubaTab = 4;

  /// What the facts and the names on a shelf depend on.
  static Listenable changes(CampusStore store) => Listenable.merge([
    TodayShelf.of(store),
    store,
    store.content,
    store.studentPortal,
    MailGlance.of(store.studentPortal),
    CourseworkFeed.instance,
  ]);

  late final _pages = {
    for (final page in campusDestinations(store, now: now)) page.id: page,
  };
  late final _courses = {
    for (final course in KnownCourses.instance.all ?? const <AmathubaCourse>[])
      course.id: course,
  };
  late final _routes = {
    for (final route in store.routes) route.favoriteId: route,
  };

  /// Null when there is nothing behind [pin] now: UCT took the service away,
  /// the route no longer runs, Amathuba does not list the course any more.
  PinFace? of(TodayPin pin) => switch (pin.kind) {
    PinKind.page => switch (_page(pin.id)) {
      final page? => ofPage(page, pin),
      null => null,
    },
    PinKind.course =>
      _courses.isNotEmpty && !_courses.containsKey(pin.id)
          ? null
          : ofCourse(_courses[pin.id] ?? pin.course!, pin),
    PinKind.route => switch (_routes[pin.id]) {
      final route? => ofRoute(route),
      null => null,
    },
    PinKind.place => _place(pin),
    null => null,
  };

  CampusDestination? _page(String id) {
    if (_pages[id] case final page?) return page;
    // The Hub knew some services by UCT's own number before Ridge had a name
    // for them.
    final number = hubService(store.content, id)?.featureId;
    if (number == null) return null;
    final named = hubServices
        .where((service) => service.feature(store.content)?.id == number)
        .firstOrNull;
    return _pages[named?.id];
  }

  PinFace ofPage(CampusDestination page, [TodayPin? pin]) {
    final service = hubServices
        .where((service) => service.id == page.id)
        .firstOrNull;
    return PinFace(
      pin: pin ?? TodayPin.page(page.id, title: page.title),
      title: page.title,
      short: service?.shortTitle,
      detail: store.personal.isVisitor && (service?.needsUct ?? false)
          ? 'UCT sign-in'
          : page.detail,
      picture: PinIcon(page.icon, page.hue),
      external: page.external,
      fact: page.id == 'Mail' ? _unread() : null,
      open: (context, from) {
        final select = from.onNavigate;
        // The dock already has a page for it.
        page.id == 'Amathuba' && select != null
            ? select(_amathubaTab)
            : unawaited(page.open(context));
      },
    );
  }

  PinFace ofCourse(AmathubaCourse course, [TodayPin? pin]) {
    final code = learningCourseCode(course);
    return PinFace(
      pin: pin ?? TodayShelf.of(store).courseOf(course),
      title: learningCourseTitle(course),
      code: code,
      detail: [
        if (code.isNotEmpty) code,
        if (course.year case final year? when year != now.year) '$year',
      ].join(' · '),
      picture: PinCourse(courseSeed(course)),
      fact: _due(course),
      open: (context, from) => unawaited(_openCourse(context, course, from)),
    );
  }

  PinFace ofRoute(ShuttleRoute route) => PinFace(
    pin: TodayPin(PinKind.route, route.favoriteId, title: route.name),
    title: route.name,
    detail: 'Jammie route ${route.number}',
    picture: PinRoute(route.number),
    fact: _next(route),
    open: (context, _) => openRoute(context, route, store),
  );

  PinFace ofBuilding(Building building) => PinFace(
    pin: TodayPin(PinKind.place, building.id, title: building.name),
    title: building.name,
    detail: building.campus,
    picture: _pin,
    open: (context, _) => unawaited(showBuilding(context, store, building)),
  );

  /// [id] is a place on UCT's map.
  PinFace ofPosition(String id, String name, {String? campus}) => PinFace(
    pin: TodayPin(PinKind.place, 'position:$id', title: name),
    title: name,
    detail: campus,
    picture: _pin,
    open: (context, _) => unawaited(
      ridgePush(context, LiveCampusPage(store: store, initialPosition: id)),
    ),
  );

  static const _pin = PinIcon(PhosphorIconsDuotone.mapPin, RidgeHue.kelp);

  /// A place whose list has not loaded still opens the map, and is only gone
  /// when a list without it is here.
  PinFace? _place(TodayPin pin) {
    const mapped = 'position:';
    if (pin.id.startsWith(mapped)) {
      final id = pin.id.substring(mapped.length);
      final places = store.content.positions;
      final place = places[id];
      if (place == null && places.isNotEmpty) return null;
      return ofPosition(id, place?.name ?? pin.title);
    }
    final buildings = store.buildings;
    final building = buildings
        .where((building) => building.id == pin.id)
        .firstOrNull;
    if (building != null) return ofBuilding(building);
    if (buildings.isNotEmpty || pin.title.isEmpty) return null;
    return PinFace(
      pin: pin,
      title: pin.title,
      picture: _pin,
      open: (context, _) =>
          unawaited(ridgePush(context, PlacesPage(store: store))),
    );
  }

  /// Out of the tile that was tapped. Without a connection, Amathuba's own page
  /// asks for the sign-in.
  Future<void> _openCourse(
    BuildContext context,
    AmathubaCourse course,
    PinPlace from,
  ) async {
    final client = AmathubaClient.instance;
    try {
      // Right after the start it may still be on its way from the phone.
      if (!client.connected) await client.restore();
    } catch (_) {
      // Amathuba's page says what to do.
    }
    if (!context.mounted) return;
    if (client.connected) {
      await pushFromCover(
        context,
        from.tag,
        AmathubaCoursePage(course: course, store: store),
      );
    } else if (from.onNavigate case final select?) {
      select(_amathubaTab);
    } else {
      await ridgePush(context, AmathubaPage(store: store));
    }
  }

  /// Not known is not zero, and zero is no news.
  PinFact? _unread() {
    final unread = MailGlance.of(store.studentPortal).value?.unread ?? 0;
    if (unread == 0) return null;
    final count = unread > 99 ? '99+' : '$unread';
    return (text: '$count unread', count: count);
  }

  PinFact? _due(AmathubaCourse course) {
    final next = [
      for (final item in CourseworkFeed.instance.items ?? const [])
        if (item.courseId == course.id && !item.completed)
          if (item.due case final due?)
            if (!uctTime(due).isBefore(now)) uctTime(due),
    ];
    if (next.isEmpty) return null;

    final due = next.reduce((a, b) => a.isBefore(b) ? a : b);
    return switch (campusDaysBetween(now, due)) {
      0 => (text: 'Due today', count: null),
      1 => (text: 'Due tomorrow', count: null),
      < 7 => (
        text: 'Due ${campusDays[due.weekday - 1].substring(0, 3)}',
        count: null,
      ),
      _ => null,
    };
  }

  /// The next published time from the student's own stop.
  PinFact? _next(ShuttleRoute route) {
    if (!jammieRunsInPeriod(route, now)) {
      return jammieSheetDates(route, now)?.contains(shuttleDay(now)) ?? false
          ? (text: 'Times in UCT’s PDF', count: null)
          : null;
    }
    final stop = jammieStopOn(store, route);
    if (stop == null) return null;
    final next = jammieTrips(
      route,
      stop,
      now,
      holiday: jammieHoliday(now, jammieHolidays(store)),
    ).where((trip) => !trip.at.isBefore(shuttleMinute(now))).firstOrNull;
    return next == null ? null : (text: 'Next ${next.time}', count: null);
  }
}
