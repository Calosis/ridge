import SwiftUI

// Pieces that more than one widget is made of.

/// How far the content of a widget stays from its edge.
let widgetEdge: CGFloat = 14

/// The line from the start to the end of a class. The sun travels on it while
/// the class is on.
struct Rail: View {
  let sun: Int?
  let to: String?
  let size: Double

  var body: some View {
    HStack(spacing: 7) {
      Canvas { context, space in
        let y = space.height / 2
        let end = space.width - 1.5
        func line(to x: CGFloat, _ alpha: Double) {
          var path = Path()
          path.move(to: CGPoint(x: 1.5, y: y))
          path.addLine(to: CGPoint(x: x, y: y))
          context.stroke(
            path, with: .color(Look.cream.opacity(alpha)),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        line(to: end, 0.32)
        guard let sun = sun else { return }
        let x = min(max(space.width * CGFloat(sun) / 100, 8), space.width - 8)
        line(to: x, 0.85)
        for (radius, alpha) in [(CGFloat(8), 0.3), (5, 1.0)] {
          context.fill(
            Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)),
            with: .color(Look.sun.opacity(alpha)))
        }
      }
      if let to = to {
        Text(verbatim: to).font(WidgetFace.strong.font(size)).lineLimit(1).fixedSize()
      }
    }
    .frame(height: CGFloat(CoverText.rail))
  }
}

/// The number of a route, on a cover.
struct Badge: View {
  let route: String
  let scale: Double

  var body: some View {
    Text(verbatim: route)
      .font(WidgetFace.serif.font(14 * scale))
      .lineLimit(1)
      .fixedSize()
      .padding(.horizontal, 6)
      .frame(
        minWidth: CGFloat(CoverText.badge * scale), minHeight: CGFloat(CoverText.badge * scale),
        maxHeight: CGFloat(CoverText.badge * scale))
      .overlay {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(Look.cream.opacity(0.55), lineWidth: 1.25)
      }
  }
}

/// What a cover says. The painted paper itself lies behind it.
struct CoverCard: View {
  let tiers: [[CoverText.Words]]
  let figure: String
  var badge: String?
  var event: WidgetEvent?
  var sun: Int?
  let look: Look

  var body: some View {
    GeometryReader { space in
      let text = CoverText(
        tiers, figure: figure, badge: badge, rail: event?.to != nil, ruler: fontRuler,
        scales: look.scales(1.3), width: Double(space.size.width),
        height: Double(space.size.height))
      card(text)
        .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
    }
    .foregroundStyle(Look.cream)
  }

  @ViewBuilder private func card(_ text: CoverText) -> some View {
    let words = text.words
    let mark = words.plain ? nil : badge
    VStack(alignment: .leading, spacing: 0) {
      if words.heading != nil || mark != nil {
        HStack(alignment: .top, spacing: 0) {
          if let heading = words.heading {
            Words(heading, .strong, text.small + 1, lines: text.headingLines)
          }
          Spacer(minLength: mark == nil ? 0 : 8)
          if let mark = mark {
            Badge(route: mark, scale: text.small / 12.5)
          }
        }
        .padding(.bottom, CGFloat(CoverText.gap) + 2)
      }
      HStack(alignment: .firstTextBaseline, spacing: 7) {
        Figure(figure, text.figure)
        if let unit = words.unit, !text.below {
          Words(unit, .strong, text.small)
            .padding(.vertical, -4)
        }
      }
      if let unit = words.unit, text.below {
        Words(unit, .strong, text.small).padding(.top, 3)
      }
      if let event = event, event.to != nil {
        Rail(sun: sun, to: event.to, size: text.small).padding(.top, CGFloat(CoverText.gap))
      }
      Spacer(minLength: 0)
      if let title = words.title {
        Words(title, .strong, text.text, lines: text.titleLines).privacySensitive()
      }
      if let note = words.note {
        Words(note, .text, text.small, lines: text.noteLines)
          .foregroundStyle(Look.cream2)
          .padding(.top, 1)
          .privacySensitive()
      }
    }
  }
}

/// A cover on the paper of a larger widget.
struct Panel<Content: View>: View {
  let paint: WidgetPaint
  let crop: Int
  let look: Look
  var inset: CGFloat = 12
  @ViewBuilder let content: () -> Content

  var body: some View {
    content()
      .padding(inset)
      .background { CutPaper(color: look.cover(paint), crop: crop, look: look) }
      .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
  }
}

/// A cover as wide as the widget, when there is nothing to list beside it.
struct WideCover: View {
  let label: String
  let words: WideText.Words
  let figure: String
  var unit: String?
  var badge: String?
  var event: WidgetEvent?
  var sun: Int?
  let look: Look

  var body: some View {
    GeometryReader { space in
      let text = WideText(
        words, ruler: fontRuler, scales: look.scales(1.35), width: Double(space.size.width),
        height: Double(space.size.height))
      VStack(alignment: .leading, spacing: 0) {
        Words(label, .strong, WideText.heading * text.scale)
          .foregroundStyle(Look.cream2)
        Words(text.title, .serif, text.titleSize, lines: text.titleLines)
          .padding(.top, 2)
          .privacySensitive()
        if let sub = text.sub {
          Words(sub, .text, WideText.heading * text.scale)
            .foregroundStyle(Look.cream2)
            .privacySensitive()
        }
        if let warning = text.warning {
          Words(warning, .text, 12.5 * text.scale).foregroundStyle(Look.cream2)
        }
        Spacer(minLength: 0)
        HStack(spacing: 10) {
          Figure(figure, WideText.foot * text.scale).layoutPriority(1)
          if let unit = unit { Words(unit, .strong, WideText.heading * text.scale) }
          if let event = event, event.to != nil {
            Rail(sun: sun, to: event.to, size: WideText.heading * text.scale)
          } else {
            Spacer(minLength: 0)
          }
          if let badge = badge { Badge(route: badge, scale: text.scale) }
        }
      }
      .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
    }
    .foregroundStyle(Look.cream)
  }
}

/// One thing in a list, and what stands before it.
struct WidgetRow: Equatable {
  enum Lead: Equatable {
    case time(String)
    /// "3" over "days", or "17:00" over "today"
    case leaf(String, String?)
    case nothing
  }

  let lead: Lead
  let paint: WidgetPaint
  let titles: [String]
  var subs: [String]
  var link: String?
  var speak: String
  var personal = true
  /// What stands below the title may not be left out.
  var strict = false
  var moment = WidgetMoment.last
  /// Where there is no room for all rows, those with the highest go first.
  var rank = 0

  init(_ event: WidgetEvent) {
    lead = .time(event.from)
    paint = event.paint
    titles = distinct([event.title, event.short ?? event.title])
    subs = [event.place, event.detail].compactMap { $0 }
    link = event.link
    speak = event.speak
    moment = event.moment
  }

  /// An exam keeps its day, because it is not in a list of that day.
  init(_ exam: DayNow.Exam) {
    let event = exam.event
    lead = .time(event.from)
    paint = event.paint
    titles = [exam.label]
    subs = distinct([event.short.map { "\($0) · \(event.title)" }, event.short, event.title])
      .compactMap { $0 }
    link = event.link
    speak = "\(exam.label), \(event.speak)"
  }

  init(_ work: WidgetWork) {
    // "Thu" is short enough for a leaf, "Thursday" and "tomorrow" are not.
    lead = .leaf(work.figure, work.weekday ?? work.unit)
    paint = work.paint
    titles = [work.title]
    subs = [work.course.flatMap { course in work.when.map { "\(course) · \($0)" } }, work.course]
      .compactMap { $0 }
    link = work.link
    speak = work.speak
    moment = work.moment
  }

  /// Why there is nothing to list, beside things that there are.
  init(_ say: WidgetMessage) {
    lead = .nothing
    paint = .navy
    titles = distinct([say.title, say.short ?? say.title])
    subs = [say.detail]
    link = say.link
    speak = "\(say.title). \(say.detail)"
    personal = false
  }

  /// One of the buses after the first. What is known about them stands below
  /// the list.
  init(_ trip: WidgetTrip, _ bus: JammieNow) {
    lead = .time(trip.at)
    paint = trip.paint
    titles = [trip.place]
    let day = bus.label.map { "\($0). " } ?? ""
    subs = ["\(day)Route \(trip.route)"]
    speak = "\(day)\(trip.at), \(trip.to), route \(trip.route)"
    personal = false
  }

  /// A bus among other things. It says itself that this is a timetable.
  init(ride trip: WidgetTrip, _ bus: JammieNow) {
    lead = .time(trip.at)
    paint = trip.paint
    titles = [trip.place]
    let day = bus.label.map { "\($0). " } ?? ""
    let short = bus.weekday.map { "\($0). " } ?? ""
    let notes = bus.notes.all
    subs = notes.map { "\(day)Jammie \(trip.route). \($0)" }
      + notes.map { "\(short)Jammie \(trip.route). \($0)" }
      + notes.suffix(1).map { "\(short)\(trip.route). \($0)" }
    link = bus.link
    speak = [
      "\(day)\(trip.at), \(trip.to), route \(trip.route)", bus.stop.map { "from \($0)" },
    ].compactMap { $0 }.joined(separator: ", ") + (bus.notes.all.first.map { ". \($0)" } ?? "")
    strict = true
    moment = trip.moment
  }
}

/// The rows in the order of time. The order they had says which matter most.
func inTime(_ rows: [WidgetRow]) -> [WidgetRow] {
  var ranked = rows
  for index in ranked.indices { ranked[index].rank = index }
  return ranked.sorted { one, other in
    one.moment == other.moment ? one.rank < other.rank : one.moment < other.moment
  }
}

/// Rows, and how many of them there is room for.
struct RowList: View {
  let rows: [WidgetRow]
  let look: Look
  let width: Double
  let height: Double
  var most = 1.35

  static let gap = 8.0

  /// Between a time and what it stands for.
  private static let space = 10.0

  private struct Line {
    let row: WidgetRow
    let text: RowText
    let lead: Double
  }

  /// All rows with all their titles if there is room for them, even in smaller
  /// text. Else the way that shows most of them.
  private var lines: [Line] {
    let ways: [[Line]] = look.scales(most).flatMap { scale in
      [fitting(all(scale, roomy: true)), fitting(all(scale, roomy: false))]
    }
    for way in ways where way.count == rows.count && !way.contains(where: { $0.text.cut }) {
      return way
    }
    var best: [Line] = []
    for way in ways where way.count > best.count {
      // Two rows in large text say more than three in small text.
      let scale = way.first?.text.scale ?? 0
      if best.count < 2 || scale >= 1.15 || scale == best.first?.text.scale {
        best = way
      }
    }
    return best
  }

  /// Those that there is room for, the ones that matter most first, still in
  /// their order.
  private func fitting(_ all: [Line]) -> [Line] {
    let order = all.indices.sorted { one, other in
      let (a, b) = (all[one].row.rank, all[other].row.rank)
      return a == b ? one < other : a < b
    }
    let heights = order.map { all[$0].text.height + RowList.gap }
    let kept = Set(order.prefix(widgetRows(heights, in: height + RowList.gap)))
    return all.indices.filter { kept.contains($0) }.map { all[$0] }
  }

  private func all(_ scale: Double, roomy: Bool) -> [Line] {
    let widest = rows.map { RowList.lead($0.lead, scale) }.max() ?? 0
    let lead = widest > 0 ? widest + RowList.space : 0
    return rows.map { row in
      Line(
        row: row,
        text: RowText(
          row.titles, row.subs, ruler: fontRuler, scale: scale, width: width - lead,
          least: RowList.least(row.lead, scale), roomy: roomy, strict: row.strict),
        lead: lead)
    }
  }

  private static func lead(_ lead: WidgetRow.Lead, _ scale: Double) -> Double {
    switch lead {
    case .time(let time): return fontRuler.width(time, .serif, 15.5 * scale).rounded(.up) + 1
    case .leaf(let figure, let unit):
      return max(
        34 * scale, fontRuler.width(figure, .serif, leafSize(figure) * scale) + 12,
        fontRuler.width(unit ?? "", .strong, 10.5 * scale) + 12
      ).rounded(.up)
    case .nothing: return 0
    }
  }

  private static func least(_ lead: WidgetRow.Lead, _ scale: Double) -> Double {
    if case .leaf = lead { return 34 * scale }
    return 0
  }

  fileprivate static func leafSize(_ figure: String) -> Double { figure.count > 2 ? 13.5 : 18 }

  var body: some View {
    let lines = self.lines
    VStack(alignment: .leading, spacing: CGFloat(RowList.gap)) {
      ForEach(Array(lines.indices), id: \.self) { index in
        line(lines[index])
      }
    }
    .frame(width: CGFloat(width), alignment: .leading)
  }

  private func line(_ line: Line) -> some View {
    let text = line.text
    return HStack(alignment: leafy(line.row) ? .center : .firstTextBaseline, spacing: 0) {
      if line.lead > 0 {
        LeadView(lead: line.row.lead, paint: line.row.paint, look: look, scale: text.scale)
          .frame(width: CGFloat(line.lead - RowList.space), alignment: .leading)
          .padding(.trailing, CGFloat(RowList.space))
      }
      VStack(alignment: .leading, spacing: 0) {
        Words(text.title, .strong, RowText.name * text.scale, lines: text.titleLines)
          .foregroundStyle(look.ink)
        if let sub = text.sub {
          Words(sub, .text, RowText.detail * text.scale, lines: text.subLines)
            .foregroundStyle(look.ink2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .privacySensitive(line.row.personal)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: line.row.speak))
    .opens(line.row.link)
  }

  private func leafy(_ row: WidgetRow) -> Bool {
    if case .leaf = row.lead { return true }
    return false
  }
}

private struct LeadView: View {
  let lead: WidgetRow.Lead
  let paint: WidgetPaint
  let look: Look
  let scale: Double

  var body: some View {
    switch lead {
    case .time(let time):
      Text(verbatim: time)
        .font(WidgetFace.serif.font(15.5 * scale))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(look.tone(paint))
        .accented()
    case .leaf(let figure, let unit):
      VStack(spacing: 0) {
        Figure(figure, RowList.leafSize(figure) * scale)
        if let unit = unit {
          Words(unit, .strong, 10.5 * scale).padding(.top, 2)
        }
      }
      .foregroundStyle(look.tone(paint))
      .frame(maxWidth: .infinity)
      .frame(height: CGFloat(34 * scale))
      .background {
        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(look.wash(paint))
      }
    case .nothing:
      Color.clear.frame(height: 1)
    }
  }
}

/// A list on paper, with an optional line above it and the state of the list
/// below it.
struct SideList: View {
  var heading: String?
  let rows: [WidgetRow]
  /// The first that fits is shown.
  let foot: [String]
  /// Whether the foot may be left out for one more row.
  var spare = true
  let look: Look

  var body: some View {
    GeometryReader { space in
      let width = Double(space.size.width)
      let scale = min(look.text, 1.2)
      let small = 12 * scale
      let line = small * widgetLine
      let note = fontRuler.whole(foot, .text, small, in: width) ?? (spare ? nil : foot.last)
      let taken = (heading == nil ? 0 : line + 6) + (note == nil ? 0 : line + 8)
      VStack(alignment: .leading, spacing: 0) {
        if let heading = heading {
          Words(heading, .strong, small).foregroundStyle(look.ink3).padding(.bottom, 6)
        }
        RowList(rows: rows, look: look, width: width, height: Double(space.size.height) - taken)
        Spacer(minLength: 0)
        if let note = note {
          Words(note, .text, small).foregroundStyle(look.ink3)
        }
      }
      .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
    }
  }
}

/// There is nothing to list.
struct MessageCard: View {
  let say: WidgetMessage
  let notes: WidgetNotes
  let look: Look

  var body: some View {
    GeometryReader { space in
      let text = MessageText(
        say, notes, ruler: fontRuler, scales: look.scales(1.35),
        width: min(Double(space.size.width), 330), height: Double(space.size.height))
      VStack(alignment: .leading, spacing: 5) {
        Words(text.title, .serif, text.size, lines: text.titleLines)
          .foregroundStyle(look.ink)
        if let detail = text.detail {
          Words(detail, .text, text.small, lines: text.detailLines).foregroundStyle(look.ink2)
        }
      }
      .frame(width: min(space.size.width, 330), alignment: .leading)
      .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
    }
    .accessibilityElement(children: .combine)
  }
}
