import Foundation

/// The names are shared with HomeWidgetKind in home_widgets.dart, and iOS knows
/// each widget by its name, so they cannot change.
enum HomeWidget: String, CaseIterable {
  case today, upNext, coursework, jammie

  var parts: [WidgetSnapshot.Part] {
    switch self {
    case .today: return [.day, .work, .jammie, .sky]
    case .upNext: return [.day, .sky]
    case .coursework: return [.work, .sky]
    case .jammie: return [.jammie, .sky]
    }
  }
}

/// When a widget changes. iOS draws all the entries it gets at once, in little
/// memory, so it gets those of the next two days and asks again well before
/// they run out.
struct WidgetSchedule: Equatable {
  static let most = 48
  static let reach: TimeInterval = 2 * 86400

  /// The first is now.
  let dates: [Date]
  /// When to ask Ridge's file again.
  let reload: Date

  init(_ kind: HomeWidget, _ snapshot: WidgetSnapshot?, from now: Date) {
    let end = now.addingTimeInterval(WidgetSchedule.reach)
    let changes = Set(kind.parts.flatMap { snapshot?.changes(of: $0) ?? [] })
      .filter { $0 > now && $0 <= end }
      .sorted()
    dates = [now] + changes.prefix(WidgetSchedule.most - 1)
    // A quarter is left for when iOS takes its time.
    let due = changes.count < WidgetSchedule.most
      ? now.addingTimeInterval(WidgetSchedule.reach / 2)
      : dates[WidgetSchedule.most * 3 / 4]
    reload = max(due, now.addingTimeInterval(15 * 60))
  }

  /// The widgets that would look different with `new` than with `old`, at any
  /// time that iOS may already have drawn. Only these need to be drawn again.
  static func changed(from old: WidgetSnapshot?, to new: WidgetSnapshot?, at now: Date)
    -> [HomeWidget]
  {
    guard let old = old, let new = new else {
      return old == nil && new == nil ? [] : HomeWidget.allCases
    }
    let end = now.addingTimeInterval(reach)
    let parts = WidgetSnapshot.Part.allCases.filter { part in
      let times = Set([old, new].flatMap { $0.changes(of: part) })
        .filter { $0 > now && $0 <= end }
      return ([now] + times).contains { time in
        switch part {
        case .day: return old.day(at: time) != new.day(at: time)
        case .work: return old.work(at: time) != new.work(at: time)
        case .jammie: return old.jammie(at: time) != new.jammie(at: time)
        case .sky: return old.sky(at: time) != new.sky(at: time)
        }
      }
    }
    return HomeWidget.allCases.filter { !Set($0.parts).isDisjoint(with: parts) }
  }
}

/// How much `kind` matters at one moment, for a stack that turns by itself.
/// Nothing is ever urgent: a widget is there to be looked at.
func widgetRelevance(_ kind: HomeWidget, _ snapshot: WidgetSnapshot?, at now: Date) -> Double {
  func day() -> Double {
    guard let day = snapshot?.day(at: now), day.head != nil else { return 0 }
    return day.on ? 70 : day.weekday == nil ? 60 : 10
  }
  func work() -> Double {
    guard let first = snapshot?.work(at: now)?.rows.first else { return 0 }
    return first.soon ? 60 : 20
  }
  func jammie() -> Double {
    guard let bus = snapshot?.jammie(at: now), !bus.trips.isEmpty else { return 0 }
    return bus.label == nil ? 40 : 5
  }
  switch kind {
  case .today: return max(day(), work(), jammie())
  case .upNext: return day()
  case .coursework: return work()
  case .jammie: return jammie()
  }
}
