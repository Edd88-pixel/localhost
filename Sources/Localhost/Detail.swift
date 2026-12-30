import SwiftUI

struct Detail: View {
  @Environment(Workspace.self) var m
  let project: Project
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    HStack(spacing: 14) {
      Mark(p: project, large: true)
      VStack(alignment: .leading, spacing: 6) {
        Text(project.name).font(.title.bold()).lineLimit(1)
        HStack {
          Text(project.stack)
          if let branch = project.branch { BranchPicker(project: project, current: branch) }
        }.foregroundStyle(Ink.muted).lineLimit(1)
      }
      Spacer()
      HStack(spacing: 16) {
        Button("Finder", systemImage: "folder") { m.reveal(project) }.help(project.id.path)
        Button("VS Code", systemImage: "chevron.left.forwardslash.chevron.right") {
          m.code(project)
        }
      }.buttonStyle(.plain).fixedSize()
      RunButton(p: project, full: true).controlSize(.large).buttonStyle(.bordered)
    }
    if let issue = project.issue {
      Label(issue, systemImage: "exclamationmark.triangle").textSelection(.enabled)
    }
    if let s = m.session(project) {
      let endpoint = m.listeners(s).first.flatMap { URL(string: "http://localhost:\($0.port)") }
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 7) {
            Circle().fill(s.active && !s.stopping ? Color.serviceGreen : Ink.muted).frame(
              width: 8, height: 8)
            Text(s.status)
          }
          if let url = endpoint {
            HStack(spacing: 12) {
              Text(url.absoluteString.dropFirst("http://".count)).font(
                .system(size: 22, weight: .medium, design: .monospaced)
              ).textSelection(.enabled)
              CopyValue(value: url.absoluteString, title: "Copier l’adresse")
            }
          }
        }
        Spacer()
        if let endpoint {
          BrowserLauncher(url: endpoint).disabled(s.stopping).transition(
            .opacity.combined(with: .offset(y: reduced ? 0 : 4)))
        }
      }.padding(.vertical, 12).animation(reduced ? nil : .easeOut(duration: 0.15), value: endpoint)
      ProjectJournal(session: s).id(s.id)
    } else {
      VStack(alignment: .leading, spacing: 14) {
        Text("Commandes de démarrage").font(.headline)
        if project.scripts.isEmpty {
          EmptyListState("Aucune commande détectée", systemImage: "terminal")
        }
        ForEach(project.scripts, id: \.self) { script in
          HStack {
            Text(project.command(script).joined(separator: " ")).fontDesign(.monospaced)
              .textSelection(.enabled)
            Spacer()
            if script != project.scripts.first {
              Button("Lancer") { m.pending = Session(project, script) }
            }
          }.frame(minHeight: 32)
        }
      }
    }
  }
}
