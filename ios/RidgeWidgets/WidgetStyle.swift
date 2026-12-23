import SwiftUI
import UIKit
import WidgetKit

/// Where a widget is shown, and how large its text is.
struct Look {
  let dark: Bool
  /// False where iOS paints everything in one colour: tinted and clear Home
  /// Screens, StandBy at night and the Lock Screen.
  let painted: Bool
  /// False where iOS takes the background away, as in StandBy.
  let framed: Bool
  let text: Double

  /// The student's text size first, then what a widget has room for.
  func scales(_ most: Double) -> [Double] { widgetScales(text, most: most) }

  func pick(_ shades: WidgetPaint) -> WidgetPaint.Shades { dark ? shades.night : shades.day }

  private func own(_ day: UInt32, _ night: UInt32, plain: Double) -> Color {
    painted ? Color(argb: dark ? night : day) : Color.white.opacity(plain)
  }

  var canvas: Color { own(0xFFF4_EFE7, 0xFF10_1B2A, plain: 0) }
  var surface: Color { own(0xFFFF_FCF7, 0xFF1A_2839, plain: 0.1) }
  var line: Color { own(0xFFE0_D7C9, 0xFF30_425A, plain: 0.3) }
  var ink: Color { own(0xFF0F_1C2E, 0xFFF5_EEE2, plain: 1) }
  var ink2: Color { own(0xFF4A_5464, 0xFFBE_C1C4, plain: 0.85) }
  var ink3: Color { own(0xFF65_6C79, 0xFF98_A2AE, plain: 0.7) }

  func tone(_ paint: WidgetPaint) -> Color {
    painted ? Color(argb: pick(paint).tone) : .white
  }

  func wash(_ paint: WidgetPaint) -> Color {
    painted ? Color(argb: pick(paint).wash) : Color.white.opacity(0.14)
  }

  /// A painted cover. In one colour it is a pane that lets the wallpaper through.
  func cover(_ paint: WidgetPaint) -> Color {
    painted ? Color(argb: pick(paint).solid) : Color.white.opacity(0.14)
  }

  /// On paint.
  static let cream = Color(argb: 0xFFFF_FBF3)
  static let cream2 = Color(argb: 0xE0FF_FBF3)
  static let sun = Color(argb: 0xFFF0_A83A)
}

extension Color {
  init(argb: UInt32) {
    self.init(
      .sRGB,
      red: Double(argb >> 16 & 0xFF) / 255,
      green: Double(argb >> 8 & 0xFF) / 255,
      blue: Double(argb & 0xFF) / 255,
      opacity: Double(argb >> 24) / 255)
  }

  static func mix(_ a: UInt32, _ b: UInt32, _ share: Double) -> Color {
    func part(_ shift: UInt32) -> Double {
      let from = Double(a >> shift & 0xFF)
      return (from + (Double(b >> shift & 0xFF) - from) * share) / 255
    }
    return Color(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: part(24))
  }
}

extension DynamicTypeSize {
  /// How much larger than usual text is, as with the body text of iOS.
  fileprivate var zoom: Double {
    switch self {
    case .xSmall: return 0.85
    case .small: return 0.9
    case .medium: return 0.95
    case .large: return 1
    case .xLarge: return 1.12
    case .xxLarge: return 1.24
    case .xxxLarge: return 1.35
    case .accessibility1: return 1.65
    case .accessibility2: return 1.95
    case .accessibility3: return 2.35
    case .accessibility4: return 2.75
    case .accessibility5: return 3.1
    @unknown default: return 1
    }
  }
}

/// Hands on the Look of this very place.
struct LookReader<Content: View>: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dynamicTypeSize) private var size
  @Environment(\.showsWidgetContainerBackground) private var framed
  @ViewBuilder let content: (Look) -> Content

  var body: some View {
    if #available(iOS 16.0, *) {
      ModeReader { painted in content(look(painted)) }
    } else {
      content(look(true))
    }
  }

  private func look(_ painted: Bool) -> Look {
    // Without a background a widget stands on black.
    Look(dark: scheme == .dark || !framed, painted: painted, framed: framed, text: size.zoom)
  }
}

@available(iOS 16.0, *)
private struct ModeReader<Content: View>: View {
  @Environment(\.widgetRenderingMode) private var mode
  @ViewBuilder let content: (Bool) -> Content

  var body: some View { content(mode == .fullColor) }
}

// Text

extension WidgetFace {
  /// The PostScript names of the files in Fonts/.
  fileprivate var name: String {
    switch self {
    case .serif: return "RidgeSerif-SemiBold"
    case .text: return "RidgeSans-Regular"
    case .strong: return "RidgeSans-SemiBold"
    }
  }

  func font(_ size: Double) -> Font { .custom(name, fixedSize: CGFloat(size)) }
}

/// Measures with the very fonts that are drawn.
struct FontRuler: TextRuler {
  private static let fonts = WidgetFace.allCases.reduce(into: [WidgetFace: UIFont]()) {
    $0[$1] = UIFont(name: $1.name, size: 100) ?? .systemFont(ofSize: 104)
  }

  func width(_ text: String, _ face: WidgetFace, _ size: Double) -> Double {
    guard let font = FontRuler.fonts[face] else { return 0 }
    return Double((text as NSString).size(withAttributes: [.font: font]).width) * size / 100
  }
}

let fontRuler = FontRuler()

/// Text whose lines were counted before it was drawn.
struct Words: View {
  let text: String
  let face: WidgetFace
  let size: Double
  var lines = 1

  init(_ text: String, _ face: WidgetFace, _ size: Double, lines: Int = 1) {
    self.text = text
    self.face = face
    self.size = size
    self.lines = lines
  }

  var body: some View {
    Text(verbatim: text)
      .font(face.font(size))
      .lineLimit(lines)
      // A measurement may be off by a hair. Better that than an ellipsis.
      .minimumScaleFactor(0.94)
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A time or a count, cut close to its digits.
struct Figure: View {
  let text: String
  let size: Double

  init(_ text: String, _ size: Double) {
    self.text = text
    self.size = size
  }

  var body: some View {
    Text(verbatim: text)
      .font(WidgetFace.serif.font(size))
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      // The font leaves room above and below that digits do not use.
      .padding(.top, CGFloat(-size * 0.2))
      .padding(.bottom, CGFloat(-size * 0.22))
      .accented()
  }
}

// Differences between versions of iOS

extension View {
  /// Takes the colour of a tinted Home Screen.
  @ViewBuilder func accented() -> some View {
    if #available(iOS 16.0, *) { widgetAccentable() } else { self }
  }

  /// Since iOS 17 the system decides whether a background is shown.
  @ViewBuilder func widgetBackdrop<B: View>(@ViewBuilder _ backdrop: () -> B) -> some View {
    #if WIDGET_PICTURES
      // The tests draw a widget without iOS around it.
      frame(maxWidth: .infinity, maxHeight: .infinity).background { backdrop() }
    #else
      if #available(iOS 17.0, *) {
        containerBackground(for: .widget) { backdrop() }
      } else {
        frame(maxWidth: .infinity, maxHeight: .infinity).background { backdrop() }
      }
    #endif
  }

  /// Opens a page of Ridge. Only a widget with room for lists uses it: a small
  /// one is a single button.
  @ViewBuilder func opens(_ link: String?) -> some View {
    if let link = link, let url = URL(string: link) {
      Link(destination: url) { self }
    } else {
      self
    }
  }
}
