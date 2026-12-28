import SwiftUI

/// The mountain and the ridge, drawn from the outlines in SceneryData.
enum Scenery {
  /// From back to front, each with the skyline first and then its faces.
  static let massifs: [[Path]] = SceneryData.massifs.map { $0.map(outlines) }

  /// All of them in one tone.
  static let skyline = Path { path in
    for paths in massifs { if let outline = paths.first { path.addPath(outline) } }
  }

  /// One row of trees, and the light on them.
  static let trees = outlines(SceneryData.trees)
  static let leaves = outlines(SceneryData.leaves)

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

/// The road with the Jammie, the desk and the lecture hall, painted by Ridge's
/// own painters. See tools/home_widget_scenes.py.
struct Scene: View {
  enum Place: String {
    case road, desk, hall

    /// What there is while the student has something to be there for.
    fileprivate var life: String {
      switch self {
      case .road: return "bus"
      case .desk: return "work"
      case .hall: return "class"
      }
    }
  }

  let place: Place
  /// The Jammie is on the road, work is on the desk, or people are in the hall.
  let life: Bool
  let light: String
  let look: Look

  private var hour: String {
    ["dawn", "day", "golden", "night"].contains(light) ? light : "day"
  }

  var body: some View {
    GeometryReader { space in
      let fit = SceneFit(
        width: Double(space.size.width), height: Double(space.size.height), bus: place == .road)
      ZStack(alignment: .topLeading) {
        picture("\(place.rawValue)-\(hour)\(fit.shape.suffix)")
          .frame(width: CGFloat(fit.width), height: CGFloat(fit.height))
          .offset(x: CGFloat(fit.x), y: CGFloat(fit.y))
        if life {
          picture("\(place.life)-\(hour)")
            .frame(width: CGFloat(fit.lifeWidth), height: CGFloat(fit.height))
            .offset(x: CGFloat(fit.lifeX), y: CGFloat(fit.y))
        }
      }
      .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
      .clipped()
    }
    .environment(\.colorScheme, look.dark ? .dark : .light)
    .accessibilityHidden(true)
  }

  /// In one colour a picture would be a plain block, unless iOS may turn it grey.
  @ViewBuilder private func picture(_ name: String) -> some View {
    let image = Image(name, bundle: Bundle(for: SceneBundle.self)).resizable()
    if #available(iOS 18.0, *) {
      image.widgetAccentedRenderingMode(.desaturated)
    } else {
      image
    }
  }
}

/// The widgets, or the tests that draw them.
private final class SceneBundle {}

/// Which of the shapes of a picture fills a place, and where it lies. A widget
/// cuts off the sides rather than the top and the foot.
struct SceneFit {
  struct Shape {
    let suffix: String
    let width: Double
  }

  /// All pictures are 92 high. What moves in them is 120 wide.
  private static let high = 92.0
  private static let moving = 120.0
  private static let shapes = [
    Shape(suffix: "-small", width: 184), Shape(suffix: "", width: 276), Shape(suffix: "-wide", width: 386),
  ]

  let shape: Shape
  let x, y, width, height, lifeX, lifeWidth: Double

  init(width room: Double, height tall: Double, bus: Bool) {
    // A little less of the height looks better than no sides. The smallest one
    // has too few pixels for a wide place.
    let ratio = room / tall * 0.77
    let shapes = SceneFit.shapes.dropFirst(room > 240 ? 1 : 0)
    shape = shapes.first { $0.width / SceneFit.high >= ratio } ?? SceneFit.shapes[2]
    let scale = max(tall / SceneFit.high, room / shape.width)
    width = shape.width * scale
    height = SceneFit.high * scale
    y = (tall - height) / 2
    lifeWidth = SceneFit.moving * scale
    // Where there is room for a part of the room only, that is the side of the
    // lamp or of the lecturer. The bus leaves the stop in sight.
    let moved = bus || room / tall > 1.9 ? 0 : min(32 * scale, width - room)
    x = (room - moved - width) / 2
    let free = (room - lifeWidth) / 2
    let back = bus
      ? min(max(0, free), scale * (shape.width > 360 ? 0 : shape.width > 230 ? 12 : 31)) : moved / 2
    lifeX = free - back
  }
}

/// Table Mountain under the sky of the moment. Where iOS paints everything in one
/// colour, a sky would be a plain block, so there is only the mountain.
struct Landscape: View {
  let scene: String
  let look: Look
  /// Where the mountain stands, as a share of the width, and how large.
  var anchor = 0.64
  var zoom = 0.86
  /// How far along the sun or the moon stands when it is high, so that it keeps
  /// clear of the date.
  var high = 0.62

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
    case "day": return (high, 0.3, 11)
    case "golden": return (0.90, 0.50, 13)
    case "night": return (high, 0.3, 9)
    default: return nil
    }
  }

  var body: some View {
    let colours = Landscape.colours(scene, dark: look.dark)
    Canvas { context, size in
      let w = Double(size.width)
      let h = Double(size.height)
      let shore = look.painted ? h - min(max(h * 0.12, 8), 40) : h - 4
      if look.painted {
        draw(sky: colours, in: context, size, shore)
        if let light = light { draw(light: light, colours, in: context, w, shore) }
      }

      let scale = min(w / 400, (h * 0.27 + 16.5) / 85) * zoom
      var land = context
      land.translateBy(
        x: CGFloat(anchor * w - 0.5 * 828 * scale), y: CGFloat(shore + 85 * scale * 0.06))
      land.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
      if !look.painted {
        land.fill(Scenery.skyline, with: .color(Color.white.opacity(0.24)))
        return
      }
      for (index, paths) in Scenery.massifs.enumerated() {
        let first = index == 0 ? 7 : index == 1 ? 14 : 21
        draw(paths, Array(colours[first..<first + 7]), haze: colours[2], in: land)
      }
      draw(ground: colours, in: context, size, shore)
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

  /// The slope one stands on, with a few trees. It ends in a straight line.
  private func draw(
    ground colours: [UInt32], in context: GraphicsContext, _ size: CGSize, _ shore: Double
  ) {
    let w = Double(size.width)
    let h = Double(size.height)
    let deep = h - shore
    context.fill(
      Path(CGRect(x: 0, y: shore, width: w, height: deep)),
      with: .linearGradient(
        Gradient(colors: [Color(argb: colours[2]), Color(argb: colours[5])]),
        startPoint: CGPoint(x: 0, y: shore), endPoint: CGPoint(x: 0, y: h)))

    // As in Ridge, where they are drawn for a slope that is 50 deep.
    let scale = max(deep / 50, 0.36)
    let row = SceneryData.row * scale
    let dark = Color(argb: colours[6])
    let light = Color.mix(colours[6], colours[2], 0.22)
    for index in 0...Int((w / row).rounded(.up)) {
      var land = context
      land.translateBy(x: CGFloat((Double(index) + 0.18) * row), y: CGFloat(h))
      land.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
      land.fill(Scenery.trees, with: .color(dark))
      land.fill(Scenery.leaves, with: .color(light))
    }
  }
}
