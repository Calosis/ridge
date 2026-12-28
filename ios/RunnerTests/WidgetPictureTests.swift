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

  /// A name that is wrong would leave an empty place and no error.
  func testEveryPictureIsThere() {
    let bundle = Bundle(for: WidgetPictureTests.self)
    for light in ["dawn", "day", "golden", "night"] {
      for place in ["road", "desk", "hall"] {
        for shape in ["", "-small", "-wide"] {
          XCTAssertNotNil(UIImage(named: "\(place)-\(light)\(shape)", in: bundle, with: nil))
        }
      }
      for life in ["bus", "work", "class"] {
        XCTAssertNotNil(UIImage(named: "\(life)-\(light)", in: bundle, with: nil))
      }
    }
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
    for (name, look) in looks {
      // Tinted widgets are white on whatever lies behind them.
      let back = look.painted ? Color.clear : Color(red: 0.25, green: 0.3, blue: 0.42)
      func each<V: View>(_ widget: String, _ size: CGSize, _ view: V) throws {
        try draw(
          view.background { back }, size, "\(widget)-\(name)", dark: look.dark, corner: 22)
      }
      for (part, size) in [
        ("small", CGSize(width: 158, height: 158)), ("medium", CGSize(width: 338, height: 158)),
        ("large", CGSize(width: 338, height: 354)),
      ] {
        let small = part == "small"
        try each(
          "today-\(part)", size,
          TodayPage(day: day, work: work, bus: bus, sky: sky, small: small, look: look))
        try each("up-next-\(part)", size, UpNextPage(day: day, sky: sky, small: small, look: look))
        try each(
          "coursework-\(part)", size, CourseworkPage(work: work, sky: sky, small: small, look: look))
        try each("jammie-\(part)", size, JammiePage(bus: bus, sky: sky, small: small, look: look))
        try each("empty-\(part)", size, JammiePage(bus: nil, sky: nil, small: small, look: look))
      }
      try each(
        "today-ipad", CGSize(width: 634, height: 305),
        TodayPage(day: day, work: work, bus: bus, sky: sky, small: false, look: look))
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
