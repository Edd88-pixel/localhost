import SwiftUI

@main struct LocalhostApp: App {
  @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
  private var model: Workspace { lifecycle.model }
  var body: some Scene {
    Window("Localhost", id: "main") {
      Shell().environment(model)
        .background(MainWindowHook(lifecycle: lifecycle))
    }.defaultSize(width: 1070, height: 720).windowStyle(.hiddenTitleBar)
      .commands {
        CommandMenu("Projets") {
          Button("Commandes…") { model.palette = true }.keyboardShortcut("k")
          Button("Ajouter un dossier…") { model.add() }.keyboardShortcut("o")
          Button("Actualiser") { Task { await model.refreshPage() } }.keyboardShortcut("r")
        }
      }
    MenuBarExtra("Localhost", systemImage: "terminal") {
      Tray(lifecycle: lifecycle).environment(model)
    }
  }
}

struct Tray: View {
  @Environment(Workspace.self) var model
  let lifecycle: AppLifecycle
  func open() {
    lifecycle.activateMain()
  }
  var body: some View {
    Button("Ouvrir Localhost") { open() }
    Divider()
    if model.active.isEmpty { Text("Aucun service lancé") }
    ForEach(model.active) { s in
      Menu(s.project.name) {
        Button("Afficher le journal") {
          model.selected = s.project
          open()
        }
        Button("Arrêter") { model.stop(s) }.disabled(s.stopping)
      }
    }
    Divider()
    Button("Quitter Localhost") { NSApp.terminate(nil) }
  }
}
