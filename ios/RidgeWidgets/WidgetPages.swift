import SwiftUI
import WidgetKit

// The widgets on the Home Screen. Every one of them is a sheet of paper: a
// picture from edge to edge, one thing that leads, and as much of the rest as
// has room to breathe.

/// What stands at the top of a widget.
enum WidgetPicture {
  case scene(Scene.Place, life: Bool, light: String)
  /// Table Mountain. With `date` it says which day it is.
  case sky(SkyNow?, date: Bool)
}

/// The picture and the words on the paper below it.
struct Sheet<Content: View>: View {
  let picture: WidgetPicture
  let height: Double
  let link: String?
  let look: Look
  @ViewBuilder let content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if height > 0 {
        painting
          .frame(height: CGFloat(height))
          // Where iOS takes the paper away, the picture stands by itself. The bare
          // mountain has no edges.
          .clipShape(RoundedRectangle(cornerRadius: look.framed || bare ? 0 : 18, style: .continuous))
      }
      content()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .widgetBackdrop { look.surface }
    .widgetURL(link.flatMap { URL(string: $0) })
  }

  /// Only the outline of the mountain, without a sky.
  private var bare: Bool {
    if case .sky = picture { return !look.painted }
    return !look.shaded
  }

  @ViewBuilder private var painting: some View {
    switch picture {
    case .sky(let sky, let date):
      SkyPicture(sky: sky, date: date, look: look)
    case .scene(let place, let life, let light):
      if look.shaded {
        Scene(place: place, life: life, light: light, look: look)
      } else {
        SkyPicture(sky: nil, date: false, look: look)
      }
    }
  }
}

/// The thing that leads a widget, in all the ways to say it.
struct WidgetSubject {
  var figure = ""
  var small: [[SmallWords]] = []
  var leads: [LeadWords] = []
  var speak = ""
  var link: String?
  var on = false
  var personal = true
  /// There is nothing to list, and this says why.
  var say: WidgetMessage?
  var notes = WidgetNotes.none
  /// A line that says it all, such as "Done for today".
  var line: String?
}

/// Lays out one widget. A small one says one thing and is a single button.
struct WidgetPage: View {
  let subject: WidgetSubject
  var rows: [WidgetRow] = []
  var beside: [[WidgetRow]] = []
  /// The foot of the page: the first that fits.
  var foot: (_ height: Double) -> [String] = { _ in [] }
  let picture: WidgetPicture
  let link: String
  let small: Bool
  let look: Look

  var body: some View {
    GeometryReader { space in
      let width = Double(space.size.width)
      let height = Double(space.size.height)
      if small {
        little(width, height)
      } else if let page = page(width, height) {
        large(page, width)
      } else {
        little(width, height)
      }
    }
  }

  private func page(_ width: Double, _ height: Double) -> PageText? {
    for scale in look.scales(1.35) {
      if let page = PageText(
        rows: rows, beside: beside, notes: foot(height), ruler: fontRuler, scale: scale,
        width: width, height: height, find: { find(scale, $0, height, $1) })
      {
        return page
      }
    }
    return nil
  }

  private func find(
    _ scale: Double, _ width: Double, _ height: Double, _ fits: (PageText.Lead) -> Bool
  ) -> PageText.Lead? {
    if let line = subject.line {
      let lead = PageText.Lead.message(MessageText(line: line, size: 20 * scale))
      return fits(lead) ? lead : nil
    }
    if let say = subject.say {
      let text = MessageText(
        say, subject.notes, ruler: fontRuler, scales: [scale], width: min(width, 330), height: height)
      let lead = PageText.Lead.message(text)
      return fits(lead) ? lead : nil
    }
    for lead in subject.leads {
      if let text = lead.first(fontRuler, scale, in: width, where: { fits(.words($0)) }) {
        return .words(text)
      }
    }
    return nil
  }

  // One thing, and everything below each other

  @ViewBuilder private func little(_ width: Double, _ height: Double) -> some View {
    let inner = width - 2 * WidgetSpace.small
    if let say = subject.say {
      let room = height - 2 * SmallText.pad
      let text = MessageText(
        say, subject.notes, ruler: fontRuler, scales: look.scales(1.3), width: inner, height: room,
        pictures: [0.46, 0.4, 0.34, 0.28].map { min($0 * width, height * 0.5) } + [0])
      let shown = text.picture > 0 ? min(room - text.height, width * 0.6) : 0
      sheet(shown, air: room - text.height - shown, link: say.link ?? link) {
        MessageCard(text: text, look: look)
      }
    } else {
      let text = SmallText(
        subject.small, figure: subject.figure, ruler: fontRuler, scales: look.scales(1.3),
        width: width, height: height)
      let shown = text.picture > 0 ? min(height - text.height, width * 0.6) : 0
      sheet(shown, air: height - text.height - shown, link: subject.link ?? link) {
        SmallCard(text: text, figure: subject.figure, personal: subject.personal, look: look)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: subject.speak))
      }
    }
  }

  private func sheet<Content: View>(
    _ shown: Double, air: Double, link: String, @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    Sheet(picture: picture, height: shown, link: link, look: look) {
      content()
        .padding(.horizontal, CGFloat(WidgetSpace.small))
        .padding(.top, CGFloat(SmallText.pad + max(0, air) / 2))
    }
  }

  // One thing that leads, and rows

  private func large(_ page: PageText, _ width: Double) -> some View {
    let open = !page.rows.isEmpty
    let listed = open || !page.side.isEmpty
    return Sheet(picture: picture, height: page.picture, link: link, look: look) {
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .top, spacing: CGFloat(PageText.between)) {
          VStack(alignment: .leading, spacing: 0) {
            lead(page)
            if open {
              Rectangle().fill(look.line).frame(height: 1)
                .padding(.top, CGFloat(11 + page.air * 0.2))
                .padding(.bottom, CGFloat(5 + page.air * 0.15))
              RowList(rows: page.rows, column: page.column, scale: page.scale, look: look)
            }
          }
          .frame(width: CGFloat(page.inner), alignment: .leading)
          if !page.side.isEmpty {
            RowList(rows: page.side, column: page.sideColumn, scale: page.scale, look: look)
          }
        }
        .padding(.top, CGFloat(WidgetSpace.top + page.air * (listed ? 0.25 : 0.5)))
        Spacer(minLength: 0)
        if let note = page.note {
          Words(note, .text, PageText.note * page.scale, lines: max(1, page.noteLines))
            .foregroundStyle(look.ink3)
            .padding(.bottom, CGFloat(WidgetSpace.bottom - 2 + page.air * 0.2))
        }
      }
      .padding(.horizontal, CGFloat(WidgetSpace.edge))
    }
  }

  @ViewBuilder private func lead(_ page: PageText) -> some View {
    switch page.lead {
    case .words(let text):
      LeadCard(
        text: text, column: page.column, on: subject.on && text.top != nil,
        personal: subject.personal, look: look
      )
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: subject.speak))
      .opens(subject.link)
    case .message(let text):
      MessageCard(text: text, look: look).opens(subject.say?.link ?? subject.link)
    }
  }
}

// What each widget is about

extension WidgetSubject {
  init(say: WidgetMessage?, notes: WidgetNotes?) {
    self.say = say ?? .empty
    self.notes = notes ?? .none
  }

  init(_ event: WidgetEvent, _ day: DayNow, leads: [LeadWords]) {
    figure = event.from
    small = SmallWords.lesson(event, day)
    self.leads = leads
    speak = (["\(day.label): \(event.speak)"] + day.notes.warnings.prefix(1)).joined(separator: ". ")
    link = event.link
    on = day.on
  }
}

/// There is nothing at all to show, and `say` tells why.
struct MessagePage: View {
  let say: WidgetMessage
  let small: Bool
  let look: Look

  var body: some View {
    WidgetPage(
      subject: WidgetSubject(say: say, notes: nil), picture: .sky(nil, date: false),
      link: TodayPage.link, small: small, look: look)
  }
}

struct UpNextPage: View {
  let day: DayNow?
  let sky: SkyNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/schedule"

  var body: some View {
    if let day = day, let head = day.head {
      let rows = WidgetRow.day(day, more: true)
      WidgetPage(
        subject: WidgetSubject(head, day, leads: LeadWords.lesson(head, day)), rows: rows,
        foot: { $0 > 260 && rows.contains { !$0.heading } ? [day.done].compactMap { $0 } : [] },
        picture: .scene(.hall, life: day.on, light: sky?.light ?? "day"), link: UpNextPage.link,
        small: small, look: look)
    } else {
      WidgetPage(
        subject: WidgetSubject(say: day?.say, notes: day?.notes),
        picture: .sky(sky, date: false), link: UpNextPage.link, small: small, look: look)
    }
  }
}

struct CourseworkPage: View {
  let work: WorkNow?
  let sky: SkyNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/amathuba"

  private var light: String { sky?.light ?? "day" }

  var body: some View {
    if let work = work, let first = work.rows.first {
      GeometryReader { space in
        // What is overdue stands at the foot of a widget that has one.
        let tall = space.size.height > 220
        WidgetPage(
          subject: subject(first, work.notes, tall: tall),
          rows: work.rows.dropFirst().map { WidgetRow($0) },
          foot: { _ in tall ? foot(work.notes) : [] },
          picture: .scene(.desk, life: true, light: light), link: CourseworkPage.link, small: small,
          look: look)
      }
    } else {
      WidgetPage(
        subject: WidgetSubject(say: work?.say, notes: work?.notes),
        picture: .scene(.desk, life: false, light: light), link: CourseworkPage.link, small: small,
        look: look)
    }
  }

  private func subject(_ first: WidgetWork, _ notes: WidgetNotes, tall: Bool) -> WidgetSubject {
    WidgetSubject(
      figure: first.figure, small: SmallWords.work(first, notes),
      leads: LeadWords.work(first, notes, tall: tall),
      speak: ([first.speak] + notes.warnings.prefix(1)).joined(separator: ". "), link: first.link)
  }

  private func foot(_ notes: WidgetNotes) -> [String] {
    if let late = notes.late { return ["And \(late)"] }
    return notes.warn ? [] : Array(notes.all.prefix(1))
  }
}

struct JammiePage: View {
  let bus: JammieNow?
  let sky: SkyNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/jammie"

  private var light: String { sky?.light ?? "day" }

  var body: some View {
    let link = bus?.link ?? JammiePage.link
    if let bus = bus, let next = bus.trips.first {
      WidgetPage(
        subject: WidgetSubject(
          figure: next.at, small: SmallWords.bus(bus), leads: LeadWords.bus(bus),
          speak: JammiePage.speak(bus, next), link: bus.link, personal: false),
        rows: bus.trips.dropFirst().map { WidgetRow($0) },
        // The road is empty once the last one of the day has gone.
        picture: .scene(.road, life: bus.label == nil, light: light), link: link, small: small,
        look: look)
    } else {
      WidgetPage(
        subject: WidgetSubject(say: bus?.say, notes: bus?.notes),
        picture: .scene(.road, life: false, light: light), link: link, small: small, look: look)
    }
  }

  static func speak(_ bus: JammieNow, _ next: WidgetTrip) -> String {
    [
      "Jammie route \(next.route)", next.to, "listed for \(next.at)", bus.label,
      bus.stop.map { "from \($0)" }, bus.notes.all.first,
    ].compactMap { $0 }.joined(separator: ", ")
  }
}
