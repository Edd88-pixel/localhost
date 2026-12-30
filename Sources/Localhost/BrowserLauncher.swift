import SwiftUI

struct LocalBrowser: Identifiable {
  let id: String
  let app: URL
  let name: String
  let icon: NSImage

  @MainActor static func installed(for url: URL) -> [LocalBrowser] {
    let workspace = NSWorkspace.shared
    let preferred = workspace.urlForApplication(toOpen: url)
    var seen = Set<String>()
    return workspace.urlsForApplications(toOpen: url).compactMap { app -> LocalBrowser? in
      guard let id = Bundle(url: app)?.bundleIdentifier, seen.insert(id).inserted else {
        return nil
      }
      let icon = workspace.icon(forFile: app.path)
      icon.size = NSSize(width: 20, height: 20)
      return LocalBrowser(
        id: id, app: app,
        name: id == "com.brave.Browser" ? "Brave" : app.deletingPathExtension().lastPathComponent,
        icon: icon)
    }.sorted { a, b in
      if a.app == preferred || b.app == preferred {
        return a.app == preferred && b.app != preferred
      }
      return a.name.localizedStandardCompare(b.name) == .orderedAscending
    }
  }
}

struct BrowserLauncher: View {
  @Environment(Workspace.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduced
  @AppStorage("projectBrowser") private var preferred = ""
  @State private var browsers = [LocalBrowser]()
  @State private var opening = false
  let url: URL

  var body: some View {
    Group {
      if let current = browsers.first(where: { $0.id == preferred }) ?? browsers.first {
        HStack(spacing: 0) {
          Button {
            launch(current)
          } label: {
            HStack(spacing: 7) {
              Image(nsImage: current.icon).resizable().frame(width: 20, height: 20)
              Text("Ouvrir avec " + current.name).fontWeight(.medium).lineLimit(1)
            }.padding(.horizontal, 12).frame(height: 36).contentShape(Rectangle())
          }.buttonStyle(.plain)
          Rectangle().fill(Ink.canvas.opacity(0.2)).frame(width: 1, height: 20)
          Menu {
            Picker(
              "Navigateur",
              selection: Binding(
                get: { current.id },
                set: { id in
                  if let browser = browsers.first(where: { $0.id == id }) { launch(browser) }
                })
            ) {
              ForEach(browsers) { browser in
                Label {
                  Text(browser.name)
                } icon: {
                  Image(nsImage: browser.icon)
                }.tag(browser.id)
              }
            }.labelsHidden().pickerStyle(.inline)
          } label: {
            Text(" ").frame(width: 34, height: 36)
          }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 34, height: 36)
            .overlay {
              Image(systemName: "chevron.down").font(.caption).foregroundStyle(Ink.canvas)
                .allowsHitTesting(false)
            }
            .accessibilityLabel("Choisir un navigateur").help("Choisir un navigateur")
        }.foregroundStyle(Ink.canvas).background(Ink.action, in: RoundedRectangle(cornerRadius: 8))
          .disabled(opening).animation(reduced ? nil : .easeOut(duration: 0.16), value: current.id)
      } else {
        Text("Aucun navigateur disponible").foregroundStyle(Ink.muted)
      }
    }.onAppear { browsers = LocalBrowser.installed(for: url) }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in
        browsers = LocalBrowser.installed(for: url)
      }
  }

  private func launch(_ browser: LocalBrowser) {
    opening = true
    Task {
      defer { opening = false }
      do {
        try await NSWorkspace.shared.open(
          [url], withApplicationAt: browser.app, configuration: .init())
        preferred = browser.id
      } catch {
        model.problem = error.localizedDescription
        browsers = LocalBrowser.installed(for: url)
      }
    }
  }
}
