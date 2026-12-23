import Foundation

// The files in this folder need nothing but Foundation. The app, the widgets
// and the tests all compile them.

/// The coming days as Ridge last wrote them, in lib/core/home_widgets.
///
/// Each part is a list of frames. A frame starts at an absolute time and lasts
/// until the next one. Everything in it is ready to be shown, so the questions
/// here are which frame is on, and what its numbers point at.
struct WidgetSnapshot {
  enum Part: CaseIterable {
    case day, work, jammie, sky
  }

  private static let version = 1

  /// The clock was set back. A little is a correction, a lot means that
  /// "tomorrow" would be wrong.
  private static let correction: TimeInterval = 5 * 60

  private let file: SnapshotFile

  /// Nil for anything unreadable, which asks to open Ridge.
  init?(_ document: Data?) {
    guard let document = document,
      let file = try? JSONDecoder().decode(SnapshotFile.self, from: document),
      file.v == WidgetSnapshot.version
    else { return nil }
    self.file = file
  }

  /// When the frames of `part` start.
  func changes(of part: Part) -> [Date] {
    switch part {
    case .day: return file.day?.frames.map(\.start) ?? []
    case .work: return file.work?.frames.map(\.start) ?? []
    case .jammie: return file.jammie?.frames.map(\.start) ?? []
    case .sky: return file.sky?.frames.map(\.start) ?? []
    }
  }

  /// Nil when Ridge has not written anything for this time.
  private func frame<F: SnapshotFrame>(_ frames: [F]?, _ now: Date) -> F? {
    guard let frames = frames, let first = frames.first else { return nil }
    if now < first.start {
      return first.start.timeIntervalSince(now) < WidgetSnapshot.correction ? first : nil
    }
    return frames.last { $0.start <= now }
  }

  // What is on at one moment

  func day(at now: Date) -> DayNow? {
    guard let part = file.day, let frame = frame(part.frames, now) else { return nil }

    // The first class and those after it are on the same day.
    let days = CampusTime.days(to: frame.day, from: now)

    func event(_ index: Int?) -> WidgetEvent? {
      guard let index = index, let event = part.events?[at: index] else { return nil }
      return WidgetEvent(
        title: event.title ?? "",
        short: event.short,
        detail: event.detail,
        place: event.place,
        from: event.from ?? "",
        to: event.to,
        paint: paint(event.paint),
        crop: WidgetEvent.crop(event.short ?? event.title ?? ""),
        link: event.link,
        speak: event.speak ?? event.title ?? "",
        moment: WidgetMoment(day: days, minute: CampusTime.minute(event.from ?? "") ?? 0))
    }

    let head = event(frame.head)
    let later = (frame.later?.events ?? []).compactMap(event)
    var exam: DayNow.Exam?
    if let found = event(frame.exam?.event) {
      exam = DayNow.Exam(label: frame.exam?.label ?? "", event: found)
    }
    return DayNow(
      head: head,
      label: frame.label ?? "",
      weekday: frame.day,
      sun: head == nil ? nil : frame.sun,
      then: (frame.then ?? []).compactMap(event),
      done: frame.done,
      laterLabel: frame.later?.label,
      later: later,
      exam: exam,
      say: message(frame.say),
      notes: WidgetNotes(frame.note, frame.brief, frame.least, warn: frame.warn))
  }

  func work(at now: Date) -> WorkNow? {
    guard let part = file.work, let frame = frame(part.frames, now) else { return nil }

    let rows = (frame.rows ?? []).compactMap { row -> WidgetWork? in
      guard let index = row.item, let item = part.items?[at: index] else { return nil }
      return WidgetWork(
        title: item.title ?? "",
        course: item.course,
        figure: row.figure ?? "",
        unit: row.unit,
        weekday: row.day,
        when: row.when,
        soon: row.soon ?? false,
        paint: paint(item.paint),
        crop: item.crop ?? 0,
        link: item.link,
        speak: row.speak ?? item.title ?? "",
        moment: moment(row.figure ?? "", row.unit, row.day, row.when, now))
    }
    return WorkNow(
      rows: rows,
      old: frame.old,
      say: message(frame.say),
      notes: WidgetNotes(frame.note, frame.brief, frame.least, warn: frame.warn))
  }

  /// "23:59" today, "17:00" on "Thu", "Today", or "2" days: "Thursday, 17:00".
  private func moment(
    _ figure: String, _ unit: String?, _ weekday: String?, _ when: String?, _ now: Date
  ) -> WidgetMoment {
    if let minute = CampusTime.minute(figure) {
      return WidgetMoment(day: CampusTime.days(to: weekday, from: now), minute: minute)
    }
    // Without an hour it is due by the end of that day.
    let hour = when.flatMap { CampusTime.minute(String($0.suffix(5))) }
    return WidgetMoment(day: Int(figure) ?? 0, minute: hour ?? 24 * 60)
  }

  func jammie(at now: Date) -> JammieNow? {
    guard let part = file.jammie, let frame = frame(part.frames, now) else { return nil }
    let days = CampusTime.days(to: frame.day, from: now)

    var trips: [WidgetTrip] = []
    if let first = frame.trip, first >= 0 {
      for index in first..<(first + max(1, min(frame.count ?? 1, 20))) {
        guard let trip = part.trips?[at: index] else { break }
        trips.append(
          WidgetTrip(
            at: trip.at ?? "",
            route: trip.route ?? "",
            to: trip.to ?? "",
            via: trip.via,
            paint: paint(trip.paint),
            crop: trip.crop ?? 0,
            moment: WidgetMoment(day: days, minute: CampusTime.minute(trip.at ?? "") ?? 0)))
      }
    }
    return JammieNow(
      trips: trips,
      stop: part.stop,
      link: part.link,
      label: frame.label,
      weekday: frame.day,
      why: frame.why,
      say: message(frame.say),
      notes: WidgetNotes(frame.note, frame.brief, frame.least, warn: frame.warn))
  }

  func sky(at now: Date) -> SkyNow? {
    guard let frame = frame(file.sky?.frames, now) else { return nil }
    return SkyNow(scene: frame.scene ?? "navy", weekday: frame.weekday, date: frame.date)
  }

  private func message(_ say: SnapshotFile.Say?) -> WidgetMessage? {
    guard let say = say, let title = say.title else { return nil }
    return WidgetMessage(
      title: title, detail: say.detail ?? "", short: say.short, brief: say.brief, link: say.link)
  }

  private func paint(_ index: Int?) -> WidgetPaint {
    guard let index = index, let values = file.paints?[at: index], values.count == 6 else {
      return .navy
    }
    return WidgetPaint(
      day: .init(solid: values[0], tone: values[1], wash: values[2]),
      night: .init(solid: values[3], tone: values[4], wash: values[5]))
  }
}

/// When something is at UCT: days from today, then minutes after midnight. It
/// puts rows from different lists in the order of time.
struct WidgetMoment: Comparable {
  let day: Int
  let minute: Int

  /// After everything that has a time.
  static let last = WidgetMoment(day: Int.max, minute: 0)

  static func < (one: WidgetMoment, other: WidgetMoment) -> Bool {
    one.day == other.day ? one.minute < other.minute : one.day < other.day
  }
}

/// Times at UCT, whatever the phone is set to. South Africa keeps the same time
/// all year.
enum CampusTime {
  /// The minutes after midnight that "10:45" stands for.
  static func minute(_ text: String) -> Int? {
    let parts = text.split(separator: ":").compactMap { Int($0) }
    guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else {
      return nil
    }
    return parts[0] * 60 + parts[1]
  }

  /// How many days after `now` the next "Wed" is. Without a weekday it is today.
  static func days(to weekday: String?, from now: Date) -> Int {
    let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    guard let weekday = weekday, let wanted = names.firstIndex(of: weekday) else { return 0 }
    // 1 January 1970 was a Thursday.
    let local = now.timeIntervalSince1970 + 2 * 3600
    let today = (Int((local / 86400).rounded(.down)) + 3) % 7
    return (wanted - today + 6) % 7 + 1
  }
}

// What the widgets show. Two equal values look the same.

struct DayNow: Equatable {
  struct Exam: Equatable {
    let label: String
    let event: WidgetEvent
  }

  /// The class that is on, or the next one. Nil when there is a message.
  let head: WidgetEvent?
  /// "Now", "Next", "Tomorrow" or a day.
  let label: String
  /// "Wed", when it is not today.
  let weekday: String?
  /// How far down its rail the sun is, from 0 to 100, while a class is on.
  let sun: Int?
  /// The rest of that day.
  let then: [WidgetEvent]
  let done: String?
  let laterLabel: String?
  let later: [WidgetEvent]
  let exam: Exam?
  let say: WidgetMessage?
  let notes: WidgetNotes
}

struct WorkNow: Equatable {
  let rows: [WidgetWork]
  /// "Deadlines checked yesterday", for a widget with other things in it.
  let old: String?
  let say: WidgetMessage?
  let notes: WidgetNotes
}

struct JammieNow: Equatable {
  let trips: [WidgetTrip]
  let stop: String?
  let link: String?
  /// "Tomorrow" or a day. Without it the time would be a wrong one.
  let label: String?
  let weekday: String?
  /// Why there is nothing left today.
  let why: String?
  let say: WidgetMessage?
  let notes: WidgetNotes
}

struct SkyNow: Equatable {
  let scene: String
  /// Missing when Ridge has not been opened for so long that it could be wrong.
  let weekday: String?
  let date: String?
}

struct WidgetEvent: Equatable {
  let title: String
  /// The course code, where the name is too long.
  let short: String?
  let detail: String?
  let place: String?
  /// "10:00", or "All day".
  let from: String
  /// Nil when no finish time is known. A widget then shows none.
  let to: String?
  let paint: WidgetPaint
  /// Which stretch of the ridge its cover shows, in 96ths.
  let crop: Int
  let link: String?
  let speak: String
  var moment = WidgetMoment.last

  /// The same stretch as RidgeCover.cropFor in the app.
  static func crop(_ seed: String) -> Int {
    seed.utf16.reduce(7) { ($0 * 33 + Int($1)) & 0x7fff_ffff } % 97
  }
}

struct WidgetWork: Equatable {
  let title: String
  let course: String?
  /// "3" days, "17:00" or "Today".
  let figure: String
  let unit: String?
  let weekday: String?
  let when: String?
  /// Due within a day.
  let soon: Bool
  let paint: WidgetPaint
  let crop: Int
  let link: String?
  let speak: String
  var moment = WidgetMoment.last
}

struct WidgetTrip: Equatable {
  let at: String
  let route: String
  /// "To Claremont"
  let to: String
  let via: String?
  let paint: WidgetPaint
  let crop: Int
  var moment = WidgetMoment.last
}

/// There is nothing to list. Says why, and what to do about it.
struct WidgetMessage: Equatable {
  let title: String
  let detail: String
  var short: String?
  var brief: String?
  var link: String?

  /// Before Ridge has written anything.
  static let empty = WidgetMessage(
    title: "Open Ridge once", detail: "Then your day shows up here.",
    short: "Open Ridge", brief: "For your day")
}

/// What a widget says about how good its list is, the longest way first.
struct WidgetNotes: Equatable {
  let all: [String]
  /// The list is old or incomplete. That is never left out and never cut.
  let warn: Bool

  init(_ note: String?, _ brief: String?, _ least: String?, warn: Bool?) {
    var all: [String] = []
    for text in [note, brief, least] {
      if let text = text, !text.isEmpty, !all.contains(text) { all.append(text) }
    }
    self.all = all
    self.warn = warn ?? false
  }

  /// What may not be left out.
  var warnings: [String] { warn ? all : [] }
}

/// Colours as 0xAARRGGBB.
struct WidgetPaint: Equatable {
  struct Shades: Equatable {
    let solid: UInt32
    let tone: UInt32
    let wash: UInt32
  }

  let day: Shades
  let night: Shades

  static let navy = WidgetPaint(
    day: .init(solid: 0xFF0B_2A4A, tone: 0xFF1C_4F8C, wash: 0x1C1C_4F8C),
    night: .init(solid: 0xFF15_406B, tone: 0xFFF0_CF9A, wash: 0x29F0_CF9A))
}

// The file

private protocol SnapshotFrame {
  var at: Int64 { get }
}

extension SnapshotFrame {
  fileprivate var start: Date { Date(timeIntervalSince1970: TimeInterval(at) / 1000) }
}

/// The JSON of widget_timeline.dart. What is missing is left out of a widget,
/// and what is new is ignored.
private struct SnapshotFile: Decodable {
  let v: Int
  let paints: [[UInt32]]?
  let day: Day?
  let work: Work?
  let jammie: Jammie?
  let sky: Sky?

  struct Say: Decodable {
    let title: String?
    let detail: String?
    let short: String?
    let brief: String?
    let link: String?
  }

  struct Day: Decodable {
    let events: [Event]?
    let frames: [Frame]

    struct Event: Decodable {
      let title: String?
      let short: String?
      let detail: String?
      let place: String?
      let from: String?
      let to: String?
      let paint: Int?
      let link: String?
      let speak: String?
    }

    struct Later: Decodable {
      let label: String?
      let events: [Int]?
    }

    struct Exam: Decodable {
      let event: Int?
      let label: String?
    }

    struct Frame: Decodable, SnapshotFrame {
      let at: Int64
      let head: Int?
      let label: String?
      let day: String?
      let sun: Int?
      let then: [Int]?
      let done: String?
      let later: Later?
      let exam: Exam?
      let say: Say?
      let note: String?
      let brief: String?
      let least: String?
      let warn: Bool?
    }
  }

  struct Work: Decodable {
    let items: [Item]?
    let frames: [Frame]

    struct Item: Decodable {
      let title: String?
      let course: String?
      let paint: Int?
      let crop: Int?
      let link: String?
    }

    struct Row: Decodable {
      let item: Int?
      let figure: String?
      let unit: String?
      let day: String?
      let when: String?
      let soon: Bool?
      let speak: String?
    }

    struct Frame: Decodable, SnapshotFrame {
      let at: Int64
      let rows: [Row]?
      let old: String?
      let say: Say?
      let note: String?
      let brief: String?
      let least: String?
      let warn: Bool?
    }
  }

  struct Jammie: Decodable {
    let stop: String?
    let link: String?
    let trips: [Trip]?
    let frames: [Frame]

    struct Trip: Decodable {
      let at: String?
      let route: String?
      let to: String?
      let via: String?
      let paint: Int?
      let crop: Int?
    }

    struct Frame: Decodable, SnapshotFrame {
      let at: Int64
      let trip: Int?
      let count: Int?
      let label: String?
      let day: String?
      let why: String?
      let say: Say?
      let note: String?
      let brief: String?
      let least: String?
      let warn: Bool?
    }
  }

  struct Sky: Decodable {
    let frames: [Frame]

    struct Frame: Decodable, SnapshotFrame {
      let at: Int64
      let scene: String?
      let weekday: String?
      let date: String?
    }
  }
}

extension Array {
  fileprivate subscript(at index: Int) -> Element? {
    indices.contains(index) ? self[index] : nil
  }
}
