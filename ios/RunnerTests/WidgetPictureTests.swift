import CoreText
import SwiftUI
import UIKit
import WidgetKit
import XCTest

/// Draws the widgets of the made-up student in Sample.json with the fonts of
/// RidgeWidgets. The pictures go to the folder in RIDGE_PICTURES, for looking
/// at. A Home Screen adds its own margins, glass and tint.
@MainActor
final class WidgetPictureTests: XCTestCase {
  private static let widgets = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("RidgeWidgets")

  private func look(dark: Bool = false, painted: Bool = true, text: Double = 1) -> Look {
    Look(dark: dark, painted: painted, framed: painted, text: text)
  }

  private var window: UIWindow!

  override func setUp() async throws {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    window = UIWindow(windowScene: try XCTUnwrap(scene))
    window.isHidden = false
  }

  override func tearDown() async throws {
    window = nil
  }

  private func registerFonts() throws {
    for name in ["RidgeSans-Regular", "RidgeSans-SemiBold", "RidgeSerif-SemiBold"] {
      if UIFont(name: name, size: 12) != nil { continue }
      let url = Self.widgets.appendingPathComponent("Fonts/\(name).ttf")
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      XCTAssertNotNil(UIFont(name: name, size: 12), "\(name) has another PostScript name")
    }
  }

  private func sample() throws -> WidgetSnapshot {
    let file = Self.widgets.appendingPathComponent("Sample.json")
    return try XCTUnwrap(WidgetSnapshot(Data(contentsOf: file)))
  }

  private func draw<V: View>(_ view: V, _ size: CGSize, _ name: String, dark: Bool, corner: CGFloat)
    throws
  {
    let host = UIHostingController(
      rootView: view.frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .environment(\.colorScheme, dark ? .dark : .light))
    // Below the notch, which would push the content down.
    let frame = CGRect(origin: CGPoint(x: 8, y: 160), size: size)
    host.view.frame = frame
    host.view.backgroundColor = .clear
    window.addSubview(host.view)
    host.view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    let picture = UIGraphicsImageRenderer(size: size).image { _ in
      host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
    }
    host.view.removeFromSuperview()
    let data = try XCTUnwrap(picture.pngData())
    XCTAssertGreaterThan(data.count, 1500, "\(name) is empty")

    let folder = ProcessInfo.processInfo.environment["RIDGE_PICTURES"] ?? ""
    guard !folder.isEmpty else { return }
    let url = URL(fileURLWithPath: folder, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    try data.write(to: url.appendingPathComponent("\(name).png"))
  }

  func testDrawsEveryWidget() throws {
    try registerFonts()
    let sample = try sample()
    let now = Date(timeIntervalSince1970: 1_792_484_400)
    let day = sample.day(at: now)
    let work = sample.work(at: now)
    let bus = sample.jammie(at: now)
    let sky = sample.sky(at: now)
    let looks = [
      ("day", look()), ("night", look(dark: true)), ("large-text", look(text: 1.65)),
      ("tinted", look(dark: true, painted: false)),
    ]
    let small = CGSize(width: 158, height: 158)
    let medium = CGSize(width: 338, height: 158)
    for (name, look) in looks {
      // Tinted widgets are white on whatever lies behind them.
      let back = look.painted ? Color.clear : Color(red: 0.25, green: 0.3, blue: 0.42)
      func each<V: View>(_ widget: String, _ size: CGSize, _ view: V) throws {
        try draw(
          view.background { back }, size, "\(widget)-\(name)", dark: look.dark, corner: 22)
      }
      func today(_ size: TodayPage.Size) -> TodayPage {
        TodayPage(day: day, work: work, bus: bus, sky: sky, size: size, look: look)
      }
      try each("today-small", small, today(.small))
      try each("today-medium", medium, today(.medium))
      try each("today-large", CGSize(width: 338, height: 354), today(.large))
      try each("today-ipad", CGSize(width: 634, height: 305), today(.wide))
      try each("up-next-small", small, UpNextPage(day: day, small: true, look: look))
      try each("up-next-medium", medium, UpNextPage(day: day, small: false, look: look))
      try each("coursework-small", small, CourseworkPage(work: work, small: true, look: look))
      try each("coursework-medium", medium, CourseworkPage(work: work, small: false, look: look))
      try each("jammie-small", small, JammiePage(bus: bus, small: true, look: look))
      try each("jammie-medium", medium, JammiePage(bus: bus, small: false, look: look))
      try each("empty-small", small, UpNextPage(day: nil, small: true, look: look))
      try each("empty-medium", medium, JammiePage(bus: nil, small: false, look: look))
    }
  }

  func testDrawsTheLockScreen() throws {
    guard #available(iOS 16.0, *) else { return }
    let sample = try sample()
    let now = Date(timeIntervalSince1970: 1_792_484_400)
    let sizes: [(String, WidgetFamily, CGSize)] = [
      ("line", .accessoryInline, CGSize(width: 234, height: 26)),
      ("circle", .accessoryCircular, CGSize(width: 76, height: 76)),
      ("wide", .accessoryRectangular, CGSize(width: 172, height: 76)),
    ]
    for (name, family, size) in sizes {
      try draw(
        UpNextAccessory(day: sample.day(at: now), family: family).background { Color.black }
          .foregroundStyle(.white),
        size, "lock-up-next-\(name)", dark: true, corner: 0)
      try draw(
        JammieAccessory(bus: sample.jammie(at: now), family: family).background { Color.black }
          .foregroundStyle(.white),
        size, "lock-jammie-\(name)", dark: true, corner: 0)
    }
  }
}
