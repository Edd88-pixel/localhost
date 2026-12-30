import SwiftUI

struct PortActions: View {
  @Environment(Workspace.self) private var model
  let item: Listener
  let session: Session?
  @Binding var lastStopped: Session?
  @State private var confirmation: ExternalListener?
  @State private var stopping = false

  var body: some View {
    Menu {
      Button("Copier l’adresse", systemImage: "doc.on.doc") {
        NSPasteboard.general.clearContents()
        if !NSPasteboard.general.setString(item.address, forType: .string) {
          model.problem = "Copie impossible."
        }
      }
      if let session {
        Button("Redémarrer", systemImage: "arrow.clockwise") {
          Task { await model.restart(session) }
        }
        Divider()
        Button("Arrêter le service", systemImage: "stop", role: .destructive) {
          model.stop(session)
          if session.stopping { lastStopped = session }
        }
      } else if let target = ExternalListener(item) {
        Divider()
        Button("Arrêter le service…", systemImage: "stop", role: .destructive) {
          confirmation = target
        }
      }
    } label: {
      if stopping || session?.stopping == true {
        ProgressView().controlSize(.small)
      } else {
        Image(systemName: "ellipsis").frame(height: 28)
      }
    }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 34)
      .disabled(stopping || session?.stopping == true)
      .help(item.address + " — " + item.scope)
      .accessibilityLabel("Actions du port " + String(item.port))
      .alert(
        "Arrêter ce processus externe ?",
        isPresented: Binding(
          get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }
        ), presenting: confirmation
      ) { target in
        Button("Annuler", role: .cancel) {}
        Button("Arrêter", role: .destructive) {
          stopping = true
          Task {
            defer { stopping = false }
            do {
              try await Task.detached { try await target.stop() }.value
              await model.refreshPorts()
            } catch { model.problem = error.localizedDescription }
          }
        }
      } message: { target in
        Text(
          "\(target.item.process) (PID \(String(target.item.pid))) utilise le port \(String(target.item.port)). L’arrêt concerne tous ses ports. Localhost ne pourra pas le relancer."
        )
      }
  }
}
