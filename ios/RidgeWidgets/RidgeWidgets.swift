import SwiftUI
import WidgetKit

@main
struct RidgeWidgetBundle: WidgetBundle {
  var body: some Widget {
    TodayWidget()
    UpNextWidget()
    CourseworkWidget()
    JammieWidget()
  }
}

// The names and descriptions are those of home_widgets.dart.

struct TodayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: HomeWidget.today.rawValue, provider: RidgeProvider(kind: .today)) {
      RidgeWidgetView(kind: .today, entry: $0)
    }
    .configurationDisplayName("Today")
    .description("Your classes, what is due and the next Jammie.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    .contentMarginsDisabled()
  }
}

struct UpNextWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: HomeWidget.upNext.rawValue, provider: RidgeProvider(kind: .upNext)) {
      RidgeWidgetView(kind: .upNext, entry: $0)
    }
    .configurationDisplayName("Up next")
    .description("Your next class or exam, then the rest of the day.")
    .supportedFamilies(lockScreenToo)
    .contentMarginsDisabled()
  }
}

struct CourseworkWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: HomeWidget.coursework.rawValue, provider: RidgeProvider(kind: .coursework)
    ) {
      RidgeWidgetView(kind: .coursework, entry: $0)
    }
    .configurationDisplayName("Coursework")
    .description("What is due next, and how long you have.")
    .supportedFamilies([.systemSmall, .systemMedium])
    .contentMarginsDisabled()
  }
}

struct JammieWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: HomeWidget.jammie.rawValue, provider: RidgeProvider(kind: .jammie)) {
      RidgeWidgetView(kind: .jammie, entry: $0)
    }
    .configurationDisplayName("Jammie")
    .description("The next Jammies from your stop.")
    .supportedFamilies(lockScreenToo)
    .contentMarginsDisabled()
  }
}

private let lockScreenToo: [WidgetFamily] = {
  var all: [WidgetFamily] = [.systemSmall, .systemMedium]
  if #available(iOS 16.0, *) {
    all += [.accessoryInline, .accessoryCircular, .accessoryRectangular]
  }
  return all
}()

/// One state of a widget, and from when it is shown.
struct RidgeEntry: TimelineEntry {
  let date: Date
  /// The time in the snapshot. Not `date` for the sample, which has its own day.
  let moment: Date
  let snapshot: WidgetSnapshot?
  var say: WidgetMessage?
  var relevance: TimelineEntryRelevance?

  /// A made-up student, for a gallery that has nothing of its own to show.
  static func sample() -> RidgeEntry {
    let url = Bundle.main.url(forResource: "Sample", withExtension: "json")
    return RidgeEntry(
      date: Date(), moment: Date(timeIntervalSince1970: 1_792_484_400),
      snapshot: WidgetSnapshot(url.flatMap { try? Data(contentsOf: $0) }))
  }
}

/// Reads what Ridge has written. Nothing is fetched or worked out here.
struct RidgeProvider: TimelineProvider {
  let kind: HomeWidget

  private func saved() throws -> WidgetSnapshot? {
    WidgetSnapshot(try WidgetStore.shared()?.read().document)
  }

  func placeholder(in context: Context) -> RidgeEntry { .sample() }

  func getSnapshot(in context: Context, completion: @escaping (RidgeEntry) -> Void) {
    let now = Date()
    let own = try? saved()
    if context.isPreview && own == nil {
      completion(.sample())
    } else {
      completion(RidgeEntry(date: now, moment: now, snapshot: own))
    }
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<RidgeEntry>) -> Void) {
    let now = Date()
    let snapshot: WidgetSnapshot?
    do {
      snapshot = try saved()
    } catch {
      // Not unlocked since it was switched on. The file is there, but closed.
      let locked = WidgetMessage(
        title: "Your day, right here", detail: "Unlock your device to see it.",
        short: "Unlock first", brief: "For your day")
      completion(
        Timeline(
          entries: [RidgeEntry(date: now, moment: now, snapshot: nil, say: locked)],
          policy: .after(now.addingTimeInterval(15 * 60))))
      return
    }
    let schedule = WidgetSchedule(kind, snapshot, from: now)
    let entries = schedule.dates.enumerated().map { index, date -> RidgeEntry in
      let score = widgetRelevance(kind, snapshot, at: date)
      let next = index + 1 < schedule.dates.count ? schedule.dates[index + 1] : schedule.reload
      return RidgeEntry(
        date: date, moment: date, snapshot: snapshot,
        relevance: TimelineEntryRelevance(
          score: Float(score), duration: max(0, next.timeIntervalSince(date))))
    }
    completion(Timeline(entries: entries, policy: .after(schedule.reload)))
  }
}

/// Picks the page for a widget and its size.
struct RidgeWidgetView: View {
  @Environment(\.widgetFamily) private var family

  let kind: HomeWidget
  let entry: RidgeEntry

  private var onLockScreen: Bool {
    if #available(iOS 16.0, *) {
      return [.accessoryInline, .accessoryCircular, .accessoryRectangular].contains(family)
    }
    return false
  }

  var body: some View {
    let now = entry.moment
    let snapshot = entry.snapshot
    if onLockScreen {
      if #available(iOS 16.0, *) {
        accessory.widgetBackdrop { EmptyView() }
      }
    } else {
      LookReader { look in
        if let say = entry.say {
          MessagePage(say: say, link: TodayPage.link, look: look)
        } else {
          switch kind {
          case .today:
            TodayPage(
              day: snapshot?.day(at: now), work: snapshot?.work(at: now),
              bus: snapshot?.jammie(at: now), sky: snapshot?.sky(at: now), size: size, look: look)
          case .upNext:
            UpNextPage(day: snapshot?.day(at: now), small: family == .systemSmall, look: look)
          case .coursework:
            CourseworkPage(work: snapshot?.work(at: now), small: family == .systemSmall, look: look)
          case .jammie:
            JammiePage(bus: snapshot?.jammie(at: now), small: family == .systemSmall, look: look)
          }
        }
      }
    }
  }

  private var size: TodayPage.Size {
    switch family {
    case .systemSmall: return .small
    case .systemLarge: return .large
    case .systemExtraLarge: return .wide
    default: return .medium
    }
  }

  @available(iOS 16.0, *)
  @ViewBuilder private var accessory: some View {
    if kind == .jammie {
      JammieAccessory(bus: entry.snapshot?.jammie(at: entry.moment), family: family)
    } else {
      UpNextAccessory(day: entry.snapshot?.day(at: entry.moment), family: family)
    }
  }
}
