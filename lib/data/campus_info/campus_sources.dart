import 'package:flutter/foundation.dart';

import '../freshness.dart';
import '../live/live.dart';
import 'academic_dates.dart';
import 'campus_events.dart';
import 'library_hours.dart';
import 'uct_files.dart';
import 'usual_hours.dart';

/// The official sources behind the campus information pages. What each one
/// holds, and how it is checked, is written next to its parser.

/// The libraries' robots.txt asks for ten seconds between requests.
const _librariesDelay = Duration(seconds: 10);

const libraryHoursSource = LiveSource<LibraryHours>(
  id: 'campus_info.library_hours',
  page: OfficialPage.libraryHours,
  address:
      'https://uct.ac.za.libcal.com/api_hours_grid.php'
      '?iid=470&lid=0&format=json&weeks=6',
  parse: parseLibraryHours,
  plausible: _stillMostLibraries,
  // "Subject to change at short notice", says the page.
  freshFor: Duration(hours: 3),
  goodFor: GoodFor.today,
  crawlDelay: _librariesDelay,
);

const libraryEventsSource = LiveSource<EventList>(
  id: 'campus_info.library_events',
  page: OfficialPage.libraryEvents,
  address: 'https://uct.ac.za.libcal.com/ical_subscribe.php?src=p&cid=497',
  parse: parseLibraryEvents,
  freshFor: Duration(hours: 12),
  goodFor: GoodFor.days,
  crawlDelay: _librariesDelay,
);

const eventsSource = LiveSource<EventList>(
  id: 'campus_info.events',
  page: OfficialPage.events,
  parse: parseEventList,
  // What is on today is only said from a copy of today: `isCurrent`.
  goodFor: GoodFor.days,
);

const termsSource = LiveSource<List<AcademicDate>>(
  id: 'campus_info.terms',
  page: OfficialPage.terms,
  parse: parseTerms,
  freshFor: Duration(days: 1),
  // Published for the whole year.
  goodFor: GoodFor.weeks,
);

const academicDaysSource = LiveSource<AcademicDays>(
  id: 'campus_info.academic_days',
  page: OfficialPage.academicCalendar,
  parse: parseAcademicDays,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.weeks,
);

const servicePointsSource = LiveSource<ServicePoints>(
  id: 'campus_info.wellness',
  page: OfficialPage.wellnessServicePoints,
  parse: parseServicePoints,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.today,
);

const gymSource = LiveSource<List<UsualHours>>(
  id: 'campus_info.gym',
  page: OfficialPage.gym,
  parse: parseGymHours,
  freshFor: Duration(days: 1),
  goodFor: GoodFor.today,
);

const labsSource = LiveSource<List<LabGroup>>(
  id: 'campus_info.labs',
  page: OfficialPage.computerLabs,
  parse: parseLabGroups,
  freshFor: Duration(days: 1),
  // Only where they are, and who may use them.
  goodFor: GoodFor.weeks,
);

/// For the check that goes over every source Ridge reads.
const campusInfoSources = <LiveSource<Object>>[
  libraryHoursSource,
  libraryEventsSource,
  eventsSource,
  termsSource,
  academicDaysSource,
  servicePointsSource,
  gymSource,
  labsSource,
  campusMapsSource,
  handbooksSource,
];

/// UCT's events of one [kind], as its calendar filters them.
LiveSource<EventList> eventsOfKind(EventKind kind) => LiveSource(
  id: 'campus_info.events_kind.${kind.id}',
  page: OfficialPage.events,
  address: '${OfficialPage.events.address}?by-event-type=${kind.id}',
  parse: parseEventList,
  goodFor: GoodFor.days,
  keep: 12,
);

/// The page of one event. Only for an event that is [CampusEvent.readable].
LiveSource<EventDetails> eventSource(CampusEvent event) => LiveSource(
  id: 'campus_info.event.${addressKey(event.page)}',
  page: OfficialPage.events,
  address: '${event.page}',
  opens: event.page,
  parse: parseEventPage,
  freshFor: const Duration(days: 1),
  goodFor: GoodFor.days,
  keep: 30,
);

/// The page of one group of computer labs.
LiveSource<LabDetails> labSource(LabGroup group) => LiveSource(
  id: 'campus_info.lab.${addressKey(group.page)}',
  page: OfficialPage.computerLabs,
  address: '${group.page}',
  opens: group.page,
  parse: parseLabPage,
  freshFor: const Duration(days: 1),
  // With the hours of each lab.
  goodFor: GoodFor.today,
  keep: 12,
);

/// A reply that suddenly lacks most libraries is a fault, not news.
bool _stillMostLibraries(LibraryHours next, LibraryHours? before) =>
    before == null || next.libraries.length * 2 > before.libraries.length;

/// The campus information, as every page and every other feature reads it.
extension CampusInfo on LiveData {
  LiveFeed<LibraryHours> get libraryHours => feed(libraryHoursSource);
  LiveFeed<EventList> get events => feed(eventsSource);
  LiveFeed<EventList> get libraryEvents => feed(libraryEventsSource);
  LiveFeed<List<AcademicDate>> get terms => feed(termsSource);
  LiveFeed<AcademicDays> get academicDays => feed(academicDaysSource);

  /// Changes whenever [academicYear] may have.
  Listenable get academicChanges => Listenable.merge([terms, academicDays]);

  /// Terms, vacations, exams and public holidays, as far as they have been
  /// read. Null before either of the two pages has.
  AcademicYear? get academicYear {
    final terms = this.terms.value.valueOrNull;
    final days = academicDays.value.valueOrNull;
    return terms == null && days == null
        ? null
        : AcademicYear(terms: terms ?? const [], days: days);
  }

  /// Reads the academic year, from the phone first. Does nothing while the
  /// copies are current. Never throws.
  Future<void> openAcademicYear() async {
    await Future.wait([terms.open(), academicDays.open()]);
  }
}
