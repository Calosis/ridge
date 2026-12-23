import Foundation

/// Ridge's three faces: Literata for times and titles, Hanken Grotesk for the
/// rest.
enum WidgetFace: CaseIterable {
  case serif, text, strong
}

/// How wide text is. The fonts themselves in a widget, plain sums in the tests.
protocol TextRuler {
  func width(_ text: String, _ face: WidgetFace, _ size: Double) -> Double
}

/// The height of a line, as a part of the text size. The fonts in Fonts/ are
/// made with these proportions.
let widgetLine = 1.18

/// The height of a time, from the top to the foot of its digits.
let widgetFigure = 0.76

extension TextRuler {
  /// How many lines the whole of `text` takes. Nil when `most` is too few, or
  /// when a word would have to be broken.
  func lines(_ text: String, _ face: WidgetFace, _ size: Double, in width: Double, most: Int) -> Int?
  {
    // A little is kept back for what a measurement leaves out.
    let room = width - 1
    let space = self.width(" ", face, size)
    var lines = 1
    var used = 0.0
    for word in text.split(separator: " ") {
      let wide = self.width(String(word), face, size)
      if wide > room { return nil }
      if used > 0, used + space + wide > room {
        lines += 1
        used = wide
      } else {
        used += (used > 0 ? space : 0) + wide
      }
    }
    return lines <= most ? lines : nil
  }

  func fits(_ text: String, _ face: WidgetFace, _ size: Double, in width: Double) -> Bool {
    lines(text, face, size, in: width, most: 1) != nil
  }

  /// The first of `texts` that fits on one line. Nil when none does.
  func whole(_ texts: [String], _ face: WidgetFace, _ size: Double, in width: Double) -> String? {
    texts.first { fits($0, face, size, in: width) }
  }
}

/// Everything on a painted cover, with words and sizes that fit it.
struct CoverText: Equatable {
  /// One way to fill a cover.
  struct Words: Equatable {
    var heading: String?
    /// "days", "today" or "Tomorrow", beside the figure.
    var unit: String?
    var title: String?
    var note: String?
    /// The title may end in an ellipsis on its last line.
    var cut = false
    /// Without the number of the route, because the words name it.
    var plain = false
    /// How many lines the heading and the note may take.
    var headingMost = 2
    var noteMost = 2
  }

  let words: Words
  let figure: Double
  let text: Double
  let small: Double
  /// The unit has a line of its own below the figure.
  let below: Bool
  let headingLines: Int
  let titleLines: Int
  let noteLines: Int

  static let gap = 6.0
  static let badge = 26.0
  /// The line from the start to the end of the class that is on.
  static let rail = 18.0

  /// The first of `tiers` with words that fit, at the first of `scales` where
  /// they do. Within a tier, smaller text is better than fewer words.
  init(
    _ tiers: [[Words]], figure: String, badge: String? = nil, rail: Bool = false,
    ruler: TextRuler, scales: [Double], width: Double, height: Double
  ) {
    for tier in tiers {
      for scale in scales {
        for words in tier {
          for below in [false, true] {
            if let fit = CoverText(
              words, figure, badge, rail, ruler, scale, below: below, width, height)
            {
              self = fit
              return
            }
          }
        }
      }
    }
    // Smaller than any widget is. Something has to be cut.
    var words = tiers.last?.last ?? Words()
    words.note = nil
    self.init(
      words: words, figure: 23, text: 13, small: 12, below: false,
      headingLines: 1, titleLines: 1, noteLines: 0)
  }

  private init(
    words: Words, figure: Double, text: Double, small: Double, below: Bool,
    headingLines: Int, titleLines: Int, noteLines: Int
  ) {
    self.words = words
    self.figure = figure
    self.text = text
    self.small = small
    self.below = below
    self.headingLines = headingLines
    self.titleLines = titleLines
    self.noteLines = noteLines
  }

  private init?(
    _ words: Words, _ figure: String, _ badge: String?, _ rail: Bool, _ ruler: TextRuler,
    _ scale: Double, below: Bool, _ width: Double, _ height: Double
  ) {
    if below && words.unit == nil { return nil }
    let mark = words.plain ? nil : badge
    let beside = mark.map { max(CoverText.badge * scale, ruler.width($0, .serif, 14 * scale) + 12) + 8 }
    for (big, medium) in [(34.0, 15.0), (29.0, 15.0), (24.0, 14.0)] {
      let digits = big * scale
      let text = medium * scale
      let small = 12.5 * scale
      let wide = ruler.width(figure, .serif, digits)
      let unit = words.unit.map { ruler.width($0, .strong, small) } ?? 0
      if wide > width || unit > width { continue }
      if !below && unit > 0 && wide + 7 + unit > width { continue }

      var heading = 0
      if let name = words.heading {
        guard
          let lines = ruler.lines(
            name, .strong, small + 1, in: width - (beside ?? 0), most: words.headingMost)
        else { continue }
        heading = lines
      }
      var noteLines = 0
      if let note = words.note {
        guard let lines = ruler.lines(note, .text, small, in: width, most: words.noteMost) else {
          continue
        }
        noteLines = lines
      }

      var room = height - digits * widgetFigure
      let top = max(mark == nil ? 0 : CoverText.badge * scale, Double(heading) * (small + 1) * widgetLine)
      if top > 0 { room -= top + CoverText.gap + 2 }
      if below { room -= small * widgetLine + 3 }
      if rail { room -= CoverText.rail + CoverText.gap }
      if noteLines > 0 { room -= Double(noteLines) * small * widgetLine + 1 }
      // Some air between the time and what it stands for.
      room -= CoverText.gap + 2
      if room < 0 { continue }

      var title = 0
      if let name = words.title {
        let most = min(3, Int(room / (text * widgetLine)))
        if let lines = ruler.lines(name, .strong, text, in: width, most: most) {
          title = lines
        } else if words.cut && most >= 2 {
          // A long name of a real thing may end on its last line.
          title = most
        } else {
          continue
        }
      }
      self.init(
        words: words, figure: digits, text: text, small: small, below: below,
        headingLines: heading, titleLines: title, noteLines: noteLines)
      return
    }
    return nil
  }
}

extension CoverText {
  /// The class that is on, or the next one.
  static func lesson(_ event: WidgetEvent, _ day: DayNow, warnings: [String]) -> [[Words]] {
    let place = event.place ?? event.detail
    let labels = [day.label] + (day.weekday.map { [$0] } ?? [])
    let names = distinct([event.title, event.short ?? event.title])
    // Where to go matters more than the whole name of the course.
    func all(_ notes: [String?], cut: Bool) -> [Words] {
      notes.flatMap { note in
        names.flatMap { name in
          labels.map { Words(heading: $0, title: name, note: note, cut: cut) }
        }
      }
    }
    let full = warnings.isEmpty ? [place] : placed(place, warnings).map(Optional.some)
    let least = [warnings.last]
    return [
      all(full, cut: false), all(full, cut: true), all(least, cut: false), all(least, cut: true),
    ]
  }

  static func work(_ work: WidgetWork, _ notes: WidgetNotes) -> [[Words]] {
    let units = distinct([work.unit, work.weekday].compactMap { $0 }).map(Optional.some)
    var details: [String?] = []
    if let when = work.when {
      details += notes.all.map { "\(when). \($0)" }
      if !notes.warn { details.append(when) }
    }
    details += notes.all.map(Optional.some)
    if !notes.warn { details.append(nil) }

    let lines = notes.warn ? 2 : 1
    func all(_ notes: [String?], cut: Bool) -> [Words] {
      distinct([work.course, nil]).flatMap { course in
        notes.flatMap { note in
          (units.isEmpty ? [nil] : units).map {
            Words(
              heading: course, unit: $0, title: work.title, note: note, cut: cut,
              noteMost: lines)
          }
        }
      }
    }
    return [all(details, cut: false), all(details, cut: true), all([notes.warnings.last], cut: true)]
  }

  /// The next bus where its list stands beside it, with what is known about it.
  static func panel(_ bus: JammieNow) -> [[Words]] {
    guard let next = bus.trips.first else { return [] }
    let days: [String?] = bus.label == nil ? [nil] : [bus.label, bus.weekday ?? bus.label]
    return [
      distinct([bus.stop.map { "From \($0)" }, nil]).flatMap { foot in
        [1, 2].flatMap { most in
          days.map { Words(heading: next.place, unit: $0, title: foot, headingMost: most) }
        }
      },
      days.map { Words(heading: "Route \(next.route)", unit: $0, title: next.place, plain: true) },
      days.map { Words(unit: $0, title: "Route \(next.route)", plain: true) },
    ]
  }

  static func bus(_ bus: JammieNow) -> [[Words]] {
    guard let next = bus.trips.first else { return [] }
    // "Tomorrow" or a weekday. Without it the time would be a wrong one.
    let days: [String?] = bus.label == nil ? [nil] : [bus.label, bus.weekday ?? bus.label]
    let details = bus.notes.all
    let from = bus.stop.map { stop in details.map { "From \(stop). \($0)" } } ?? []
    return [
      (from + details).flatMap { detail in
        days.map { Words(heading: next.place, unit: $0, note: detail) }
      },
      // A wide number, such as 10/17, leaves the destination too little.
      details.flatMap { detail in
        days.map {
          Words(
            heading: "Route \(next.route)", unit: $0, title: next.place, note: detail, plain: true)
        }
      },
      days.map { Words(unit: $0, title: "Route \(next.route)", note: bus.notes.all.last, plain: true) },
    ]
  }
}

extension WidgetTrip {
  /// "Claremont". Every widget shows it like that, because "To Hiddingh Campus"
  /// does not fit everywhere. VoiceOver says the whole of it.
  var place: String { to.hasPrefix("To ") ? String(to.dropFirst(3)) : to }
}

/// A cover as wide as the widget: a name in serif, and the time at its foot.
struct WideText: Equatable {
  struct Words: Equatable {
    let titles: [String]
    /// What stands under the title, the longest first.
    let subs: [String]
    /// The age of an old list. It has its own line and is never left out.
    var warnings: [String] = []
  }

  let title: String
  let titleSize: Double
  let titleLines: Int
  let sub: String?
  let warning: String?
  let scale: Double

  static let heading = 13.5
  static let foot = 22.0

  init(_ words: Words, ruler: TextRuler, scales: [Double], width: Double, height: Double) {
    for wanted in [true, false] {
      for scale in scales {
        let line = WideText.heading * scale * widgetLine
        let warning = ruler.whole(words.warnings, .text, 12.5 * scale, in: width)
        if warning == nil && !words.warnings.isEmpty { continue }

        for title in words.titles {
          // Not "CSC2002S" twice.
          let subs = words.subs.map { without(title, $0) }
          let sub = wanted ? ruler.whole(subs, .text, 13.5 * scale, in: width) : nil
          if wanted && sub == nil && !subs.isEmpty { continue }

          var room = height - line - WideText.foot * scale * widgetFigure - 14
          if warning != nil { room -= line }
          if sub != nil { room -= line }
          for size in [25.0, 22, 19, 17] {
            let most = min(3, Int(room / (size * scale * widgetLine)))
            guard let lines = ruler.lines(title, .serif, size * scale, in: width, most: most) else {
              continue
            }
            self.init(title, size * scale, lines, sub, warning, scale)
            return
          }
        }
      }
    }
    self.init(words.titles.last ?? "", 17, 1, nil, words.warnings.last, 1)
  }

  private init(
    _ title: String, _ size: Double, _ lines: Int, _ sub: String?, _ warning: String?,
    _ scale: Double
  ) {
    self.title = title
    titleSize = size
    titleLines = lines
    self.sub = sub
    self.warning = warning
    self.scale = scale
  }
}

/// One line of a list: what it is, and where or what for.
struct RowText: Equatable {
  let title: String
  let titleLines: Int
  /// The title is too long even for two lines.
  let cut: Bool
  let sub: String?
  let subLines: Int
  let scale: Double
  let height: Double

  static let name = 14.0
  static let detail = 12.5

  /// The first of `titles` that is whole on one line, else the first on two.
  /// Below it the first of `subs` that fits. Without `roomy` that has one line,
  /// or none at all after a long title, unless it is `strict` and has to stay.
  /// `least` is the height of what stands beside the text.
  init(
    _ titles: [String], _ subs: [String], ruler: TextRuler, scale: Double, width: Double,
    least: Double = 0, roomy: Bool = true, strict: Bool = false
  ) {
    func fit(_ texts: [String], _ face: WidgetFace, _ size: Double, _ most: Int) -> (String, Int)? {
      for text in texts {
        if let lines = ruler.lines(text, face, size * scale, in: width, most: most) {
          return (text, lines)
        }
      }
      return nil
    }
    let whole = fit(titles, .strong, RowText.name, 1) ?? fit(titles, .strong, RowText.name, 2)
    let name = whole ?? (titles.last ?? "", 2)
    var more: (String, Int)?
    let subs = subs.map { without(name.0, $0) }
    if roomy {
      more = fit(subs, .text, RowText.detail, 2)
    } else if strict || name.1 == 1 {
      more = fit(subs, .text, RowText.detail, 1) ?? (strict ? fit(subs, .text, RowText.detail, 2) : nil)
    }
    title = name.0
    titleLines = name.1
    cut = whole == nil
    sub = more?.0
    subLines = more?.1 ?? 0
    self.scale = scale
    height = max(
      least,
      (Double(name.1) * RowText.name + Double(more?.1 ?? 0) * RowText.detail) * scale * widgetLine)
  }
}

/// "Lecture", where "CSC2002S · Lecture" stands below "CSC2002S".
private func without(_ title: String, _ sub: String) -> String {
  sub.hasPrefix("\(title) · ") ? String(sub.dropFirst(title.count + 3)) : sub
}

/// Where a class is with how old that is, then its age alone.
func placed(_ place: String?, _ warnings: [String]) -> [String] {
  (place.map { place in warnings.map { "\(place). \($0)" } } ?? []) + warnings
}

/// What to say when there is nothing to list, in whole words.
struct MessageText: Equatable {
  let title: String
  let size: Double
  let titleLines: Int
  let detail: String?
  let small: Double
  let detailLines: Int
  /// Height that is left over, for the mountain.
  let spare: Double

  init(
    _ say: WidgetMessage, _ notes: WidgetNotes, ruler: TextRuler, scales: [Double],
    width: Double, height: Double
  ) {
    let warnings = notes.warnings
    let titles = distinct([say.title, say.short ?? say.title])
    var details = [warnings.isEmpty ? say.detail : "\(say.detail) \(warnings[0])."]
    if let brief = say.brief {
      details.append(warnings.last.map { "\(brief). \($0)" } ?? brief)
    }
    // The age of the list comes before what the list says.
    for tier in [details, warnings.suffix(1)] {
      for scale in scales {
        for title in titles {
          for detail in tier where !detail.isEmpty {
            // One line in slightly smaller letters before two in large ones.
            for (size, most) in [(22.0, 1), (19, 1), (22, 2), (19, 2), (16.5, 2)] {
              let small = 13 * scale
              guard
                let lines = ruler.lines(title, .serif, size * scale, in: width, most: most),
                let more = ruler.lines(detail, .text, small, in: width, most: 5)
              else { continue }
              let used = (Double(lines) * size * scale + Double(more) * small) * widgetLine + 5
              if used > height { continue }
              self.init(title, size * scale, lines, detail, small, more, height - used)
              return
            }
          }
        }
      }
    }
    // The title alone. Whatever warns is said first.
    self.init(warnings.last ?? titles.last ?? "", 16.5, 2, nil, 13, 0, 0)
  }

  private init(
    _ title: String, _ size: Double, _ titleLines: Int, _ detail: String?, _ small: Double,
    _ detailLines: Int, _ spare: Double
  ) {
    self.title = title
    self.size = size
    self.titleLines = titleLines
    self.detail = detail
    self.small = small
    self.detailLines = detailLines
    self.spare = spare
  }
}

/// How old the lists on Today are, in whole words: the day first, then the
/// deadlines. The Jammie says it in its own row. Nil when there is nothing to
/// warn about.
func todayNote(_ day: DayNow?, old: String?, fits: (String) -> Bool) -> String? {
  let warnings = day?.notes.warnings ?? []
  // Said once when everything was checked at the same time.
  let work = old.flatMap { old in
    warnings.first.map { old.lowercased().hasSuffix($0.lowercased()) } == true ? nil : old
  }
  let texts = (warnings.isEmpty ? [nil] : warnings.map(Optional.some))
    .map { [$0, work].compactMap { $0 }.joined(separator: ". ") }
    .filter { !$0.isEmpty }
  return texts.first(where: fits) ?? texts.last
}

/// How many of the first `heights` fit in `room`.
func widgetRows(_ heights: [Double], in room: Double) -> Int {
  var left = room
  return heights.prefix { height in
    left -= height
    return left >= 0
  }.count
}

/// The student's own text size first, then smaller ones, down to the usual.
func widgetScales(_ own: Double, most: Double) -> [Double] {
  distinct([min(own, most), min(own, max(1, most * 0.85)), min(own, 1)])
}

func distinct<T: Equatable>(_ values: [T]) -> [T] {
  values.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
}
