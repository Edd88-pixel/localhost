import SwiftUI

enum Machine: String {
  case idle = "Idle"
  case rack = "Rack"
  case ports = "Switch"
  case boxes = "Boxes"
  var width: CGFloat {
    switch self {
    case .idle: 184
    case .rack: 350
    case .ports: 362
    case .boxes: 300
    }
  }
  var order: [Int] {
    switch self {
    case .idle: []
    case .rack: Array(0..<4)
    case .ports: Array(0..<8)
    case .boxes: [0, 2, 1]
    }
  }
}

// Each SVG group has the same projected origin. Recolour paths before AppKit decodes them.
@MainActor struct Layers {
  let images: [String: NSImage]
  let size: CGSize
  static var cache = [String: Layers]()
  static func load(_ machine: Machine, dark: Bool) throws -> Layers {
    let key = machine.rawValue + String(dark)
    if let saved = cache[key] { return saved }
    guard
      let url = Bundle.module.url(
        forResource: machine.rawValue, withExtension: "svg", subdirectory: "Drawings"),
      let root = try XMLDocument(contentsOf: url).rootElement()
    else { throw CocoaError(.fileReadCorruptFile) }
    let colors =
      dark
      ? ["151515", "64dbab", "353535", "292929", "202020", "999999", "666666", "193c30"]
      : ["ffffff", "138259", "ffffff", "f4f4f4", "eaeaea", "656565", "aaaaaa", "d5f5e7"]
    let roles = ["surface", "accent", "top", "left", "right", "edge", "etch", "on"]
    let head =
      "<svg " + (root.attributes ?? []).map(\.xmlString).joined(separator: " ")
      + " xmlns=\"http://www.w3.org/2000/svg\">"
    var images = [String: NSImage]()
    for group in root.elements(forName: "g") {
      var svg = head + group.xmlString + "</svg>"
      for (role, value) in zip(roles, colors) {
        svg = svg.replacingOccurrences(of: "var(--iso-" + role + ")", with: "#" + value)
      }
      guard let id = group.attribute(forName: "id")?.stringValue,
        let image = NSImage(data: Data(svg.utf8))
      else { throw CocoaError(.fileReadCorruptFile) }
      images[id] = image
    }
    guard let base = images["base"] else { throw CocoaError(.fileReadCorruptFile) }
    let layers = Layers(images: images, size: base.size)
    cache[key] = layers
    return layers
  }
}

struct MachineView: View {
  let machine: Machine
  let count: Int
  var total: Int = 0
  var plug: Int?
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var layers: Layers?
  @State private var error: String?
  @State private var assembled = false
  var body: some View {
    GeometryReader { proxy in
      if let layers {
        let scale = min(
          machine.width / layers.size.width, proxy.size.width / layers.size.width,
          proxy.size.height / layers.size.height)
        ZStack {
          layer("base")
          ForEach(machine.order, id: \.self) { i in
            let active = assembled && i < count
            let present = machine != .boxes || i < total
            if present {
              ZStack {
                layer("off" + String(i)).opacity(active ? 0 : 1)
                layer("part" + String(i))
                  .offset(y: machine == .rack && !active && i > 0 ? -13.93 * scale : 0)
                  .opacity(active ? 1 : 0)
              }.animation(
                reduce ? nil : .easeOut(duration: 0.24).delay(active ? 0.03 * Double(i) : 0),
                value: active)
            }
          }
          if machine == .ports {
            let index = CGFloat(plug ?? 0)
            layer("plug").offset(x: index * 20.55 * scale, y: index * 11.86 * scale)
              .opacity(plug == nil ? 0 : 1)
              .animation(reduce ? nil : .easeOut(duration: 0.24), value: plug)
          }
        }.frame(width: layers.size.width * scale, height: layers.size.height * scale)
          .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
      } else if let error {
        Text(error).foregroundStyle(Ink.muted)
      }
    }
    .task(id: scheme) {
      do {
        layers = try Layers.load(machine, dark: scheme == .dark)
        error = nil
      } catch {
        self.error = error.localizedDescription
        return
      }
      if !reduce { do { try await Task.sleep(for: .milliseconds(16)) } catch { return } }
      assembled = true
    }.accessibilityHidden(true)
  }
  @ViewBuilder func layer(_ id: String) -> some View {
    if let image = layers?.images[id] { Image(nsImage: image).resizable().interpolation(.high) }
  }
}
