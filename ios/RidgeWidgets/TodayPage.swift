import SwiftUI
import WidgetKit

/// The day at a glance: the next class, what is due and the next Jammie.
struct TodayPage: View {
  enum Size {
    case small, medium, large, wide
  }

  let day: DayNow?
  let work: WorkNow?
  let bus: JammieNow?
  let sky: SkyNow?
  let size: Size
  let look: Look

  static let link = "ridge://open/today"

  private var empty: Bool { day == nil && work == nil && bus == nil }
  private var scene: String { sky?.scene ?? "navy" }

  var body: some View {
    if empty {
      MessagePage(say: .empty, link: TodayPage.link, look: look)
    } else {
      switch size {
      case .small: small
      case .medium: medium
      case .large: large
      case .wide: wide
      }
    }
  }

  // Rows

  private var firstBus: WidgetRow? {
    guard let bus = bus, let next = bus.trips.first else { return nil }
    return WidgetRow(ride: next, bus)
  }

  private var firstWork: WidgetRow? { work?.rows.first.map { WidgetRow($0) } }

  private func note(_ width: Double, _ size: Double) -> String? {
    todayNote(day, old: work?.old) {
      fontRuler.fits($0, .text, size, in: width)
    }
  }

  // Small: the sky, and one thing on the paper below it

  /// How much of the small widget is paper.
  private static let paper = 0.52

  private var small: some View {
    WidgetPage(link: day?.head?.link ?? TodayPage.link) {
      GeometryReader { space in
        let height = Double(space.size.height)
        let width = Double(space.size.width) - 28
        let scale = min(look.text, 1.15)
        VStack(alignment: .leading, spacing: 0) {
          DateLines(sky: sky, look: look, size: 19 * scale, width: width)
            .padding(.top, 13)
          Spacer(minLength: 0)
          SmallToday(day: day, work: firstWork, bus: firstBus, look: look, width: width,
            height: height * TodayPage.paper - 14)
        }
        .padding(.horizontal, widgetEdge)
        .padding(.bottom, 12)
      }
    } back: {
      GeometryReader { space in
        Landscape(
          scene: scene, look: look, anchor: 0.78, zoom: 0.58,
          paper: Double(space.size.height) * TodayPage.paper)
      }
    }
  }

  // Medium: the sky at the left, and three rows

  private var medium: some View {
    WidgetPage(link: TodayPage.link) {
      Split(look: look) {
        SkyPanel(sky: sky, scene: scene, look: look, size: 20)
      } side: {
        let rows = rows(most: 3)
        if day?.head == nil && rows.count < 2 {
          message.padding(.top, 3)
        } else {
          SideList(rows: rows, foot: notes, spare: false, look: look)
        }
      }
    } back: {
      look.canvas
    }
  }

  private var notes: [String] {
    [note(1000, 12), note(150, 12)].compactMap { $0 }
  }

  private func lesson(_ event: WidgetEvent) -> WidgetRow {
    var row = WidgetRow(event)
    // Without its day, a class of tomorrow would look like one of today.
    if let day = day, day.weekday != nil {
      row.subs = row.subs.prefix(1).map { "\(day.label), \($0)" } + [day.label]
      row.speak = "\(day.label): \(event.speak)"
    }
    return row
  }

  /// One of each, in the order of time.
  private func rows(most: Int) -> [WidgetRow] {
    var rows: [WidgetRow] = []
    if let head = day?.head { rows.append(lesson(head)) }
    if let work = firstWork { rows.append(work) }
    if let bus = firstBus { rows.append(bus) }
    if rows.count < most, let exam = day?.exam { rows.append(WidgetRow(exam)) }
    return inTime(Array(rows.prefix(most)))
  }

  // Large: a view of the bay, the class on its cover, and the rest below

  private var large: some View {
    WidgetPage(link: TodayPage.link) {
      GeometryReader { space in
        let width = Double(space.size.width) - 32
        VStack(alignment: .leading, spacing: 0) {
          DateLines(sky: sky, look: look, size: 25 * min(look.text, 1.2), width: width)
            .padding(.top, 15)
            .padding(.leading, 2)
            .frame(height: TodayPage.header, alignment: .topLeading)
          // The three rows below it need 117 at the usual text size.
          lead.frame(
            height: day?.head == nil
              ? 92 : min(max(112, space.size.height - TodayPage.header - 142), 144))
          list(more, width).padding(.top, 12)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 13)
      }
    } back: {
      GeometryReader { space in
        Landscape(
          scene: scene, look: look, anchor: 0.66, zoom: 1,
          paper: Double(space.size.height - TodayPage.header) + 4)
      }
    }
  }

  static let header: CGFloat = 92

  /// The class that is on or the next one, or why there is none.
  @ViewBuilder private var lead: some View {
    if let day = day, let head = day.head {
      Panel(paint: head.paint, crop: head.crop, look: look, inset: 14) {
        WideCover(
          label: day.label,
          words: .init(
            titles: distinct([head.title, head.short ?? head.title]),
            subs: EventWords.subs(head)),
          figure: head.from, event: head, sun: day.sun, look: look)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: "\(day.label): \(head.speak)"))
      .opens(head.link)
    } else {
      message
        .padding(14)
        .background {
          RoundedRectangle(cornerRadius: 15, style: .continuous).fill(look.surface)
        }
        .opens(day?.say?.link)
    }
  }

  /// Why there is no class to show.
  private var message: some View {
    MessageCard(
      say: day?.say ?? .empty, notes: day?.notes ?? WidgetNotes(nil, nil, nil, warn: nil),
      look: look)
  }

  /// One of each and then more, in the order of time.
  private var more: [WidgetRow] {
    var rows = (day?.then ?? []).prefix(1).map { lesson($0) } + due(1) + rides(1)
    if rows.count < 3, let exam = day?.exam { rows.append(WidgetRow(exam)) }
    if rows.count < 3, let work = work?.rows.dropFirst().first { rows.append(WidgetRow(work)) }
    return inTime(rows)
  }

  /// The next deadlines, or why there are none.
  private func due(_ most: Int) -> [WidgetRow] {
    guard let work = work else { return [] }
    return work.rows.isEmpty
      ? [work.say.map { WidgetRow($0) }].compactMap { $0 }
      : work.rows.prefix(most).map { WidgetRow($0) }
  }

  /// The next buses, or why there are none.
  private func rides(_ most: Int) -> [WidgetRow] {
    guard let bus = bus else { return [] }
    return bus.trips.isEmpty
      ? [bus.say.map { WidgetRow($0) }].compactMap { $0 }
      : bus.trips.prefix(most).map { WidgetRow(ride: $0, bus) }
  }

  private func list(_ rows: [WidgetRow], _ width: Double) -> some View {
    SideList(
      rows: rows, foot: [note(width, 12 * min(look.text, 1.2))].compactMap { $0 },
      spare: false, look: look)
  }

  // Extra large, on an iPad: the bay and the class, beside the lists

  private var wide: some View {
    WidgetPage(link: TodayPage.link) {
      GeometryReader { space in
        let half = (Double(space.size.width) - 16) * 0.5
        HStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 10) {
            SkyPanel(sky: sky, scene: scene, look: look, size: 28, zoom: 1.05)
            lead.frame(height: CGFloat(118 * min(look.text, 1.15)))
          }
          .padding(12)
          .frame(width: CGFloat(half))
          list(all, Double(space.size.width) - half - 30)
            .padding(.vertical, 18)
            .padding(.leading, 10)
            .padding(.trailing, 20)
        }
      }
    } back: {
      look.canvas
    }
  }

  private var all: [WidgetRow] {
    let classes = (day?.then ?? []).prefix(3).map { lesson($0) }
    let exams = (day?.exam).map { [WidgetRow($0)] } ?? []
    return inTime(classes + due(2) + rides(2) + exams)
  }
}

/// "Tuesday" and the date, on the sky or on paper.
private struct DateLines: View {
  let sky: SkyNow?
  let look: Look
  let size: Double
  let width: Double

  var body: some View {
    let color = Landscape.bright(sky?.scene ?? "navy", look)
      ? Color(argb: 0xFF0F_1C2E) : Color(argb: 0xFFF5_EEE2)
    VStack(alignment: .leading, spacing: 0) {
      if let weekday = sky?.weekday, let date = sky?.date {
        Words(weekday, .serif, fontRuler.fits(weekday, .serif, size, in: width) ? size : size * 0.8)
          .accented()
        Words(date, .strong, max(12, size * 0.58))
      } else {
        // Ridge has not been opened for so long that a date could be wrong.
        Words("Ridge", .serif, size)
      }
    }
    .foregroundStyle(look.painted ? color : Color.white)
  }
}

private struct SkyPanel: View {
  let sky: SkyNow?
  let scene: String
  let look: Look
  let size: Double
  var zoom = 1.5

  var body: some View {
    GeometryReader { space in
      DateLines(
        sky: sky, look: look, size: size * min(look.text, 1.15),
        width: Double(space.size.width) - 24
      )
      .padding(12)
      .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
      .background {
        if look.painted {
          Landscape(scene: scene, look: look, anchor: 0.6, zoom: zoom, framed: true)
        } else {
          ZStack {
            look.surface
            Horizon(look: look)
          }
        }
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
  }
}

/// The one thing that matters most now, on the paper of the smallest widget.
private struct SmallToday: View {
  let day: DayNow?
  let work: WidgetRow?
  let bus: WidgetRow?
  let look: Look
  let width: Double
  let height: Double

  var body: some View {
    if let day = day, let head = day.head {
      let text = SmallText(head, day, scales: look.scales(1.24), width: width, height: height)
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Figure(head.from, 20 * text.scale).foregroundStyle(look.tone(head.paint))
          Words(text.label, .strong, 12.5 * text.scale).foregroundStyle(look.ink2)
        }
        .padding(.bottom, 5)
        Words(text.row.title, .strong, RowText.name * text.scale, lines: text.row.titleLines)
          .foregroundStyle(look.ink)
          .privacySensitive()
        if let sub = text.row.sub {
          Words(sub, .text, RowText.detail * text.scale, lines: text.row.subLines)
            .foregroundStyle(look.ink2)
            .privacySensitive()
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        Text(
          verbatim: (["\(day.label): \(head.speak)"] + day.notes.warnings.prefix(1))
            .joined(separator: ". ")))
    } else {
      let say = day?.say ?? .empty
      MessageCard(say: say, notes: day?.notes ?? WidgetNotes(nil, nil, nil, warn: nil), look: look)
        .frame(height: CGFloat(height))
    }
  }

  private struct SmallText {
    let label: String
    let row: RowText
    let scale: Double

    init(_ head: WidgetEvent, _ day: DayNow, scales: [Double], width: Double, height: Double) {
      let titles = distinct([head.title, head.short ?? head.title])
      let place = [head.place ?? head.detail].compactMap { $0 }
      let warnings = day.notes.warnings
      let subs = warnings.isEmpty ? place : placed(place.first, warnings)
      var found: SmallText?
      for (scale, roomy) in scales.flatMap({ [($0, true), ($0, false)] }) where found == nil {
        let room = width - fontRuler.width(head.from, .serif, 20 * scale) - 8
        let labels = [day.label, day.weekday ?? day.label]
        guard let label = fontRuler.whole(labels, .strong, 12.5 * scale, in: room) else { continue }
        let row = RowText(
          titles, subs, ruler: fontRuler, scale: scale, width: width, roomy: roomy,
          strict: !warnings.isEmpty)
        if row.height + 20 * scale * widgetFigure + 5 <= height {
          found = SmallText(label: label, row: row, scale: scale)
        }
      }
      self =
        found
        ?? SmallText(
          label: day.weekday ?? day.label,
          row: RowText([titles.last ?? ""], subs.suffix(1), ruler: fontRuler, scale: 1, width: width),
          scale: 1)
    }

    private init(label: String, row: RowText, scale: Double) {
      self.label = label
      self.row = row
      self.scale = scale
    }
  }
}
