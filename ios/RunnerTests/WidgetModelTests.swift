import Foundation
import XCTest

// What the widgets are drawn from. These tests need no iPhone: the files they
// check are part of this target.

private let minute: TimeInterval = 60

private func at(_ minutes: Double) -> Date { Date(timeIntervalSince1970: minutes * minute) }

/// An instant, written as campus time.
private func sast(_ text: String) -> Date {
  ISO8601DateFormatter().date(from: "\(text):00+02:00")!
}

private func frames(_ minutes: Int...) -> String {
  let all = minutes.map { #"{"at":\#($0 * 60_000),"label":"\#($0)","scene":"\#($0)","head":0}"# }
  return #"{"events":[{"title":"Physics","from":"10:00"}],"frames":[\#(all.joined(separator: ","))]}"#
}

private func snapshot(_ json: String) -> WidgetSnapshot? { WidgetSnapshot(Data(json.utf8)) }

/// The file that test/ios_widgets_test.dart makes with Ridge's own code: a
/// made-up student on Tuesday 20 October 2026, 10:20.
private func sample() throws -> WidgetSnapshot {
  let file = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("RidgeWidgets/Sample.json")
  return try XCTUnwrap(WidgetSnapshot(Data(contentsOf: file)))
}

private let sampleTime = sast("2026-10-20T10:20")

final class WidgetSnapshotTests: XCTestCase {
  private let small = snapshot(
    """
    {"v":1,"paints":[[4281030032,1,2,3,4,5]],
     "day":\(frames(100, 200, 300)),"sky":\(frames(100, 250))}
    """)!

  func testAFrameLastsUntilTheNextOneStarts() {
    XCTAssertEqual(small.day(at: at(100))?.label, "100")
    XCTAssertEqual(small.day(at: at(199.99))?.label, "100")
    XCTAssertEqual(small.day(at: at(200))?.label, "200")
    XCTAssertEqual(small.day(at: at(9_000))?.label, "300")
    XCTAssertEqual(small.sky(at: at(260))?.scene, "250")
    XCTAssertNil(small.work(at: at(200)))
  }

  func testAClockThatWasSetBackShowsNoWrongDay() {
    XCTAssertEqual(small.day(at: at(97))?.label, "100")
    XCTAssertNil(small.day(at: at(40)))
    // It comes right again by itself.
    XCTAssertEqual(WidgetSchedule(.upNext, small, from: at(40)).dates, [40, 100, 200, 300].map(at))
  }

  func testAnUnreadableFileIsNoSnapshot() {
    let whole = #"{"v":1,"day":\#(frames(0))}"#
    XCTAssertNotNil(snapshot(whole))
    let other = whole.replacingOccurrences(of: #""v":1"#, with: #""v":2"#)
    for document in ["", "{", "[]", String(whole.dropLast(3)), other] {
      XCTAssertNil(snapshot(document), document)
    }
    XCTAssertNil(WidgetSnapshot(nil))
  }

  func testNewKeysAndMissingOnesAreNoReasonToShowNothing() throws {
    let odd = try XCTUnwrap(
      snapshot(
        """
        {"v":1,"new":{"a":[1]},"day":{"events":[{"from":"10:00","colour":"red"}],
         "frames":[{"at":0,"head":0,"then":[0,7,-1],"later":{},"exam":{"event":9},"new":true}]},
         "work":{"frames":[{"at":0,"rows":[{"item":3},{}]}]},
         "jammie":{"trips":[],"frames":[{"at":0,"trip":-4,"count":9000}]}}
        """))
    let day = try XCTUnwrap(odd.day(at: at(1)))
    XCTAssertEqual(day.head?.title, "")
    XCTAssertEqual(day.then.count, 1)
    XCTAssertNil(day.exam)
    XCTAssertEqual(day.head?.paint, .navy)
    XCTAssertEqual(odd.work(at: at(1))?.rows, [])
    XCTAssertEqual(odd.jammie(at: at(1))?.trips, [])
  }

  func testColoursAreCountedWithoutASign() {
    XCTAssertEqual(small.day(at: at(100))?.head?.paint, .navy)
    let day = snapshot(
      #"{"v":1,"paints":[[4281030032,1,2,3,4,5]],"day":{"events":[{"paint":0}],"frames":[{"at":0,"head":0}]}}"#
    )?.day(at: at(1))
    XCTAssertEqual(day?.head?.paint.day.solid, 0xFF2B_5590)
    XCTAssertEqual(day?.head?.paint.night, .init(solid: 3, tone: 4, wash: 5))
  }

  func testReadsWhatDartWrites() throws {
    let sample = try sample()
    let day = try XCTUnwrap(sample.day(at: sampleTime))
    XCTAssertEqual(day.head?.title, "Parallel and concurrent programming")
    XCTAssertEqual(day.head?.short, "CSC2002S")
    XCTAssertEqual(day.head?.place, "Leslie Social 2A")
    XCTAssertEqual(day.label, "Now")
    XCTAssertEqual(day.then.map(\.from), ["12:00", "14:00"])
    XCTAssertEqual(day.done, "Done at 16:00")
    XCTAssertEqual(day.exam?.label, "Exam in 10 days")
    XCTAssertNotEqual(day.head?.paint, .navy)

    let work = try XCTUnwrap(sample.work(at: sampleTime))
    XCTAssertEqual(work.rows.first?.figure, "23:59")
    XCTAssertEqual(work.rows.first?.soon, true)
    XCTAssertEqual(work.rows.count, 3)

    let bus = try XCTUnwrap(sample.jammie(at: sampleTime))
    XCTAssertEqual(bus.stop, "Upper Campus")
    XCTAssertEqual(bus.trips.prefix(3).map(\.at), ["10:20", "10:35", "10:50"])
    XCTAssertEqual(bus.trips.first?.to, "To Claremont")
    XCTAssertFalse(bus.notes.all.isEmpty)

    XCTAssertEqual(sample.sky(at: sampleTime)?.weekday, "Tuesday")
    for part in WidgetSnapshot.Part.allCases {
      XCTAssertGreaterThan(sample.changes(of: part).count, 2)
    }
  }

  func testRowsOfEveryKindKnowWhenTheyAre() throws {
    let sample = try sample()
    let day = try XCTUnwrap(sample.day(at: sampleTime))
    let work = try XCTUnwrap(sample.work(at: sampleTime))
    let bus = try XCTUnwrap(sample.jammie(at: sampleTime))
    XCTAssertEqual(day.head?.moment, WidgetMoment(day: 0, minute: 10 * 60))
    XCTAssertEqual(work.rows.first?.moment, WidgetMoment(day: 0, minute: 23 * 60 + 59))
    // "2 days", "Thursday, 17:00", and a task without an hour.
    XCTAssertEqual(work.rows[1].moment, WidgetMoment(day: 2, minute: 17 * 60))
    XCTAssertEqual(work.rows[2].moment, WidgetMoment(day: 3, minute: 24 * 60))

    // The Jammie, the next class, then what is due tonight.
    let mixed = [day.then[0].moment, work.rows[0].moment, bus.trips[0].moment]
    XCTAssertEqual(mixed.sorted(), [mixed[2], mixed[0], mixed[1]])
    XCTAssertLessThan(work.rows[2].moment, WidgetMoment.last)
  }

  func testCampusTimeIgnoresThePhone() {
    // 23:30 in Cape Town is the day before in New York and the next in Tokyo.
    let late = sast("2026-10-20T23:30")
    XCTAssertEqual(CampusTime.days(to: nil, from: late), 0)
    XCTAssertEqual(CampusTime.days(to: "Wed", from: late), 1)
    XCTAssertEqual(CampusTime.days(to: "Mon", from: late), 6)
    // Today has no weekday, so the same one is a week away.
    XCTAssertEqual(CampusTime.days(to: "Tue", from: late), 7)
    XCTAssertEqual(CampusTime.days(to: "Wed", from: sast("2026-10-21T00:30")), 7)

    XCTAssertEqual(CampusTime.minute("23:05"), 23 * 60 + 5)
    for wrong in ["All day", "", "25:00", "10:61", "10"] {
      XCTAssertNil(CampusTime.minute(wrong), wrong)
    }
  }
}

final class WidgetStoreTests: XCTestCase {
  private var folder: URL!
  private var file: URL { folder.appendingPathComponent("home_widgets") }

  override func setUpWithError() throws {
    folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("ridge-\(UUID().uuidString)", isDirectory: true)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: folder)
  }

  private func written() throws -> String {
    try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
      .map { try String(contentsOf: $0, encoding: .utf8) }.joined()
  }

  func testKeepsTheLastDocument() throws {
    let store = WidgetStore(folder: folder)
    XCTAssertEqual(try store.read(), .init(epoch: 0, document: nil))
    XCTAssertTrue(try store.publish(epoch: 0, document: Data("{\n\"title\":\"Fünf\"}".utf8)))
    XCTAssertEqual(try store.read().document, Data("{\n\"title\":\"Fünf\"}".utf8))
    XCTAssertTrue(try store.publish(epoch: 0, document: Data("{\"title\":\"Sechs\"}".utf8)))
    XCTAssertEqual(
      try WidgetStore(folder: folder).read().document, Data("{\"title\":\"Sechs\"}".utf8))
    XCTAssertFalse(try written().contains("Fünf"))
  }

  func testASignOutLeavesNothingAndRefusesLateWrites() throws {
    let store = WidgetStore(folder: folder)
    XCTAssertTrue(try store.publish(epoch: 0, document: Data("lecture".utf8)))
    XCTAssertEqual(store.clear(), 1)
    XCTAssertEqual(try store.read(), .init(epoch: 1, document: nil))
    XCTAssertFalse(try written().contains("lecture"))

    XCTAssertFalse(try store.publish(epoch: 0, document: Data("lecture".utf8)))
    XCTAssertFalse(try written().contains("lecture"))
    XCTAssertTrue(try store.publish(epoch: 1, document: Data("another".utf8)))
    XCTAssertEqual(store.clear(), 2)
  }

  func testADamagedFileIsAnEmptyOne() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("lecture".utf8).write(to: file)
    let store = WidgetStore(folder: folder)
    XCTAssertEqual(try store.read(), .init(epoch: 0, document: nil))
    XCTAssertTrue(try store.publish(epoch: 0, document: Data("again".utf8)))
  }

  func testASignOutNeverFails() throws {
    // A file where the folder belongs is as bad as a full phone.
    try Data().write(to: folder)
    XCTAssertEqual(WidgetStore(folder: folder).clear(), 1)
  }
}

final class WidgetScheduleTests: XCTestCase {
  func testAsksAgainLongBeforeTheEntriesRunOut() throws {
    let sample = try sample()
    for kind in HomeWidget.allCases {
      let schedule = WidgetSchedule(kind, sample, from: sampleTime)
      XCTAssertEqual(schedule.dates.first, sampleTime)
      XCTAssertEqual(schedule.dates, Array(Set(schedule.dates)).sorted())
      XCTAssertLessThanOrEqual(schedule.dates.count, WidgetSchedule.most)
      XCTAssertGreaterThan(schedule.reload, sampleTime)
      XCTAssertLessThanOrEqual(schedule.reload.timeIntervalSince(sampleTime), 86400)
    }
    let day = WidgetSchedule(.upNext, sample, from: sampleTime).dates
    XCTAssertTrue(day.contains(sast("2026-10-20T10:45")))
    XCTAssertTrue(day.contains(sast("2026-10-21T00:00")))
  }

  func testABusyStopDoesNotFillTheMemory() {
    let snapshot = snapshot(
      #"{"v":1,"jammie":{"frames":[\#((0..<400).map { #"{"at":\#($0 * 300_000)}"# }.joined(separator: ","))]}}"#)
    let schedule = WidgetSchedule(.jammie, snapshot, from: at(0))
    XCTAssertEqual(schedule.dates.count, WidgetSchedule.most)
    XCTAssertEqual(schedule.reload, at(Double(WidgetSchedule.most * 3 / 4 * 5)))
  }

  func testWithNothingToShowItStillAsksAgain() {
    let schedule = WidgetSchedule(.today, nil, from: sampleTime)
    XCTAssertEqual(schedule.dates, [sampleTime])
    XCTAssertEqual(schedule.reload, sampleTime.addingTimeInterval(86400))
  }

  func testOnlyWhatLooksDifferentIsDrawnAgain() throws {
    let sample = try sample()
    XCTAssertEqual(WidgetSchedule.changed(from: sample, to: sample, at: sampleTime), [])
    XCTAssertEqual(WidgetSchedule.changed(from: nil, to: sample, at: sampleTime), HomeWidget.allCases)
    XCTAssertEqual(WidgetSchedule.changed(from: sample, to: nil, at: sampleTime), HomeWidget.allCases)
    XCTAssertEqual(WidgetSchedule.changed(from: nil, to: nil, at: sampleTime), [])

    func day(_ place: String, at time: Int) -> WidgetSnapshot? {
      snapshot(
        """
        {"v":1,"day":{"events":[{"title":"A","place":"\(place)"}],"frames":[{"at":0},{"at":\(time),"head":0}]}}
        """)
    }
    let soon = 86_400_000, later = 5 * 86_400_000
    XCTAssertEqual(
      WidgetSchedule.changed(from: day("One", at: soon), to: day("Two", at: soon), at: at(1)),
      [.today, .upNext])
    // A change that no widget has drawn yet waits for the next time they ask.
    XCTAssertEqual(
      WidgetSchedule.changed(from: day("One", at: later), to: day("Two", at: later), at: at(1)), [])
  }

  func testAClassThatIsOnMattersMost() throws {
    let sample = try sample()
    let now = widgetRelevance(.upNext, sample, at: sampleTime)
    XCTAssertGreaterThan(now, widgetRelevance(.upNext, sample, at: sast("2026-10-20T11:00")))
    XCTAssertGreaterThan(now, widgetRelevance(.jammie, sample, at: sampleTime))
    XCTAssertEqual(widgetRelevance(.today, nil, at: sampleTime), 0)
  }
}

/// Letters of one width, a little wider than those of the fonts.
private struct Letters: TextRuler {
  func width(_ text: String, _ face: WidgetFace, _ size: Double) -> Double {
    Double(text.count) * size * (face == .text ? 0.5 : face == .strong ? 0.54 : 0.56)
  }
}

final class WidgetFitTests: XCTestCase {
  private let ruler = Letters()
  /// The inside of the small widgets, from the smallest iPhone to the largest iPad.
  private let sizes = [(113.0, 113.0), (130, 130), (142, 142), (170, 170)]
  private let texts = [0.85, 1, 1.25, 1.6, 2.6]

  private func each(_ check: (_ scales: [Double], _ width: Double, _ height: Double) -> Void) {
    for own in texts {
      for (width, height) in sizes { check(widgetScales(own, most: 1.3), width, height) }
    }
  }

  private func height(_ card: CoverText, badge: String?, rail: Bool) -> Double {
    let words = card.words
    let scale = card.small / 12.5
    var top = Double(card.headingLines) * (card.small + 1) * widgetLine
    if badge != nil && !words.plain { top = max(top, CoverText.badge * scale) }
    var all = top + card.figure * widgetFigure
    all += Double(card.titleLines) * card.text * widgetLine
    all += Double(card.noteLines) * card.small * widgetLine
    if card.below { all += card.small * widgetLine }
    if rail { all += CoverText.rail }
    return all
  }

  /// Every line but a title that may be cut is whole, and all of them have room.
  private func assertWhole(
    _ card: CoverText, _ figure: String, badge: String? = nil, rail: Bool = false,
    _ width: Double, _ height: Double, line: UInt = #line
  ) {
    let words = card.words
    let scale = card.small / 12.5
    let mark =
      badge == nil || words.plain
      ? 0 : max(CoverText.badge * scale, ruler.width(badge!, .serif, 14 * scale) + 12) + 8
    if let heading = words.heading {
      XCTAssertNotNil(
        ruler.lines(heading, .strong, card.small + 1, in: width - mark, most: card.headingLines),
        heading, line: line)
    }
    if let note = words.note {
      XCTAssertNotNil(
        ruler.lines(note, .text, card.small, in: width, most: card.noteLines), note, line: line)
    }
    if let title = words.title {
      if words.cut {
        XCTAssertGreaterThanOrEqual(card.titleLines, 1, line: line)
      } else {
        XCTAssertNotNil(
          ruler.lines(title, .strong, card.text, in: width, most: card.titleLines), title,
          line: line)
      }
    }
    let unit = words.unit.map { ruler.width($0, .strong, card.small) } ?? 0
    let digits = ruler.width(figure, .serif, card.figure)
    XCTAssertLessThanOrEqual(
      card.below ? max(digits, unit) : digits + (unit > 0 ? 7 + unit : 0), width, line: line)
    XCTAssertLessThanOrEqual(
      self.height(card, badge: badge, rail: rail), height, "\(card)", line: line)
  }

  private func jammie(_ to: String, _ notes: String, label: String? = nil) -> JammieNow {
    let day = label.map { #""label":"\#($0)","day":"Wed","# } ?? ""
    return snapshot(
      """
      {"v":1,"jammie":{"stop":"Upper Campus","trips":[{"at":"10:20","route":"10/17","to":"\(to)"},
       {"at":"10:35","route":"4","to":"To Hiddingh Campus"}],"frames":[{"at":0,"trip":0,"count":2,\(day)\(notes)}]}}
      """)!.jammie(at: at(1))!
  }

  func testAnOldTimetableAlwaysSaysSo() {
    let old =
      #""note":"Timetable times, checked 3 days ago","brief":"Timetable, 3 days old","least":"3 days old","warn":true"#
    for to in ["To Claremont", "To Hiddingh Campus"] {
      for label in [nil, "Tomorrow", "Wednesday"] {
        let bus = jammie(to, old, label: label)
        each { scales, width, height in
          let card = CoverText(
            CoverText.bus(bus), figure: "10:20", badge: "10/17", ruler: ruler, scales: scales,
            width: width, height: height)
          XCTAssertTrue(card.words.note?.contains("3 days") == true, "\(card)")
          if let label = label { XCTAssertTrue([label, "Wed"].contains(card.words.unit)) }
          XCTAssertTrue(card.words.title != nil || card.words.heading != nil)
          assertWhole(card, "10:20", badge: "10/17", width, height)
        }
      }
    }
  }

  func testATimetableIsNeverMistakenForABus() {
    let bus = jammie("To Claremont", #""note":"Timetable times","least":"Timetable""#)
    each { scales, width, height in
      let card = CoverText(
        CoverText.bus(bus), figure: "10:20", badge: "10/17", ruler: ruler, scales: scales,
        width: width, height: height)
      XCTAssertTrue(card.words.note?.lowercased().contains("timetable") == true, "\(card)")
      assertWhole(card, "10:20", badge: "10/17", width, height)
    }
  }

  func testAnOldListOfDeadlinesAlwaysSaysSo() {
    let notes = WidgetNotes(
      "Checked 3 days ago, 1 overdue", "Checked 3 days ago", "3 days old", warn: true)
    for title in [
      "Quiz 4: threads and locks", "Second essay on how far the constitution changed the everyday",
    ] {
      for (figure, unit) in [("23:59", "tomorrow"), ("12", "days"), ("Today", nil)] {
        let row = WidgetWork(
          title: title, course: "CSC2002S", figure: figure, unit: unit, weekday: nil,
          when: unit == "days" ? "Friday, 17:00" : nil, soon: false, paint: .navy, crop: 0,
          link: nil, speak: "")
        each { scales, width, height in
          let card = CoverText(
            CoverText.work(row, notes), figure: figure, ruler: ruler, scales: scales,
            width: width, height: height)
          XCTAssertTrue(card.words.note?.contains("3 days") == true, "\(card)")
          XCTAssertEqual(card.words.unit, unit)
          XCTAssertEqual(card.words.title, title)
          assertWhole(card, figure, width, height)
        }
      }
    }
  }

  func testAClassKeepsItsPlaceAndItsDay() throws {
    let sample = try sample()
    let now = try XCTUnwrap(sample.day(at: sampleTime))
    let tomorrow = try XCTUnwrap(sample.day(at: sast("2026-10-20T18:00")))
    each { scales, width, height in
      for (day, rail) in [(now, true), (tomorrow, false)] {
        let head = day.head!
        let card = CoverText(
          CoverText.lesson(head, day, warnings: day.notes.warnings), figure: head.from, rail: rail, ruler: ruler,
          scales: scales, width: width, height: height)
        XCTAssertTrue([day.label, day.weekday].contains(card.words.heading), "\(card)")
        XCTAssertTrue([head.title, head.short].contains(card.words.title))
        XCTAssertEqual(card.words.note, head.place)
        assertWhole(card, head.from, rail: rail, width, height)
      }
    }
  }

  func testThereIsAWholeSentenceWhenThereIsNothingToList() {
    let clear = WidgetMessage(
      title: "Nothing coming up", detail: "Nothing on your timetable up to 1 Nov.",
      short: "Nothing on", brief: "Up to 1 Nov")
    each { scales, width, height in
      let fresh = MessageText(
        clear, WidgetNotes(nil, nil, nil, warn: nil), ruler: ruler, scales: scales, width: width,
        height: height)
      XCTAssertTrue(fresh.detail?.contains("1 Nov") == true)
      XCTAssertGreaterThanOrEqual(fresh.spare, 0)

      let old = MessageText(
        clear, WidgetNotes("Checked 3 days ago", nil, "3 days old", warn: true), ruler: ruler,
        scales: scales, width: width, height: height)
      XCTAssertTrue(old.detail?.contains("3 days") == true, "\(old)")
    }
  }

  func testAWideCoverKeepsItsWarning() {
    let words = WideText.Words(
      titles: ["Parallel and concurrent programming", "CSC2002S"],
      subs: ["CSC2002S · Lecture · Leslie Social 2A", "Leslie Social 2A"],
      warnings: ["Checked 3 days ago", "3 days old"])
    for own in texts {
      for width in [288.0, 306, 338] {
        let card = WideText(
          words, ruler: ruler, scales: widgetScales(own, most: 1.35), width: width, height: 116)
        XCTAssertNotNil(card.warning)
        XCTAssertNotNil(
          ruler.lines(card.title, .serif, card.titleSize, in: width, most: card.titleLines))
      }
    }
  }

  func testOneLineSaysHowOldTheListsOnTodayAre() throws {
    let day = try XCTUnwrap(
      snapshot(#"{"v":1,"day":{"frames":[{"at":0,"note":"Checked 3 days ago","least":"3 days old","warn":true}]}}"#)?
        .day(at: at(1)))
    XCTAssertNil(todayNote(nil, old: nil, fits: { _ in true }))
    // Said once when everything was checked at the same time.
    XCTAssertEqual(
      todayNote(day, old: "Deadlines checked 3 days ago", fits: { _ in true }), "Checked 3 days ago")
    XCTAssertEqual(
      todayNote(day, old: "Deadlines checked yesterday", fits: { _ in true }),
      "Checked 3 days ago. Deadlines checked yesterday")
    XCTAssertEqual(
      todayNote(nil, old: "Deadlines checked yesterday", fits: { _ in true }),
      "Deadlines checked yesterday")
    XCTAssertEqual(todayNote(day, old: nil, fits: { $0.count < 12 }), "3 days old")
  }

  func testARowPrefersItsShortNameToASecondLine() {
    let titles = ["Parallel and concurrent programming", "CSC2002S"]
    let row = RowText(titles, ["Leslie Social 2A"], ruler: ruler, scale: 1, width: 124)
    XCTAssertEqual(row.title, "CSC2002S")
    XCTAssertEqual(row.sub, "Leslie Social 2A")
    XCTAssertEqual(row.height, (RowText.name + RowText.detail) * widgetLine, accuracy: 0.01)
    let long = RowText([titles[0]], [], ruler: ruler, scale: 1, width: 180)
    XCTAssertEqual(long.titleLines, 2)
    XCTAssertNil(long.sub)
    // With little room a long title is worth more than what stands below it.
    let tight = RowText(
      [titles[0]], ["Leslie Social 2A"], ruler: ruler, scale: 1, width: 180, roomy: false)
    XCTAssertEqual(tight.titleLines, 2)
    XCTAssertNil(tight.sub)
  }

  func testRowsAreWholeOrLeftOut() {
    XCTAssertEqual(widgetRows([40, 40, 40], in: 100), 2)
    XCTAssertEqual(widgetRows([], in: 100), 0)
    XCTAssertEqual(widgetRows([40], in: 39), 0)
  }

  func testLinesBreakBetweenWords() {
    XCTAssertEqual(ruler.lines("aaaa bbbb", .text, 10, in: 46, most: 2), 1)
    XCTAssertEqual(ruler.lines("aaaa bbbb", .text, 10, in: 45, most: 2), 2)
    XCTAssertNil(ruler.lines("aaaa bbbb", .text, 10, in: 45, most: 1))
    XCTAssertNil(ruler.lines("aaaaaaaaaa", .text, 10, in: 45, most: 3))
  }
}
