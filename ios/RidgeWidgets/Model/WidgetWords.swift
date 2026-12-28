import Foundation

// What the widgets say: every way to say it, the best first. WidgetFit.swift
// takes the first one that has room.

extension SmallWords {
  /// The class that is on, or the next one.
  static func lesson(_ event: WidgetEvent, _ day: DayNow) -> [[SmallWords]] {
    // "Next" goes without saying. "Tomorrow" does not.
    let units: [String?] = day.label == "Next" ? [day.label, nil] : [day.label, day.weekday ?? day.label]
    let notes: [String?] = day.notes.warn ? day.notes.all : [nil]
    let names = distinct([event.title, event.code])
    func all(_ places: [String?], cut: Bool = false) -> [SmallWords] {
      places.flatMap { place in
        notes.flatMap { note in
          names.flatMap { name in
            units.map {
              // "3 days old" is not broken after its first word.
              SmallWords(
                unit: $0, title: name,
                note: joined([place, note?.replacingOccurrences(of: " ", with: "\u{A0}")], ". "),
                cut: cut)
            }
          }
        }
      }
    }
    let places = placeNames(event.place ?? event.detail).map(Optional.some)
    return [
      all(places.isEmpty ? [nil] : places), all(places.isEmpty ? [nil] : places, cut: true),
      all([nil]), all([nil], cut: true),
      units.map { SmallWords(unit: $0, note: day.notes.warnings.last ?? event.code) },
    ]
  }

  /// What is due next. A list that is old says so, and what is overdue comes
  /// after this, because it is something else.
  static func work(_ work: WidgetWork, _ notes: WidgetNotes) -> [[SmallWords]] {
    let units = distinct([work.unit, work.weekday].compactMap { $0 }).map(Optional.some)
    // The code of the course is short, and it is whole. A task has none.
    let code = work.course ?? "Task due"
    var details: [String?]
    if notes.warn {
      details = notes.all.map { joined([work.when, $0]) } + notes.all.map(Optional.some)
    } else if let late = notes.late {
      details = [work.when.map { "\($0), and \(late)" } ?? "And \(late)", work.when ?? work.course, nil]
    } else {
      details = [joined([work.when, work.course]), work.when ?? work.course, nil]
    }
    details = distinct(details)
    func all(_ title: String, _ notes: [String?], cut: Bool = false) -> [SmallWords] {
      notes.flatMap { note in
        (units.isEmpty ? [nil] : units).map { SmallWords(unit: $0, title: title, note: note, cut: cut) }
      }
    }
    return [
      all(work.title, details), all(work.title, details, cut: true),
      all(code, notes.warn ? notes.all.suffix(1).map(Optional.some) : details),
      all(code, [notes.warnings.last]),
    ]
  }

  static func bus(_ bus: JammieNow) -> [[SmallWords]] {
    guard let next = bus.trips.first else { return [] }
    // "Tomorrow" or a weekday. Without it the time would be a wrong one.
    let days: [String?] = bus.label == nil ? [nil] : [bus.label, bus.weekday ?? bus.label]
    let notes = bus.notes.all.map(Optional.some)
    let route = "Route \(next.route)"
    let details = next.named ? bus.notes.all.map { joined([route, $0]) } + notes : notes
    func all(_ title: String?, _ notes: [String?]) -> [SmallWords] {
      notes.flatMap { note in days.map { SmallWords(unit: $0, title: title, note: note) } }
    }
    return [all(next.place, details), all(nil, notes.suffix(1))]
  }
}

extension LeadWords {
  /// The class that is on, or the next one, on a page of its own.
  static func lesson(_ event: WidgetEvent, _ day: DayNow) -> [LeadWords] {
    lesson(
      event, day, warnings: day.notes.warnings,
      after: day.then.first.map { "Then \($0.from), \($0.code)" }
        ?? day.calm.map { _ in "Nothing more today" })
  }

  static func lesson(_ event: WidgetEvent, _ day: DayNow, warnings: [String], after: String?)
    -> [LeadWords]
  {
    let labels: [String?] = distinct([day.label, day.weekday ?? day.label])
    let place = event.place ?? event.detail
    var ways: [LeadWords] = []
    for title in distinct([event.title, event.code]) {
      // The code is said once: in the title, or beside the kind of class.
      let detail = event.detail.map { $0.hasPrefix("\(title) · ") ? String($0.dropFirst(title.count + 3)) : $0 }
      let kind = detail == title || detail == place ? nil : detail
      let places = placeNames(place)
      let details = places.isEmpty ? [kind] : places.flatMap { [joined([$0, kind]), $0] }
      for after in distinct([after, nil]) {
        func way(_ units: [String?], _ top: String?) -> LeadWords {
          LeadWords(
            figure: event.from, tops: [top], units: units, titles: [title], details: details,
            afters: [after])
        }
        if warnings.isEmpty {
          ways += [way([event.to.map { "until \($0)" }], day.label), way(labels, nil)]
        } else {
          // An old timetable says so before anything about the class.
          ways += warnings.map { way(labels, $0) }
        }
      }
    }
    let placed = placeNames(place).map { joined([$0, warnings.last], ". ") }
    for details in warnings.isEmpty ? [[nil]] : [placed, [warnings.last]] {
      ways.append(
        LeadWords(
          figure: event.from, units: labels, titles: distinct([event.title, event.code]),
          details: details, sizes: [17, 15.5]))
    }
    return ways
  }

  /// The same among other things: smaller, and with all about the time above it.
  static func glance(_ event: WidgetEvent, _ day: DayNow) -> [LeadWords] {
    let until = event.to.map { "\(day.label), until \($0)" }
    return [placeNames(event.place ?? event.detail).map(Optional.some), [nil]].map {
      LeadWords(
        figure: event.from, tops: distinct([until, day.label, nil]),
        titles: distinct([event.title, event.code]), details: $0, figureSize: 21,
        sizes: [19, 17, 15.5])
    }
  }

  static func work(_ work: WidgetWork, _ notes: WidgetNotes, tall: Bool) -> [LeadWords] {
    let units: [String?] = distinct([work.unit, work.weekday].compactMap { $0 })
    let details: [String?] = distinct([joined([work.when, work.course]), work.when, work.course])
    let late = notes.late.map { "And \($0)" }
    let warnings = notes.aged
    var ways = [
      LeadWords(
        figure: work.figure, tops: warnings.isEmpty ? [nil] : warnings,
        units: units.isEmpty ? [nil] : units, titles: [work.title], details: details.filter { $0 != nil },
        afters: tall ? [nil] : distinct([late, nil]), sizes: [19, 17, 15.5],
        most: tall ? 4 : 3)
    ]
    if ways[0].details.isEmpty { ways[0].details = [nil] }
    if !warnings.isEmpty {
      // Beside the course where a line of its own has no room.
      var way = ways[0]
      way.tops = [nil]
      way.afters = [nil]
      way.details = warnings.map { joined([work.course, $0]) } + warnings.map(Optional.some)
      ways.append(way)
    }
    return ways
  }

  static func bus(_ bus: JammieNow) -> [LeadWords] {
    guard let next = bus.trips.first else { return [] }
    let notes = bus.notes.all.map(Optional.some)
    let after = bus.trips.dropFirst().prefix(2).map(\.at).joined(separator: " and ")
    return [
      LeadWords(
        figure: next.at, tops: distinct([bus.why ?? bus.stop.map { "From \($0)" }, nil]),
        units: bus.label == nil ? [nil] : [bus.label, bus.weekday ?? bus.label],
        titles: [next.place],
        details: next.named ? bus.notes.all.map { joined(["Route \(next.route)", $0]) } + notes : notes,
        afters: after.isEmpty ? [nil] : ["Then \(after)", nil], sizes: [20, 17], most: 1)
    ]
  }
}

/// One thing in a list, and when that is.
struct WidgetRow: Equatable {
  /// "12:00" or "2 days". Empty for a heading.
  let figure: String
  /// The first that has room is shown.
  let titles: [String]
  var details: [String] = []
  var link: String?
  var speak = ""
  var personal = true
  var moment = WidgetMoment.last

  var heading: Bool { figure.isEmpty }

  static func heading(_ text: String) -> WidgetRow { WidgetRow(figure: "", titles: [text]) }

  /// A class. Its day stands with it where the other rows are of today.
  init(_ event: WidgetEvent, label: String? = nil) {
    figure = event.from
    titles = distinct([event.title, event.code])
    let place = event.place ?? event.detail
    details = distinct(
      ([joined([label, place])] + placeNames(place).flatMap { [joined([label, $0]), $0] } + [label])
        .compactMap { $0 })
    link = event.link
    speak = [label, event.speak].compactMap { $0 }.joined(separator: ": ")
    moment = event.moment
  }

  /// A later deadline. Among other things it is `due`, and not only on a day.
  init(_ work: WidgetWork, due: Bool = false) {
    let on = work.when ?? (work.figure.contains(":") ? work.unit : nil)
    let day: String?
    if due {
      let when = (on ?? "today").replacingOccurrences(of: "Today", with: "today")
        .replacingOccurrences(of: "Tomorrow", with: "tomorrow")
      day = "Due \(when)"
    } else {
      day = on.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }
    figure = Int(work.figure) == nil
      ? work.figure : [work.figure, work.unit].compactMap { $0 }.joined(separator: " ")
    titles = [work.title]
    details = distinct([joined([day, work.course]), day, due ? nil : work.course].compactMap { $0 })
    link = work.link
    speak = work.speak
    moment = work.moment
  }

  /// One of the buses after the first.
  init(_ trip: WidgetTrip) {
    let route = "Route \(trip.route)"
    figure = trip.at
    titles = [trip.place]
    details = [trip.via.map { "\(route), \($0)" }, route].compactMap { $0 }
      .filter { $0 != trip.place }
    speak = "\(route), \(trip.to), listed for \(trip.at)"
    personal = false
    moment = trip.moment
  }

  /// Among other things the row says itself that it is a bus, and that its time
  /// is that of a timetable.
  init(ride trip: WidgetTrip, _ bus: JammieNow) {
    let route = "Route \(trip.route)"
    figure = trip.at
    titles = [trip.named ? "Jammie to \(trip.place)" : "Jammie"]
    details = (bus.notes.all.map { joined([bus.label, route, $0]) }
      + bus.notes.all.map { joined([bus.label, $0]) }).compactMap { $0 }
    link = bus.link
    speak = [
      "Jammie \(route.lowercased())", trip.to, "listed for \(trip.at)", bus.label,
      bus.notes.all.first,
    ].compactMap { $0 }.joined(separator: ", ")
    personal = false
    moment = trip.moment
  }

  private init(figure: String, titles: [String]) {
    self.figure = figure
    self.titles = titles
  }

  /// Later that day, then an exam to prepare for, then the next day.
  static func day(_ day: DayNow, more: Bool, label: String? = nil) -> [WidgetRow] {
    var rows = day.then.map { WidgetRow($0, label: label) }
    if !more { return rows }
    if let exam = day.exam {
      rows += [.heading(exam.label), WidgetRow(exam.event)]
    }
    let later = day.later.filter { $0 != day.exam?.event }
    if let name = day.laterLabel, !later.isEmpty {
      rows += [.heading(name)] + later.map { WidgetRow($0) }
    }
    return rows
  }
}

extension WidgetEvent {
  /// The course code, or the name of what has none.
  var code: String { short ?? title }
}

extension WidgetNotes {
  /// "2 overdue", when the list of deadlines says so.
  var late: String? {
    guard let first = all.first, first.hasSuffix("overdue") else { return nil }
    return first.components(separatedBy: ", ").last
  }

  /// How old the list is, without what is overdue.
  var aged: [String] {
    guard let late = late else { return warnings }
    return warnings.filter { !$0.contains(late) }
  }
}

extension WidgetTrip {
  /// "Claremont", because "To Hiddingh Campus" does not fit everywhere. VoiceOver
  /// says the whole of it.
  var place: String { named ? String(to.dropFirst(3)) : to }

  /// Ridge knows where it goes. Otherwise `to` is the number of the route.
  var named: Bool { to.hasPrefix("To ") }
}

/// A place, and what is left of it without the floor and then the room.
func placeNames(_ place: String?) -> [String] {
  let parts = place?.components(separatedBy: ", ") ?? []
  return parts.indices.map { parts.dropLast($0).joined(separator: ", ") }
}

func joined(_ parts: [String?], _ separator: String = " · ") -> String? {
  let all = parts.compactMap { $0 }
  return all.isEmpty ? nil : all.joined(separator: separator)
}

/// How old the lists on Today are, the longest way first: the day, then the
/// deadlines. The Jammie says it in its own row. Empty when there is nothing to
/// warn about.
func todayNotes(_ day: DayNow?, old: String?) -> [String] {
  let warnings = day?.notes.warnings ?? []
  // Said once when everything was checked at the same time.
  let work = old.flatMap { old in
    warnings.first.map { old.lowercased().hasSuffix($0.lowercased()) } == true ? nil : old
  }
  return distinct(
    (warnings.isEmpty ? [nil] : warnings.map(Optional.some)).compactMap { joined([$0, work], ". ") })
}
