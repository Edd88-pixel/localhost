import SwiftUI

private struct RowHighlight: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var hover = false
  func body(content: Content) -> some View {
    content.background(
      RoundedRectangle(cornerRadius: 10).fill(hover ? Ink.hover : Color.clear)
        .padding(.horizontal, -8).animation(reduced ? nil : .easeOut(duration: 0.12), value: hover)
    ).onHover { hover = $0 }
  }
}
extension View {
  func rowHighlight() -> some View { modifier(RowHighlight()) }
}

struct CopyValue: View {
  @Environment(Workspace.self) private var m
  let value: String
  let title: String
  var label: String?
  @State private var copied = false
  var body: some View {
    Button {
      NSPasteboard.general.clearContents()
      guard NSPasteboard.general.setString(value, forType: .string) else {
        m.problem = "Copie impossible."
        return
      }
      copied = true
    } label: {
      if let label, !copied {
        Text(label).fontDesign(.monospaced)
      } else {
        Image(systemName: copied ? "checkmark" : "doc.on.doc")
      }
    }.buttonStyle(.plain).help(title).accessibilityLabel(copied ? "Copié" : title)
      .onChange(of: value) { copied = false }
      .task(id: copied) {
        guard copied else { return }
        do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
        copied = false
      }
  }
}
