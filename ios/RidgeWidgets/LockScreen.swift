import SwiftUI
import WidgetKit

// Up next and Jammie on the Lock Screen, and beside the time. iOS sets their
// text and paints them in one colour, so they keep to its own fonts.

@available(iOS 16.0, *)
struct UpNextAccessory: View {
  let day: DayNow?
  let family: WidgetFamily

  var body: some View {
    let link = URL(string: day?.head?.link ?? day?.say?.link ?? UpNextPage.link)
    switch family {
    case .accessoryInline: inline.widgetURL(link)
    case .accessoryCircular: circle.widgetURL(link)
    default: lines.widgetURL(link)
    }
  }

  private var warning: String? { day?.notes.warnings.last }

  @ViewBuilder private var inline: some View {
    if let day = day, let head = day.head {
      let when = day.weekday.map { "\($0) \(head.from)" } ?? head.from
      let name = "\(when) \(head.short ?? head.title)"
      ViewThatFits {
        if let warning = warning {
          Text(verbatim: "\(name), \(warning)")
          Text(verbatim: "\(when), \(warning)")
        } else {
          if let place = head.place { Text(verbatim: "\(name), \(place)") }
          Text(verbatim: name)
          Text(verbatim: when)
        }
      }
      .privacySensitive()
    } else {
      Text(verbatim: day?.say?.short ?? day?.say?.title ?? "Open Ridge")
    }
  }

  @ViewBuilder private var circle: some View {
    if let day = day, let head = day.head {
      if let sun = day.sun, let to = head.to {
        ZStack {
          Ring(share: Double(sun) / 100)
          CircleWords(top: "until", figure: to, foot: warning)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: speak(day, head)))
      } else {
        CircleWords(top: day.weekday, figure: head.from, foot: warning ?? code(head))
          .background { AccessoryWidgetBackground().clipShape(Circle()) }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(verbatim: speak(day, head)))
      }
    } else {
      CircleSymbol(name: "calendar", label: day?.say?.title ?? WidgetMessage.empty.title)
    }
  }

  private func speak(_ day: DayNow, _ head: WidgetEvent) -> String {
    ["\(day.label): \(head.speak)", day.notes.warnings.first].compactMap { $0 }
      .joined(separator: ". ")
  }

  /// "CSC2002S" is the longest that can be read in a circle.
  private func code(_ event: WidgetEvent) -> String? {
    let name = event.short ?? event.title
    return name.count <= 8 ? name : nil
  }

  @ViewBuilder private var lines: some View {
    if let day = day, let head = day.head {
      let until = day.sun != nil ? head.to.map { "Now, until \($0)" } : nil
      ThreeLines(
        top: until ?? "\(day.label), \(head.from)",
        title: [head.title, head.short ?? head.title],
        foot: [
          [head.place, warning].compactMap { $0 }.joined(separator: ". "), warning ?? head.place ?? "",
        ])
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: speak(day, head)))
    } else {
      AccessoryMessage(say: day?.say ?? .empty, warning: warning)
    }
  }
}

@available(iOS 16.0, *)
struct JammieAccessory: View {
  let bus: JammieNow?
  let family: WidgetFamily

  var body: some View {
    let link = URL(string: bus?.link ?? bus?.say?.link ?? JammiePage.link)
    switch family {
    case .accessoryInline: inline.widgetURL(link)
    case .accessoryCircular: circle.widgetURL(link)
    default: lines.widgetURL(link)
    }
  }

  @ViewBuilder private var inline: some View {
    if let bus = bus, let next = bus.trips.first {
      let when = bus.weekday.map { "\($0) \(next.at)" } ?? next.at
      // "timetable", or how old that is. An old one always says so.
      let state = bus.notes.all.last.map { ", \(bus.notes.warn ? $0 : $0.lowercased())" } ?? ""
      ViewThatFits {
        Label("\(when) \(next.place)\(state)", systemImage: "bus")
        if !bus.notes.warn { Label("\(when) \(next.place)", systemImage: "bus") }
        Label("\(when)\(state)", systemImage: "bus")
      }
    } else {
      Label(bus?.say?.short ?? "Jammie times", systemImage: "bus")
    }
  }

  @ViewBuilder private var circle: some View {
    if let bus = bus, let next = bus.trips.first {
      let warning = bus.notes.warnings.last
      CircleWords(
        top: warning == nil
          ? bus.weekday : [bus.weekday, next.route].compactMap { $0 }.joined(separator: " "),
        symbol: warning == nil && bus.weekday == nil ? "bus" : nil, figure: next.at,
        foot: warning ?? next.route)
        .background { AccessoryWidgetBackground().clipShape(Circle()) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: speak(bus, next)))
    } else {
      CircleSymbol(name: "bus", label: bus?.say?.title ?? WidgetMessage.empty.title)
    }
  }

  @ViewBuilder private var lines: some View {
    if let bus = bus, let next = bus.trips.first {
      let after = bus.trips.dropFirst().prefix(2).map(\.at).joined(separator: ", ")
      let day = bus.label.map { "\($0), " } ?? ""
      ThreeLines(
        top: "\(day)\(next.at)\(after.isEmpty ? "" : ", then \(after)")",
        shortTop: "\(bus.weekday.map { "\($0) " } ?? "")\(next.at)",
        title: [next.place],
        foot: bus.notes.all.map { "Route \(next.route). \($0)" } + bus.notes.all.suffix(1),
        personal: false)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: speak(bus, next)))
    } else {
      AccessoryMessage(say: bus?.say ?? .empty, warning: nil)
    }
  }

  private func speak(_ bus: JammieNow, _ next: WidgetTrip) -> String {
    [
      "\(bus.label.map { "\($0), " } ?? "")\(next.at), \(next.to), route \(next.route)",
      bus.notes.all.first,
    ].compactMap { $0 }.joined(separator: ". ")
  }
}

/// Up to three lines for the wide place on the Lock Screen.
@available(iOS 16.0, *)
private struct ThreeLines: View {
  let top: String
  var shortTop: String?
  let title: [String]
  let foot: [String]
  var personal = true

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      OneOf(texts: [top, shortTop ?? top], font: .system(size: 14, weight: .semibold))
        .accented()
      OneOf(texts: title, font: .system(size: 16, weight: .semibold))
        .privacySensitive(personal)
      OneOf(texts: foot, font: .system(size: 13))
        .foregroundStyle(.secondary)
        .privacySensitive(personal)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}

/// The first text that is whole on one line. The last may shrink a little.
@available(iOS 16.0, *)
private struct OneOf: View {
  let texts: [String]
  let font: Font

  var body: some View {
    ViewThatFits(in: .horizontal) {
      ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
        Text(verbatim: text).lineLimit(1)
      }
      Text(verbatim: texts.last ?? "").lineLimit(1).minimumScaleFactor(0.75)
    }
    .font(font)
  }
}

@available(iOS 16.0, *)
private struct AccessoryMessage: View {
  let say: WidgetMessage
  let warning: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      OneOf(texts: [say.title, say.short ?? say.title], font: .system(size: 16, weight: .semibold))
        .accented()
      Text(verbatim: warning ?? say.brief ?? say.detail)
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .lineLimit(2)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

@available(iOS 16.0, *)
private struct CircleWords: View {
  let top: String?
  var symbol: String?
  let figure: String
  let foot: String?

  var body: some View {
    VStack(spacing: 0) {
      if let symbol = symbol {
        Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
      }
      if let top = top { Text(verbatim: top).font(.system(size: 10, weight: .medium)) }
      Text(verbatim: figure).font(.system(size: 16, weight: .semibold)).accented()
      if let foot = foot {
        Text(verbatim: foot).font(.system(size: 10, weight: .medium)).minimumScaleFactor(0.7)
          .privacySensitive()
      }
    }
    .lineLimit(1)
    .padding(6)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// How much of the class is over. The widget draws it again as time goes by.
@available(iOS 16.0, *)
private struct Ring: View {
  let share: Double

  var body: some View {
    ZStack {
      Circle().stroke(Color.primary.opacity(0.3), lineWidth: 5)
      Circle().trim(from: 0, to: CGFloat(share))
        .stroke(Color.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        .rotationEffect(.degrees(-90))
    }
    .padding(2.5)
  }
}

@available(iOS 16.0, *)
private struct CircleSymbol: View {
  let name: String
  let label: String

  var body: some View {
    ZStack {
      AccessoryWidgetBackground().clipShape(Circle())
      Image(systemName: name).font(.system(size: 22, weight: .medium)).accented()
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: label))
  }
}
