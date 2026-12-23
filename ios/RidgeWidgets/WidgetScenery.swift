import SwiftUI

/// The mountain and the ridge, drawn from the outlines in SceneryData.
enum Scenery {
  /// The skyline in its box of 400 by 100, down to well below it.
  static let ridge: Path = {
    var points = SceneryData.ridge.split(separator: " ").compactMap(point)
    points += [CGPoint(x: 410, y: 220), CGPoint(x: -10, y: 220)]
    return Path { path in
      path.addLines(points)
      path.closeSubpath()
    }
  }()

  /// From back to front, each with the skyline first and then its faces.
  static let massifs: [[Path]] = SceneryData.massifs.map { $0.map(outlines) }

  private static func point(_ pair: Substring) -> CGPoint? {
    let parts = pair.split(separator: ",").compactMap { Double($0) }
    return parts.count == 2 ? CGPoint(x: parts[0], y: parts[1]) : nil
  }

  private static func outlines(_ text: String) -> Path {
    Path { path in
      for outline in text.split(separator: ";") {
        var x: CGFloat = 0
        var y: CGFloat = 0
        path.addLines(
          outline.split(separator: " ").compactMap(point).map { step in
            x += step.x / 10
            y += step.y / 10
            return CGPoint(x: x, y: y)
          })
        path.closeSubpath()
      }
    }
  }
}

/// The two layers of cut paper on a cover, over its pigment. `crop` picks the
/// stretch of the mountain, in 96ths, and is the same as in Ridge.
struct CutPaper: View {
  let color: Color
  let crop: Int
  let look: Look

  var body: some View {
    Canvas { context, size in
      context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color))
      guard look.painted else { return }
      for (alpha, span, top, shift) in [(0.08, 1.7, 0.30, 0.37), (0.17, 2.1, 0.52, 0.0)] {
        let wide = size.width * CGFloat(span)
        let along = (Double(crop) / 96 + shift).truncatingRemainder(dividingBy: 1)
        var layer = context
        layer.translateBy(x: -(wide - size.width) * CGFloat(along), y: size.height * CGFloat(top))
        layer.scaleBy(x: wide / 400, y: size.height * 0.62 / 100)
        layer.fill(Scenery.ridge, with: .color(Color.black.opacity(alpha)))
      }
    }
    .accessibilityHidden(true)
  }
}

/// The whole mountain, to stand on the lower edge of an empty widget.
struct Horizon: View {
  let look: Look

  var body: some View {
    Canvas { context, size in
      let scale = size.width / 400
      context.translateBy(x: 0, y: size.height - 79 * scale)
      context.scaleBy(x: scale, y: scale)
      context.translateBy(x: 0, y: -21)
      context.fill(Scenery.ridge, with: .color(look.ink.opacity(look.painted ? 0.1 : 0.16)))
    }
    .accessibilityHidden(true)
  }
}

/// Table Mountain under the sky of the moment.
struct Landscape: View {
  let scene: String
  let look: Look
  /// Where the mountain stands, as a share of the width, and how large.
  var anchor = 0.64
  var zoom = 0.86
  /// Height at the foot that belongs to the paper in front of the bay.
  var paper = 0.0
  /// A picture of its own: the near hill is a hill, not the paper of the
  /// widget, and the sun keeps clear of the date.
  var framed = false

  /// The colours of one scene. See SceneryData.
  static func colours(_ scene: String, dark: Bool) -> [UInt32] {
    let names = [dark ? "\(scene) dark" : scene, scene, "navy"]
    return names.compactMap { SceneryData.colours[$0] }.first { $0.count == 28 }
      ?? Array(repeating: 0xFF10_1B2A, count: 28)
  }

  /// Whether dark text is easier to read on it.
  static func bright(_ scene: String, _ look: Look) -> Bool {
    look.painted && !look.dark && ["dawn", "day", "golden"].contains(scene)
  }

  private var light: (x: Double, y: Double, size: Double)? {
    switch scene {
    case "dawn": return (0.86, 0.62, 12)
    case "day": return (0.84, framed ? 0.52 : 0.26, 12)
    case "golden": return (0.90, 0.50, 13)
    case "night": return (0.84, framed ? 0.52 : 0.26, 10)
    default: return nil
    }
  }

  var body: some View {
    let colours = Landscape.colours(scene, dark: look.dark)
    Canvas { context, size in
      let w = Double(size.width)
      let h = Double(size.height) - paper
      let shore = h - min(max(h * 0.12, 8), 40)
      draw(sky: colours, in: context, size, shore)
      if let light = light {
        draw(light: light, colours, in: context, w, shore)
      }

      let scale = min(w / 400, (h * 0.27 + 16.5) / 85) * zoom
      var land = context
      land.translateBy(
        x: CGFloat(anchor * w - 0.5 * 828 * scale), y: CGFloat(shore + 85 * scale * 0.06))
      land.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
      for (index, paths) in Scenery.massifs.enumerated() {
        let first = index == 0 ? 7 : index == 1 ? 14 : 21
        draw(paths, Array(colours[first..<first + 7]), haze: colours[2], in: land)
      }
      draw(dunes: colours, in: context, size, shore)
    }
    .accessibilityHidden(true)
  }

  private func draw(sky colours: [UInt32], in context: GraphicsContext, _ size: CGSize, _ shore: Double)
  {
    context.fill(
      Path(CGRect(origin: .zero, size: size)),
      with: .linearGradient(
        Gradient(stops: [
          .init(color: Color(argb: colours[0]), location: 0),
          .init(color: Color(argb: colours[1]), location: 0.52),
          .init(color: Color(argb: colours[2]), location: 0.84),
        ]),
        startPoint: .zero, endPoint: CGPoint(x: 0, y: shore / 0.84)))
  }

  private func draw(
    light: (x: Double, y: Double, size: Double), _ colours: [UInt32],
    in context: GraphicsContext, _ width: Double, _ shore: Double
  ) {
    let center = CGPoint(x: light.x * width, y: light.y * shore)
    func circle(_ radius: Double) -> Path {
      Path(
        ellipseIn: CGRect(
          x: Double(center.x) - radius, y: Double(center.y) - radius, width: 2 * radius,
          height: 2 * radius))
    }
    let glow = Color(argb: colours[4])
    context.fill(
      circle(light.size * 5),
      with: .radialGradient(
        Gradient(colors: [glow, glow.opacity(0.35), glow.opacity(0)]),
        center: center, startRadius: 0, endRadius: CGFloat(light.size * 5)))
    context.fill(circle(light.size), with: .color(Color(argb: colours[3])))
  }

  /// One mountain: rock that pales towards its foot, and light on its faces.
  private func draw(
    _ paths: [Path], _ colours: [UInt32], haze: UInt32, in context: GraphicsContext
  ) {
    guard let skyline = paths.first else { return }
    let summit = CGPoint(x: 0, y: -87)
    context.fill(
      skyline,
      with: .linearGradient(
        Gradient(stops: [
          .init(color: Color(argb: colours[0]), location: 0),
          .init(color: Color.mix(colours[0], colours[1], 0.3), location: 0.5),
          .init(color: Color(argb: colours[1]), location: 0.84),
          .init(color: Color(argb: haze), location: 0.99),
        ]),
        startPoint: summit, endPoint: .zero))
    var rock = context
    rock.clip(to: skyline)
    for (path, argb) in zip(paths.dropFirst(), colours.dropFirst(2)) where argb >> 24 > 4 {
      let color = Color(argb: argb)
      rock.fill(
        path,
        with: .linearGradient(
          Gradient(stops: [
            .init(color: color, location: 0.1),
            .init(color: color.opacity(0.8), location: 0.5),
            .init(color: color.opacity(0), location: 0.92),
          ]),
          startPoint: summit, endPoint: .zero),
        style: FillStyle(eoFill: true))
    }
  }

  /// Two low hills in front of the bay.
  private func draw(
    dunes colours: [UInt32], in context: GraphicsContext, _ size: CGSize, _ shore: Double
  ) {
    let w = Double(size.width)
    let h = Double(size.height)
    func hill(_ from: Double, _ a: Double, _ b: Double, _ to: Double) -> Path {
      Path { path in
        path.move(to: CGPoint(x: 0, y: from))
        path.addCurve(
          to: CGPoint(x: w, y: to), control1: CGPoint(x: w * 0.32, y: a),
          control2: CGPoint(x: w * 0.66, y: b))
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
      }
    }
    let ground = h - paper
    let rise = ground - shore
    context.fill(
      hill(shore + rise * 0.1, shore - rise * 0.35, shore + rise * 0.6, shore + rise * 0.05),
      with: .linearGradient(
        Gradient(colors: [Color(argb: colours[5]), Color(argb: colours[6])]),
        startPoint: CGPoint(x: 0, y: shore - rise * 0.2), endPoint: CGPoint(x: 0, y: ground)))
    context.fill(
      hill(ground - rise * 0.2, ground - rise * 0.05, ground - rise * 0.85, ground - rise * 0.3),
      with: .color(framed ? Color.mix(colours[5], 0xFF0F_1C2E, 0.22) : look.canvas))
  }
}
