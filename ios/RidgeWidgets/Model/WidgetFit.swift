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

/// How much of that is above the line that the letters stand on.
let widgetRise = 0.92

/// The digits of a time, from their top to the line they stand on. "Today" has
/// a y that reaches below it.
let widgetDigits = 0.72
let widgetTail = 0.04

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

/// The spaces that all widgets share.
enum WidgetSpace {
  /// From the edge of the paper to the words.
  static let edge = 18.0
  static let small = 16.0
  static let top = 14.0
  static let bottom = 16.0
  /// Above and below a row.
  static let around = 6.0
  /// The line between the thing that leads and the rows, with its space.
  static let ruled = 17.0
  /// Between a title and what stands below it.
  static let near = 3.0
}

// The smallest widget: everything stands below each other.

/// One way to fill a small widget.
struct SmallWords: Equatable {
  /// "today" or "Tomorrow", beside the time.
  var unit: String?
  var title: String?
  var note: String?
  /// The title may end in an ellipsis on its second line.
  var cut = false
}

/// Which words a small widget says, and how large. It says less rather than
/// cutting words off, and the picture gives way before the words do.
struct SmallText: Equatable {
  let words: SmallWords
  let scale: Double
  let figure: Double
  /// The unit has a line of its own below the figure.
  let below: Bool
  let title: Double
  let titleLines: Int
  let noteLines: Int
  /// How high the picture is, or 0 when there is none.
  let picture: Double

  static let note = 13.0
  static let pad = 13.0
  static let gap = 10.0
  private static let beside = 8.0

  /// The first of `tiers` with words that fit, at the first of `scales` where
  /// they do. Within a tier, smaller text is better than fewer words.
  init(
    _ tiers: [[SmallWords]], figure: String, ruler: TextRuler, scales: [Double], width: Double,
    height: Double
  ) {
    let shares = width > 230 ? [0.32, 0.28, 0.24, 0.2] : [0.46, 0.42, 0.38, 0.34]
    // One line of details reads better than one and a word.
    for tier in tiers {
      for scale in scales {
        for pictures in [shares.map({ $0 * width }), [0]] {
          for most in 1...3 {
            for words in tier {
              for picture in pictures {
                if let fit = SmallText(
                  words, figure, ruler, scale, width, height, picture: picture, most: most)
                {
                  self = fit
                  return
                }
              }
            }
          }
        }
      }
    }
    // Smaller than any widget is. Something has to be cut.
    self.init(
      words: tiers.last?.last ?? SmallWords(), scale: 1, figure: 20, below: false, title: 14,
      titleLines: 1, noteLines: 1, picture: 0)
  }

  private init(
    words: SmallWords, scale: Double, figure: Double, below: Bool, title: Double, titleLines: Int,
    noteLines: Int, picture: Double
  ) {
    self.words = words
    self.scale = scale
    self.figure = figure
    self.below = below
    self.title = title
    self.titleLines = titleLines
    self.noteLines = noteLines
    self.picture = picture
  }

  private init?(
    _ words: SmallWords, _ figure: String, _ ruler: TextRuler, _ scale: Double, _ width: Double,
    _ height: Double, picture: Double, most: Int
  ) {
    let inner = width - 2 * WidgetSpace.small
    let small = SmallText.note * scale
    var note = 0
    if let text = words.note {
      guard let lines = ruler.lines(text, .text, small, in: inner, most: most) else { return nil }
      note = lines
    }
    let unit = words.unit.map { ruler.width($0, .strong, small) } ?? 0
    if unit > inner { return nil }
    for (big, name) in [(28.0, 16.5), (25, 16), (22, 15)] {
      let digits = big * scale
      let text = name * scale
      let wide = ruler.width(figure, .serif, digits)
      if wide > inner { continue }
      let below = unit > 0 && wide + SmallText.beside + unit > inner
      var room = height - picture - 2 * SmallText.pad - digits * (widgetDigits + widgetTail)
      if below { room -= small * widgetLine + WidgetSpace.near }
      if note > 0 { room -= Double(note) * small * widgetLine + WidgetSpace.near }
      if room < 0 { continue }
      var title = 0
      if let name = words.title {
        let high = min(3, Int((room - SmallText.gap) / (text * widgetLine)))
        if let lines = ruler.lines(name, .serif, text, in: inner, most: high) {
          title = lines
        } else if words.cut && high >= 2 && ruler.lines(name, .serif, text, in: inner, most: 99) != nil {
          // A long name of a real thing may end on its second line.
          title = 2
        } else {
          continue
        }
      }
      self.init(
        words: words, scale: scale, figure: digits, below: below, title: text, titleLines: title,
        noteLines: note, picture: picture)
      return
    }
    return nil
  }

  /// All of the words with the space around them.
  var height: Double {
    var all = 2 * SmallText.pad + figure * (widgetDigits + widgetTail)
    let line = SmallText.note * scale * widgetLine
    if below { all += line + WidgetSpace.near }
    if titleLines > 0 { all += SmallText.gap + Double(titleLines) * title * widgetLine }
    if noteLines > 0 { all += WidgetSpace.near + Double(noteLines) * line }
    return all
  }
}

/// What to say when there is nothing to list, in whole words.
struct MessageText: Equatable {
  let title: String
  let size: Double
  let titleLines: Int
  let detail: String?
  let small: Double
  let detailLines: Int
  let picture: Double

  /// The words alone.
  var height: Double {
    Double(titleLines) * size * widgetLine
      + (detail == nil ? 0 : WidgetSpace.near + Double(detailLines) * small * widgetLine)
  }

  /// `width` and `height` are those of the words and the picture, without the
  /// space around them. The first of `pictures` with room for the words is taken.
  init(
    _ say: WidgetMessage, _ notes: WidgetNotes, ruler: TextRuler, scales: [Double],
    width: Double, height: Double, pictures: [Double] = [0]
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
        for picture in pictures {
          for title in titles {
            for detail in tier where !detail.isEmpty {
              // One line in slightly smaller letters before two in large ones.
              for (size, most) in [(20.0, 1), (18, 1), (20, 2), (18, 2), (16, 2)] {
                let small = 13 * scale
                guard
                  let lines = ruler.lines(title, .serif, size * scale, in: width, most: most),
                  let more = ruler.lines(detail, .text, small, in: width, most: 5)
                else { continue }
                let fit = MessageText(title, size * scale, lines, detail, small, more, picture)
                if fit.height + picture > height { continue }
                self = fit
                return
              }
            }
          }
        }
      }
    }
    // The title alone. Whatever warns is said first.
    self.init(warnings.last ?? titles.last ?? "", 16, 2, nil, 13, 0, 0)
  }

  /// A line without details, such as "Done for today".
  init(line: String, size: Double) {
    self.init(line, size, 1, nil, 13, 0, 0)
  }

  private init(
    _ title: String, _ size: Double, _ titleLines: Int, _ detail: String?, _ small: Double,
    _ detailLines: Int, _ picture: Double
  ) {
    self.title = title
    self.size = size
    self.titleLines = titleLines
    self.detail = detail
    self.small = small
    self.detailLines = detailLines
    self.picture = picture
  }
}

// The larger widgets: a figure in a column of its own, and beside it what that
// is. The rows below it keep to the same two columns.

/// The thing that leads a widget, such as the next class.
struct LeadText: Equatable {
  /// "Now" or "From Upper Campus", above the rest.
  let top: String?
  let figure: String
  /// "until 10:45" or "Tomorrow", below the figure.
  let unit: String?
  let title: String
  let titleLines: Int
  let detail: String?
  let detailLines: Int
  /// What comes after it. Then no list stands below.
  let after: String?

  let scale: Double
  let figureSize: Double
  let titleSize: Double
  /// The figure with the space beside it.
  let column: Double
  let height: Double

  static let meta = 13.0
  static let space = 15.0
  static let headed = 8.0
}

/// All the ways to say it. Every list has the best first.
struct LeadWords {
  let figure: String
  var tops: [String?] = [nil]
  var units: [String?] = [nil]
  let titles: [String]
  var details: [String?] = [nil]
  var afters: [String?] = [nil]
  var figureSize = 28.0
  var sizes = [19.0, 17]
  var most = 2

  /// The first way that is as wide as `width` at most, and that `fits`.
  func first(
    _ ruler: TextRuler, _ scale: Double, in width: Double, where fits: (LeadText) -> Bool
  ) -> LeadText? {
    // One line, a little smaller, is calmer than two.
    let shapes = (1...most).flatMap { lines in sizes.map { ($0, lines) } }
    for after in afters {
      for top in tops {
        for title in titles {
          for (size, lines) in shapes {
            for broken in 1...2 {
              for unit in units {
                for detail in details {
                  if let lead = LeadText(
                    figure, unit, title, detail, broken, top, after, ruler, scale, width,
                    figureSize * scale, size * scale, lines), fits(lead)
                  {
                    return lead
                  }
                }
              }
            }
          }
        }
      }
    }
    return nil
  }
}

extension LeadText {
  /// Nil when it does not fit in `width`, or when the detail does not need as
  /// many lines as `broken` says.
  fileprivate init?(
    _ figure: String, _ unit: String?, _ title: String, _ detail: String?, _ broken: Int,
    _ top: String?, _ after: String?, _ ruler: TextRuler, _ scale: Double, _ width: Double,
    _ big: Double, _ size: Double, _ most: Int
  ) {
    let meta = LeadText.meta * scale
    let line = meta * widgetLine
    let aside = unit.map { ruler.width($0, .text, meta) } ?? 0
    let column = max(ruler.width(figure, .serif, big), aside).rounded(.up) + 1 + LeadText.space
    let room = width - column
    guard let lines = ruler.lines(title, .serif, size, in: room, most: most) else { return nil }
    var more = 0
    if let detail = detail {
      guard let found = ruler.lines(detail, .text, meta, in: room, most: 2) else { return nil }
      more = found
    }
    if max(1, more) != broken { return nil }
    if let after = after, !ruler.fits(after, .text, meta, in: room) { return nil }
    if let top = top, !ruler.fits(top, .strong, meta, in: width - 16) { return nil }

    // Both stand on the same line.
    let rise = max(big * widgetDigits, size * widgetRise)
    let first = big * widgetTail + (unit == nil ? 0 : line + WidgetSpace.near)
    var second = size * (Double(lines) * widgetLine - widgetRise)
    if more > 0 { second += Double(more) * line + WidgetSpace.near }
    if after != nil { second += line + WidgetSpace.near }

    self.init(
      top: top, figure: figure, unit: unit, title: title, titleLines: lines, detail: detail,
      detailLines: more, after: after, scale: scale, figureSize: big, titleSize: size,
      column: column,
      height: (top == nil ? 0 : line + LeadText.headed) + rise + max(first, second))
  }
}

/// How the words of a row break in the room that they have.
struct RowText: Equatable {
  let title: String
  let size: Double
  let titleLines: Int
  let detail: String?
  let detailLines: Int
  let height: Double

  static let name = 15.0
  static let time = 15.5
  private static let line = 2.0

  /// One line each. Where a widget is `slim` that is too little.
  init(_ row: WidgetRow, _ ruler: TextRuler, _ scale: Double, in width: Double, slim: Bool) {
    let meta = LeadText.meta * scale
    func made(_ title: String, _ size: Double, _ lines: Int, _ detail: String?, _ more: Int) -> RowText {
      RowText(
        title: title, size: size, titleLines: lines, detail: detail, detailLines: more,
        height: 2 * WidgetSpace.around + Double(lines) * size * widgetLine
          + (detail == nil ? 0 : RowText.line + Double(more) * meta * widgetLine))
    }
    if row.heading {
      let line = meta * widgetLine
      self = RowText(
        title: row.titles.first ?? "", size: meta, titleLines: 1, detail: nil, detailLines: 0,
        height: line + 10)
      return
    }
    let detail = ruler.whole(row.details, .text, meta, in: width)
    for most in slim ? [1, 2, 3] : [1] {
      for title in row.titles {
        for size in most == 3 ? [13.0] : [RowText.name, 14, 13] {
          guard let lines = ruler.lines(title, .strong, size * scale, in: width, most: most) else {
            continue
          }
          if lines > 1 {
            self = made(title, size * scale, lines, nil, 0)
          } else if slim && detail == nil {
            let broken = row.details.first { ruler.lines($0, .text, meta, in: width, most: 2) != nil }
            self = made(title, size * scale, 1, broken, 2)
          } else {
            self = made(title, size * scale, 1, detail ?? row.details.last, 1)
          }
          return
        }
      }
    }
    // The name of a deadline is the student's or a lecturer's, and may be long.
    let title = row.titles.last ?? ""
    self = slim
      ? made(title, 13 * scale, 2, nil, 0) : made(title, 14 * scale, 1, detail ?? row.details.last, 1)
  }

  private init(
    title: String, size: Double, titleLines: Int, detail: String?, detailLines: Int, height: Double
  ) {
    self.title = title
    self.size = size
    self.titleLines = titleLines
    self.detail = detail
    self.detailLines = detailLines
    self.height = height
  }
}

/// What a larger widget shows, and how the room is shared: the picture, the
/// thing that leads, and the rows that still have room to breathe.
struct PageText: Equatable {
  enum Lead: Equatable {
    case words(LeadText)
    case message(MessageText)

    var height: Double {
      switch self {
      case .words(let text): return text.height
      case .message(let text): return text.height
      }
    }

    var column: Double {
      if case .words(let text) = self { return text.column }
      return 0
    }

    /// It says what comes after it.
    var alone: Bool {
      if case .words(let text) = self { return text.after != nil }
      return false
    }
  }

  struct Row: Equatable {
    let row: WidgetRow
    let text: RowText
  }

  let scale: Double
  let lead: Lead
  let rows: [Row]
  /// The list beside the lead, in the widest widget.
  let side: [Row]
  /// How wide the figures are, with the space beside them.
  let column: Double
  let sideColumn: Double
  /// The width of the words, half as much when there is a `side`.
  let inner: Double
  let note: String?
  let noteLines: Int
  let picture: Double
  /// What is left over, to be shared between the words.
  let air: Double

  static let note = 12.0
  static let between = 28.0

  static func wide(_ width: Double, _ scale: Double) -> Bool { width >= 560 * scale }

  /// `find` hands on the first way to say the lead that is accepted. Nil when
  /// there is none. One of each of `beside` comes before a second one of `rows`.
  init?(
    rows: [WidgetRow] = [], beside: [[WidgetRow]] = [], notes: [String] = [], ruler: TextRuler,
    scale: Double, width: Double, height: Double, least: Double = 0.24, pictured: Bool = true,
    find: (_ width: Double, _ fits: (Lead) -> Bool) -> Lead?
  ) {
    let wide = PageText.wide(width, scale)
    let full = width - 2 * WidgetSpace.edge
    let inner = wide ? (full - PageText.between) / 2 : full
    let slim = !wide && width < 256 * scale

    let small = PageText.note * scale
    let note = ruler.whole(notes, .text, small, in: full) ?? notes.last
    let noteLines = note.map { ruler.lines($0, .text, small, in: full, most: 2) ?? 2 } ?? 0
    let foot = note == nil ? 0 : Double(noteLines) * small * widgetLine + 4

    let low = pictured ? min(width * least, height * 0.34) : 0
    let free = height - low - WidgetSpace.top - WidgetSpace.bottom - foot
    guard let alone = find(inner, { $0.height <= free }) else { return nil }

    func measured(_ rows: [WidgetRow], _ width: Double) -> [Row] {
      rows.map { Row(row: $0, text: RowText($0, ruler, scale, in: width, slim: slim)) }
    }
    let all = measured(rows, inner * 0.6)
    let others = beside.map { measured($0, inner * 0.6) }.filter { !$0.isEmpty }

    // The first row is worth a shorter title, and a little of the picture.
    let first = (others.first?.first ?? all.first)?.text.height ?? 0
    let given = pictured ? width * 0.035 : 0
    let led = find(inner) {
      !$0.alone && $0.height + WidgetSpace.ruled + first <= free + (wide ? 0 : given)
    } ?? find(inner) { !$0.alone && $0.height <= free } ?? alone

    var main: [Row]
    var side: [Row] = []
    let left = free - led.height - WidgetSpace.ruled
    let firsts = others.compactMap(\.first)
    let seconds = others.flatMap { $0.dropFirst() }.sorted { $0.row.moment < $1.row.moment }
    if wide {
      // One list stands beside the lead, two of them share the page.
      main = others.isEmpty ? [] : PageText.fitting(all, in: left)
      if others.isEmpty {
        side = PageText.fitting(all, in: free)
      } else {
        let each = PageText.fitting(firsts, in: free)
        side = (each + PageText.fitting(seconds, in: free - PageText.height(each)))
          .sorted { $0.row.moment < $1.row.moment }
      }
    } else {
      let room = left < first && left + given >= first ? first : left
      let one = PageText.fitting(firsts, in: room)
      let more = PageText.fitting(all, in: room - PageText.height(one))
      let rest = room - PageText.height(one + more)
      let second = more.count == all.count ? PageText.fitting(seconds, in: rest) : []
      main = PageText.inTime(more, one + second)
    }

    let lead = main.isEmpty && side.isEmpty ? alone : led
    func column(_ rows: [Row]) -> Double {
      rows.filter { !$0.row.heading }
        .map { ruler.width($0.row.figure, .serif, RowText.time * scale).rounded(.up) + 13 }.max() ?? 0
    }
    let figures = min(max(lead.column, column(main)), inner * 0.42)
    let sideFigures = column(side)
    main = measured(main.map(\.row), inner - figures)
    side = measured(side.map(\.row), inner - sideFigures)

    let body = lead.height + (main.isEmpty ? 0 : WidgetSpace.ruled + PageText.height(main))
    let rest = height - WidgetSpace.top - WidgetSpace.bottom - foot
      - max(body, PageText.height(side))
    // First some air for the words, then the picture has what is left of it.
    let most = width / (main.isEmpty && !wide ? 1.75 : 2.1)
    let high = pictured ? min(max(min(rest, width / 2.75), rest - 24), most) : 0

    self.scale = scale
    self.lead = lead
    self.rows = main
    self.side = side
    self.column = figures
    sideColumn = sideFigures
    self.inner = inner
    self.note = note
    self.noteLines = noteLines
    picture = high
    air = max(0, rest - high)
  }

  static func height(_ rows: [Row]) -> Double { rows.reduce(0) { $0 + $1.text.height } }

  /// The first rows that fit. A heading is never the last of them.
  private static func fitting(_ rows: [Row], in room: Double) -> [Row] {
    var kept = Array(rows.prefix(widgetRows(rows.map(\.text.height), in: room)))
    while kept.last?.row.heading == true { kept.removeLast() }
    return kept
  }

  /// The day and the `rest` in the order of time, then what has a heading.
  private static func inTime(_ day: [Row], _ rest: [Row]) -> [Row] {
    if rest.isEmpty { return day }
    let plain = day.prefix { !$0.row.heading }
    let sorted = (Array(plain) + rest).enumerated().sorted { one, other in
      let (a, b) = (one.element.row.moment, other.element.row.moment)
      return a == b ? one.offset < other.offset : a < b
    }
    return sorted.map(\.element) + day.dropFirst(plain.count)
  }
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
