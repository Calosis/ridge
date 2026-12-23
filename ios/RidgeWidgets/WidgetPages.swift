import SwiftUI
import WidgetKit

// The four widgets on the Home Screen. A page is what lies on the background,
// and says itself what that background is.

/// A page and the paper it lies on.
struct WidgetPage<Content: View, Back: View>: View {
  var link: String?
  @ViewBuilder let content: () -> Content
  @ViewBuilder let back: () -> Back

  var body: some View {
    content()
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .widgetBackdrop(back)
      .widgetURL(link.flatMap { URL(string: $0) })
  }
}

/// Says that there is nothing to list, over the foot of the mountain.
struct MessagePage: View {
  let say: WidgetMessage
  var notes = WidgetNotes(nil, nil, nil, warn: nil)
  let link: String
  let look: Look

  var body: some View {
    WidgetPage(link: say.link ?? link) {
      MessageCard(say: say, notes: notes, look: look).padding(widgetEdge + 1)
    } back: {
      ZStack {
        look.canvas
        Horizon(look: look)
      }
    }
  }
}

struct UpNextPage: View {
  let day: DayNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/schedule"

  var body: some View {
    if let day = day, let head = day.head {
      let list = rows(day)
      if small {
        WidgetPage(link: head.link ?? UpNextPage.link) {
          card(day, head, day.notes.warnings).padding(widgetEdge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: speak(day, head)))
        } back: {
          CutPaper(color: look.cover(head.paint), crop: head.crop, look: look)
        }
      } else if list.rows.isEmpty {
        WidgetPage(link: head.link ?? UpNextPage.link) {
          WideCover(
            label: day.label,
            words: .init(
              titles: distinct([head.title, head.short ?? head.title]),
              subs: EventWords.subs(head), warnings: day.notes.warnings),
            figure: head.from, event: head, sun: day.sun, look: look
          )
          .padding(widgetEdge + 2)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: speak(day, head)))
        } back: {
          CutPaper(color: look.cover(head.paint), crop: head.crop, look: look)
        }
      } else {
        WidgetPage(link: UpNextPage.link) {
          Split(look: look) {
            Panel(paint: head.paint, crop: head.crop, look: look) { card(day, head, []) }
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(Text(verbatim: speak(day, head)))
              .opens(head.link)
          } side: {
            SideList(
              heading: list.heading, rows: list.rows,
              foot: day.notes.warn ? day.notes.all : [day.done].compactMap { $0 },
              spare: !day.notes.warn, look: look)
          }
        } back: {
          look.canvas
        }
      }
    } else {
      MessagePage(
        say: day?.say ?? .empty, notes: day?.notes ?? WidgetNotes(nil, nil, nil, warn: nil),
        link: UpNextPage.link, look: look)
    }
  }

  private func card(_ day: DayNow, _ head: WidgetEvent, _ warnings: [String]) -> some View {
    CoverCard(
      tiers: CoverText.lesson(head, day, warnings: warnings), figure: head.from, event: head,
      sun: day.sun, look: look)
  }

  /// The rest of that day, else the next one, else an exam to work towards.
  private func rows(_ day: DayNow) -> (heading: String?, rows: [WidgetRow]) {
    if !day.then.isEmpty { return (nil, day.then.map { WidgetRow($0) }) }
    if !day.later.isEmpty { return (day.laterLabel, day.later.map { WidgetRow($0) }) }
    return (nil, day.exam.map { [WidgetRow($0)] } ?? [])
  }

  private func speak(_ day: DayNow, _ head: WidgetEvent) -> String {
    (["\(day.label): \(head.speak)"] + day.notes.warnings.prefix(1)).joined(separator: ". ")
  }
}

enum EventWords {
  /// "CSC2002S · Lecture · Leslie Social 2A", then shorter ways to say it.
  static func subs(_ event: WidgetEvent) -> [String] {
    let whole = [event.detail, event.place].compactMap { $0 }.joined(separator: " · ")
    return distinct([whole, event.place, event.detail].compactMap { $0 }).filter { !$0.isEmpty }
  }
}

struct CourseworkPage: View {
  let work: WorkNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/amathuba"

  var body: some View {
    if let work = work, let first = work.rows.first {
      if small {
        WidgetPage(link: first.link ?? CourseworkPage.link) {
          card(first, work.notes).padding(widgetEdge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: speak(first, work)))
        } back: {
          CutPaper(color: look.cover(first.paint), crop: first.crop, look: look)
        }
      } else if work.rows.count == 1 {
        WidgetPage(link: first.link ?? CourseworkPage.link) {
          WideCover(
            label: first.course ?? "Due next",
            words: .init(
              titles: [first.title],
              subs: work.notes.warn ? [first.when].compactMap { $0 }
                : [first.when, work.notes.all.first].compactMap { $0 },
              warnings: work.notes.warnings),
            figure: first.figure, unit: first.unit, look: look
          )
          .padding(widgetEdge + 2)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: speak(first, work)))
        } back: {
          CutPaper(color: look.cover(first.paint), crop: first.crop, look: look)
        }
      } else {
        WidgetPage(link: CourseworkPage.link) {
          Split(look: look) {
            Panel(paint: first.paint, crop: first.crop, look: look) {
              card(first, WidgetNotes(nil, nil, nil, warn: nil))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: first.speak))
            .opens(first.link)
          } side: {
            SideList(
              rows: work.rows.dropFirst().map { WidgetRow($0) }, foot: work.notes.all,
              spare: !work.notes.warn, look: look)
          }
        } back: {
          look.canvas
        }
      }
    } else {
      MessagePage(
        say: work?.say ?? .empty, notes: work?.notes ?? WidgetNotes(nil, nil, nil, warn: nil),
        link: CourseworkPage.link, look: look)
    }
  }

  private func card(_ first: WidgetWork, _ notes: WidgetNotes) -> some View {
    CoverCard(tiers: CoverText.work(first, notes), figure: first.figure, look: look)
  }

  private func speak(_ first: WidgetWork, _ work: WorkNow) -> String {
    ([first.speak] + work.notes.warnings.prefix(1)).joined(separator: ". ")
  }
}

struct JammiePage: View {
  let bus: JammieNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/jammie"

  var body: some View {
    if let bus = bus, let next = bus.trips.first {
      if small {
        WidgetPage(link: bus.link ?? JammiePage.link) {
          CoverCard(
            tiers: CoverText.bus(bus), figure: next.at, badge: next.route, look: look
          )
          .padding(widgetEdge)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: speak(bus, next)))
        } back: {
          CutPaper(color: look.cover(next.paint), crop: next.crop, look: look)
        }
      } else if bus.trips.count == 1 {
        WidgetPage(link: bus.link ?? JammiePage.link) {
          WideCover(
            label: bus.stop.map { "From \($0)" } ?? "Jammie",
            words: .init(
              titles: [next.place],
              subs: [bus.why, next.via].compactMap { $0 }, warnings: bus.notes.all),
            figure: next.at, unit: bus.label, badge: next.route, look: look
          )
          .padding(widgetEdge + 2)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: speak(bus, next)))
        } back: {
          CutPaper(color: look.cover(next.paint), crop: next.crop, look: look)
        }
      } else {
        WidgetPage(link: bus.link ?? JammiePage.link) {
          Split(look: look) {
            Panel(paint: next.paint, crop: next.crop, look: look) {
              CoverCard(
                tiers: CoverText.panel(bus), figure: next.at, badge: next.route, look: look)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: speak(bus, next)))
          } side: {
            SideList(
              // Three with their routes say more than five without.
              rows: bus.trips.dropFirst().prefix(3).map { WidgetRow($0, bus) },
              foot: bus.notes.all, spare: false, look: look)
          }
        } back: {
          look.canvas
        }
      }
    } else {
      MessagePage(
        say: bus?.say ?? .empty, notes: bus?.notes ?? WidgetNotes(nil, nil, nil, warn: nil),
        link: JammiePage.link, look: look)
    }
  }

  private func speak(_ bus: JammieNow, _ next: WidgetTrip) -> String {
    [
      [bus.label, next.at, next.to, "Route \(next.route)", bus.stop.map { "from \($0)" }]
        .compactMap { $0 }.joined(separator: ", "), bus.notes.all.first,
    ].compactMap { $0 }.joined(separator: ". ")
  }
}

/// A cover at the left and a list on paper beside it.
struct Split<Cover: View, Side: View>: View {
  let look: Look
  @ViewBuilder let cover: () -> Cover
  @ViewBuilder let side: () -> Side

  var body: some View {
    GeometryReader { space in
      HStack(spacing: 0) {
        cover()
          .frame(width: max(133, (space.size.width * 0.43).rounded()) - 8)
          .padding(8)
        side()
          .padding(.vertical, 10)
          .padding(.leading, 5)
          .padding(.trailing, widgetEdge)
      }
    }
  }
}
