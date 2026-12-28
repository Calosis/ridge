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
    {"v":1,"day":\(frames(100, 200, 300)),"sky":\(frames(100, 250))}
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
    XCTAssertEqual(WidgetSchedule(.upNext, small, from: at(40)).dates, [40, 100, 200, 250, 300].map(at))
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
    XCTAssertEqual(odd.work(at: at(1))?.rows, [])
    XCTAssertEqual(odd.jammie(at: at(1))?.trips, [])
  }

  /// What an older Ridge wrote is still there after an update.
  func testAFileFromAnOlderRidgeStillOpens() throws {
    let old = try XCTUnwrap(
      snapshot(
        """
        {"v":1,"paints":[[4281030032,1,2,3,4,5]],
         "day":{"events":[{"title":"Physics","from":"10:00","paint":0}],
          "frames":[{"at":0,"head":0,"label":"Now","sun":40}]},
         "work":{"items":[{"title":"Quiz","paint":0,"crop":12}],
          "frames":[{"at":0,"rows":[{"item":0,"figure":"23:59","unit":"today"}]}]},
         "sky":{"frames":[{"at":0,"scene":"golden","weekday":"Tuesday"}]}}
        """))
    XCTAssertEqual(old.day(at: at(1))?.on, true)
    XCTAssertNil(old.day(at: at(1))?.calm)
    XCTAssertEqual(old.work(at: at(1))?.rows.first?.title, "Quiz")
    XCTAssertEqual(old.sky(at: at(1))?.light, "golden")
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
    XCTAssertTrue(day.on)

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
    XCTAssertEqual(sample.sky(at: sampleTime)?.light, "day")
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
  /// The small widgets, from the smallest iPhone to the largest iPad.
  private let sizes = [(141.0, 141.0), (158, 158), (170, 170), (200, 200)]
  private let texts = [0.85, 1, 1.25, 1.6, 2.6]

  private func each(_ check: (_ scales: [Double], _ width: Double, _ height: Double) -> Void) {
    for own in texts {
      for (width, height) in sizes { check(widgetScales(own, most: 1.3), width, height) }
    }
  }

  private func said(_ card: SmallText) -> String {
    [card.words.unit, card.words.title, card.words.note].compactMap { $0 }.joined(separator: " | ")
      .replacingOccurrences(of: "\u{A0}", with: " ")
  }

  /// Every line but a title that may be cut is whole, and all of them have room.
  private func assertWhole(
    _ card: SmallText, _ figure: String, _ width: Double, _ height: Double, line: UInt = #line
  ) {
    let inner = width - 2 * WidgetSpace.small
    let small = SmallText.note * card.scale
    if let note = card.words.note {
      XCTAssertNotNil(ruler.lines(note, .text, small, in: inner, most: card.noteLines), note, line: line)
    }
    if let title = card.words.title {
      if card.words.cut {
        XCTAssertGreaterThanOrEqual(card.titleLines, 1, line: line)
      } else {
        XCTAssertNotNil(
          ruler.lines(title, .serif, card.title, in: inner, most: card.titleLines), title, line: line)
      }
    }
    let unit = card.words.unit.map { ruler.width($0, .strong, small) } ?? 0
    let digits = ruler.width(figure, .serif, card.figure)
    XCTAssertLessThanOrEqual(
      card.below ? max(digits, unit) : digits + (unit > 0 ? 8 + unit : 0), inner, line: line)
    XCTAssertLessThanOrEqual(card.height + card.picture, height, said(card), line: line)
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
          let card = SmallText(
            SmallWords.bus(bus), figure: "10:20", ruler: ruler, scales: scales, width: width,
            height: height)
          XCTAssertTrue(said(card).contains("3 days"), said(card))
          XCTAssertEqual(card.words.title, bus.trips[0].place)
          if let label = label { XCTAssertTrue([label, "Wed"].contains(card.words.unit)) }
          assertWhole(card, "10:20", width, height)
        }
      }
    }
  }

  func testATimetableIsNeverMistakenForABus() {
    let bus = jammie("To Claremont", #""note":"Timetable times","least":"Timetable""#)
    each { scales, width, height in
      let card = SmallText(
        SmallWords.bus(bus), figure: "10:20", ruler: ruler, scales: scales, width: width,
        height: height)
      XCTAssertTrue(card.words.note?.lowercased().contains("timetable") == true, said(card))
      assertWhole(card, "10:20", width, height)
    }
    let ride = WidgetRow(ride: bus.trips[0], bus)
    XCTAssertEqual(ride.titles, ["Jammie to Claremont"])
    XCTAssertTrue(ride.details.allSatisfy { $0.contains("Timetable") })
  }

  private func work(_ title: String, _ figure: String, _ unit: String?) -> WidgetWork {
    WidgetWork(
      title: title, course: "CSC2002S", figure: figure, unit: unit, weekday: nil,
      when: unit == "days" ? "Friday, 17:00" : nil, soon: false, link: nil, speak: "")
  }

  func testAnOldListOfDeadlinesAlwaysSaysSo() {
    let notes = WidgetNotes(
      "Checked 3 days ago, 1 overdue", "Checked 3 days ago", "3 days old", warn: true)
    for title in [
      "Quiz 4: threads and locks", "Second essay on how far the constitution changed the everyday",
    ] {
      for (figure, unit) in [("23:59", "tomorrow"), ("12", "days"), ("Today", nil)] {
        let row = work(title, figure, unit)
        each { scales, width, height in
          let card = SmallText(
            SmallWords.work(row, notes), figure: figure, ruler: ruler, scales: scales, width: width,
            height: height)
          XCTAssertTrue(said(card).contains("3 days"), said(card))
          XCTAssertEqual(card.words.unit, unit)
          XCTAssertTrue([title, "CSC2002S"].contains(card.words.title))
          assertWhole(card, figure, width, height)
        }
      }
    }
  }

  func testWhatIsOverdueIsNotMistakenForWhatIsNext() {
    let notes = WidgetNotes("Checked 08:12, 1 overdue", "Checked 08:12", nil, warn: false)
    let quiz = work("Quiz 4", "23:59", "today")
    XCTAssertEqual(SmallWords.work(quiz, notes)[0].first?.note, "And 1 overdue")
    XCTAssertEqual(LeadWords.work(quiz, notes, tall: false)[0].afters, ["And 1 overdue", nil])
    XCTAssertEqual(LeadWords.work(quiz, notes, tall: false)[0].tops, [nil])

    let old = WidgetNotes("Checked 3 days ago, 1 overdue", "Checked 3 days ago", nil, warn: true)
    XCTAssertEqual(LeadWords.work(quiz, old, tall: true)[0].tops, ["Checked 3 days ago"])
  }

  func testAClassKeepsItsPlaceAndItsDay() throws {
    let sample = try sample()
    let now = try XCTUnwrap(sample.day(at: sampleTime))
    let tomorrow = try XCTUnwrap(sample.day(at: sast("2026-10-20T18:00")))
    XCTAssertFalse(tomorrow.on)
    each { scales, width, height in
      for day in [now, tomorrow] {
        let head = day.head!
        let card = SmallText(
          SmallWords.lesson(head, day), figure: head.from, ruler: ruler, scales: scales,
          width: width, height: height)
        XCTAssertTrue([day.label, day.weekday].contains(card.words.unit), said(card))
        XCTAssertTrue([head.title, head.short].contains(card.words.title))
        XCTAssertEqual(card.words.note, head.place)
        assertWhole(card, head.from, width, height)
      }
    }
  }

  func testThePictureGivesWayToTheWords() {
    let quiz = work("Quiz 4: threads and locks", "23:59", "today")
    func picture(_ scales: [Double]) -> Double {
      SmallText(
        SmallWords.work(quiz, .none), figure: "23:59", ruler: ruler, scales: scales, width: 170,
        height: 170
      ).picture
    }
    XCTAssertGreaterThan(picture([1]), 0)
    XCTAssertEqual(picture([1.6]), 0)
  }

  func testThereIsAWholeSentenceWhenThereIsNothingToList() {
    let clear = WidgetMessage(
      title: "Nothing coming up", detail: "Nothing on your timetable up to 1 Nov.",
      short: "Nothing on", brief: "Up to 1 Nov")
    each { scales, width, height in
      let (inner, room) = (width - 32, height - 26)
      let fresh = MessageText(
        clear, .none, ruler: ruler, scales: scales, width: inner, height: room,
        pictures: [height * 0.4, 0])
      XCTAssertTrue(fresh.detail?.contains("1 Nov") == true)
      XCTAssertLessThanOrEqual(fresh.height + fresh.picture, room)

      let old = MessageText(
        clear, WidgetNotes("Checked 3 days ago", nil, "3 days old", warn: true), ruler: ruler,
        scales: scales, width: inner, height: room)
      XCTAssertTrue(old.detail?.contains("3 days") == true, "\(old)")
    }
  }

  // The larger widgets

  private func page(
    _ leads: [LeadWords], _ rows: [WidgetRow] = [], beside: [[WidgetRow]] = [],
    notes: [String] = [], scale: Double = 1, _ width: Double, _ height: Double
  ) -> PageText? {
    PageText(
      rows: rows, beside: beside, notes: notes, ruler: ruler, scale: scale, width: width,
      height: height
    ) { inner, fits in
      for lead in leads {
        if let text = lead.first(ruler, scale, in: inner, where: { fits(.words($0)) }) {
          return .words(text)
        }
      }
      return nil
    }
  }

  /// The picture, the words and the space around them are as high as the widget.
  private func assertRoom(_ page: PageText, _ height: Double, line: UInt = #line) {
    let rows = page.rows.isEmpty ? 0 : WidgetSpace.ruled + PageText.height(page.rows)
    let body = max(page.lead.height + rows, PageText.height(page.side))
    let foot = page.note == nil ? 0 : Double(page.noteLines) * PageText.note * page.scale * widgetLine + 4
    XCTAssertLessThanOrEqual(
      page.picture + WidgetSpace.top + body + foot + WidgetSpace.bottom, height + 0.01, line: line)
  }

  func testAPageShowsWhatHasRoom() throws {
    let day = try XCTUnwrap(sample().day(at: sampleTime))
    let leads = LeadWords.lesson(try XCTUnwrap(day.head), day)
    let rows = WidgetRow.day(day, more: true)
    XCTAssertEqual(rows.first?.figure, "12:00")
    for (width, height, scale) in [
      (292.0, 141.0, 1.0), (338, 158, 1), (364, 170, 1.2), (292, 311, 1), (338, 354, 1), (338, 354, 1.35),
      (364, 382, 1), (634, 305, 1),
    ] {
      let page = try XCTUnwrap(page(leads, rows, scale: scale, width, height), "\(width) \(height)")
      assertRoom(page, height)
      XCTAssertGreaterThan(page.picture, 40)
      XCTAssertEqual(page.rows.isEmpty && page.side.isEmpty, height < 200)
      XCTAssertNotEqual(page.rows.last?.row.heading, true)
      if case .words(let lead) = page.lead {
        // What comes next is said once: in a row, or below the class.
        XCTAssertFalse(lead.after != nil && !(page.rows + page.side).isEmpty)
        XCTAssertTrue(lead.detail?.hasPrefix("Leslie Social 2A") == true)
        XCTAssertLessThanOrEqual(lead.column, page.column)
      } else {
        XCTFail("A class leads")
      }
    }
    XCTAssertFalse(try XCTUnwrap(page(leads, rows, 634, 305)).side.isEmpty)
  }

  func testTodayHasOneOfEachBeforeASecondOne() throws {
    let sample = try sample()
    let day = try XCTUnwrap(sample.day(at: sampleTime))
    let due = try XCTUnwrap(sample.work(at: sampleTime)).rows.map { WidgetRow($0, due: true) }
    let bus = try XCTUnwrap(sample.jammie(at: sampleTime))
    let rides = bus.trips.map { WidgetRow(ride: $0, bus) }
    let page = try XCTUnwrap(
      page(
        LeadWords.glance(day.head!, day), WidgetRow.day(day, more: false), beside: [due, rides], 338,
        354))
    assertRoom(page, 354)
    let shown = page.rows.map(\.row)
    XCTAssertTrue(shown.contains(due[0]) && shown.contains(rides[0]))
    XCTAssertEqual(shown.map(\.moment), shown.map(\.moment).sorted())
    XCTAssertEqual(due[0].details.first, "Due today · CSC2002S")
  }

  func testAnOldListSaysSoOnAPage() throws {
    let bus = jammie(
      "To Claremont",
      #""note":"Timetable times, checked 3 days ago","brief":"Timetable, 3 days old","least":"3 days old","warn":true"#)
    let notes = WidgetNotes("Checked 3 days ago", nil, "3 days old", warn: true)
    let quiz = work("Second essay on how far the constitution changed", "23:59", "tomorrow")
    for (width, height) in [(292.0, 141.0), (338, 158), (338, 354)] {
      for leads in [LeadWords.bus(bus), LeadWords.work(quiz, notes, tall: height > 220)] {
        for scale in [1, 1.35] {
          guard let page = page(leads, scale: scale, width, height) else { continue }
          guard case .words(let lead) = page.lead else { return XCTFail("Something leads") }
          let said = [lead.top, lead.detail].compactMap { $0 }.joined(separator: " | ")
          XCTAssertTrue(said.contains("3 days"), said)
        }
      }
    }
  }

  func testOneLineSaysHowOldTheListsOnTodayAre() throws {
    let day = try XCTUnwrap(
      snapshot(#"{"v":1,"day":{"frames":[{"at":0,"note":"Checked 3 days ago","least":"3 days old","warn":true}]}}"#)?
        .day(at: at(1)))
    XCTAssertEqual(todayNotes(nil, old: nil), [])
    // Said once when everything was checked at the same time.
    XCTAssertEqual(
      todayNotes(day, old: "Deadlines checked 3 days ago"), ["Checked 3 days ago", "3 days old"])
    XCTAssertEqual(
      todayNotes(day, old: "Deadlines checked yesterday").first,
      "Checked 3 days ago. Deadlines checked yesterday")
    XCTAssertEqual(todayNotes(nil, old: "Deadlines checked yesterday"), ["Deadlines checked yesterday"])
  }

  func testARowPrefersItsShortNameToASecondLine() throws {
    var row = WidgetRow(try XCTUnwrap(sample().day(at: sampleTime)?.head))
    XCTAssertEqual(row.titles, ["Parallel and concurrent programming", "CSC2002S"])
    for slim in [true, false] {
      let text = RowText(row, ruler, 1, in: 130, slim: slim)
      XCTAssertEqual(text.title, "CSC2002S")
      XCTAssertEqual(text.detail, "Leslie Social 2A")
    }
    // The name of a deadline has no short one. It gets the lines of its details.
    row = WidgetRow(work("Parallel and concurrent programming", "2", "days"))
    XCTAssertEqual(row.figure, "2 days")
    let long = RowText(row, ruler, 1, in: 180, slim: true)
    XCTAssertEqual(long.titleLines, 2)
    XCTAssertNil(long.detail)
  }

  func testAPlaceLosesItsFloorBeforeItsName() {
    XCTAssertEqual(
      placeNames("Leslie Social, Room 4B, second floor"),
      ["Leslie Social, Room 4B, second floor", "Leslie Social, Room 4B", "Leslie Social"])
    XCTAssertEqual(placeNames(nil), [])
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
