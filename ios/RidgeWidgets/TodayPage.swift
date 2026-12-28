import SwiftUI
import WidgetKit

/// The day at a glance: the next class, what is due and the next Jammie, under
/// the sky of the hour.
struct TodayPage: View {
  let day: DayNow?
  let work: WorkNow?
  let bus: JammieNow?
  let sky: SkyNow?
  let small: Bool
  let look: Look

  static let link = "ridge://open/today"

  var body: some View {
    if day == nil && work == nil && bus == nil {
      MessagePage(say: .empty, small: small, look: look)
    } else {
      GeometryReader { space in page(Double(space.size.width), Double(space.size.height)) }
    }
  }

  private func page(_ width: Double, _ height: Double) -> some View {
    let wide = PageText.wide(width, look.text)
    let due = (work?.rows ?? []).map { WidgetRow($0, due: true) }
    let rides = bus.map { bus in bus.trips.map { WidgetRow(ride: $0, bus) } } ?? []
    // A widget of one row of icons has no room for a list.
    let low = height < 220
    return WidgetPage(
      subject: subject(low ? [due.first, rides.first].compactMap { $0 } : nil),
      rows: low ? [] : classes(more: wide), beside: low ? [] : [due, rides],
      foot: { _ in todayNotes(day, old: work?.old) }, picture: .sky(sky, date: true),
      link: TodayPage.link, small: small, look: look)
  }

  /// `next` is what a widget without a list may still name.
  private func subject(_ next: [WidgetRow]?) -> WidgetSubject {
    guard let day = day, let head = day.head else {
      return WidgetSubject(say: day?.say, notes: day?.notes)
    }
    guard let next = next else {
      var subject = WidgetSubject(head, day, leads: LeadWords.glance(head, day))
      if let calm = day.calm {
        // Nothing more is on today, so what comes next is one of the rows.
        subject.line = calm
        subject.link = UpNextPage.link
      }
      return subject
    }
    let after = next.min { $0.moment < $1.moment }
      .map { "\($0.figure), \($0.titles.last ?? "")" }
    return WidgetSubject(
      head, day, leads: LeadWords.lesson(head, day, warnings: [], after: after))
  }

  private func classes(more: Bool) -> [WidgetRow] {
    guard let day = day, let head = day.head else { return [] }
    let label = day.weekday == nil ? nil : day.label
    let rows = WidgetRow.day(day, more: more && day.calm == nil, label: label)
    return day.calm == nil ? rows : [WidgetRow(head, label: day.label)] + rows
  }
}

/// The sky of the hour, and on it which day it is.
struct SkyPicture: View {
  let sky: SkyNow?
  let date: Bool
  let look: Look

  var body: some View {
    GeometryReader { space in
      let width = Double(space.size.width)
      let height = Double(space.size.height)
      let narrow = width < 220
      let low = height < 90
      let tiny = narrow && height < 55
      ZStack(alignment: .topLeading) {
        // Beside the date, or below it where there is no room for that.
        Landscape(
          scene: sky?.scene ?? "navy", look: look, anchor: narrow ? (tiny ? 0.8 : 0.7) : low ? 0.8 : 0.68,
          zoom: !date ? 1 : tiny ? 0.44 : narrow ? 0.6 : low ? 0.68 : 1,
          high: low ? 0.88 : 0.62)
        if date { words(width, height) }
      }
      .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
      .clipped()
    }
  }

  private func words(_ width: Double, _ height: Double) -> some View {
    let edge = width < 220 ? WidgetSpace.small : WidgetSpace.edge
    let scale = min(look.text, 1.15)
    let top = height > 100 ? 15.0 : height > 60 ? 11 : 9
    // Without the day when Ridge has not been opened for so long that it could
    // be wrong.
    let title = sky?.weekday ?? "Ridge"
    let small = 12.5 * scale
    func fits(_ size: Double) -> Bool {
      top + size * widgetLine < height * (width < 220 ? 0.6 : 0.66) && fontRuler.fits(title, .serif, size, in: width - 2 * edge)
    }
    let sizes = width < 220 ? [21.0, 19] : [26, 23, 20, 18]
    let size = sizes.map { $0 * scale }.first(where: fits) ?? 17
    // It must not come down to the mountain.
    let room = top + (size + small) * widgetLine < height * (width < 220 ? 0.62 : 0.76)
    let beside = !room && width > 220
    let bright = Landscape.bright(sky?.scene ?? "navy", look)
    return Group {
      if beside {
        HStack(alignment: .firstTextBaseline, spacing: 9) { lines(title, size, small, true) }
      } else {
        VStack(alignment: .leading, spacing: 0) { lines(title, size, small, room) }
      }
    }
    .foregroundStyle(
      look.painted ? Color(argb: bright ? 0xFF0F_1C2E : 0xFFF5_EEE2) : Color.white)
    .padding(.top, CGFloat(top))
    .padding(.leading, CGFloat(edge))
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private func lines(_ title: String, _ size: Double, _ small: Double, _ dated: Bool)
    -> some View
  {
    Words(title, .serif, size).accented()
    if dated, let date = sky?.date { Words(date, .strong, small) }
  }
}
