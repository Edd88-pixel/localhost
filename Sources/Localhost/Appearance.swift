import SwiftUI

enum Appearance: String, CaseIterable {
  case system, light, dark

  var title: String {
    switch self {
    case .system: "Système"
    case .light: "Clair"
    case .dark: "Sombre"
    }
  }

  var scheme: ColorScheme? {
    switch self {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }

  var icon: String {
    switch self {
    case .system: "circle.lefthalf.filled"
    case .light: "sun.max"
    case .dark: "moon"
    }
  }
}

struct AppearanceMenu: View {
  @Binding var selection: Appearance

  var body: some View {
    Menu {
      Picker("Apparence", selection: $selection) {
        ForEach(Appearance.allCases, id: \.self) { mode in
          Label(mode.title, systemImage: mode.icon).tag(mode)
        }
      }.pickerStyle(.inline)
    } label: {
      Image(systemName: selection.icon).frame(width: 28, height: 28)
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    .accessibilityLabel("Apparence").accessibilityValue(selection.title)
    .help("Apparence — " + selection.title)
  }
}

enum Ink {
  static let canvas = pair(0xFFFFFF, 0x151515)
  static let sidebar = pair(0xF7F7F7, 0x212121)
  static let inset = pair(0xFAFAFA, 0x191919)
  static let hover = pair(0xF2F2F2, 0x292929)
  static let selected = pair(0xECECEC, 0x303030)
  static let menu = pair(0xFFFFFF, 0x272727)
  static let text = pair(0x1A1C1F, 0xECECEC)
  static let muted = pair(0x666666, 0xB5B5B5)
  static let action = pair(0x171717, 0xF2F2F2)

  static func pair(_ light: Int, _ dark: Int) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        return NSColor(
          srgbRed: CGFloat(rgb >> 16) / 255,
          green: CGFloat((rgb >> 8) & 255) / 255,
          blue: CGFloat(rgb & 255) / 255, alpha: 1)
      })
  }
}
extension Color { static let serviceGreen = Ink.pair(0x138259, 0x64DBAB) }
