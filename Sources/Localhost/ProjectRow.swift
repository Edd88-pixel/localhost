import SwiftUI

struct Mark: View {
  let p: Project
  var large = false
  var color: Color {
    switch p.stack {
    case "Swift", "HTML": .orange
    case "React", "Python": .blue
    case "Vite": .purple
    case "Node.js", "Vue": .green
    case "Next.js": .primary
    default: .indigo
    }
  }
  var body: some View {
    Image(
      systemName: p.stack == "Swift"
        ? "swift"
        : p.stack == "Dossier"
          ? "folder" : p.stack == "HTML" ? "globe" : "chevron.left.forwardslash.chevron.right"
    )
    .font(.system(size: large ? 22 : 15, weight: .medium)).foregroundStyle(color)
    .frame(width: large ? 48 : 34, height: large ? 48 : 34)
    .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: large ? 13 : 9))
    .accessibilityHidden(true)
  }
}

struct RunButton: View {
  @Environment(Workspace.self) var m
  let p: Project
  var full = false
  var body: some View {
    if let s = m.session(p), s.active {
      Button {
        m.stop(s)
      } label: {
        label("Arrêter", "stop.fill")
      }.disabled(s.stopping).help("Arrêter " + p.name)
    } else if let script = p.scripts.first {
      Button {
        m.pending = Session(p, script)
      } label: {
        label("Démarrer", "play.fill")
      }.help("Démarrer " + p.name)
    }
  }
  @ViewBuilder func label(_ title: String, _ icon: String) -> some View {
    if full {
      Label(title, systemImage: icon)
    } else {
      Image(systemName: icon).font(.system(size: 11)).frame(width: 28, height: 28).contentShape(
        Rectangle()
      ).accessibilityLabel(title + " " + p.name)
    }
  }
}

struct ProjectRow: View {
  @Environment(Workspace.self) var m
  let p: Project
  var body: some View {
    HStack(spacing: 8) {
      Button {
        m.selected = p
      } label: {
        HStack(spacing: 12) {
          Mark(p: p)
          VStack(alignment: .leading, spacing: 3) {
            Text(p.name).font(.system(size: 14, weight: .medium))
            Text(p.stack).font(.system(size: 12)).foregroundStyle(Ink.muted)
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.lineLimit(1).frame(height: 60).contentShape(Rectangle())
      }.help(p.id.path)
      Group {
        if let branch = p.branch {
          BranchPicker(project: p, current: branch)
        } else {
          Text("—").accessibilityLabel("Sans branche Git")
        }
      }.font(.system(size: 12)).foregroundStyle(Ink.muted).frame(width: 164, alignment: .leading)
      Group {
        if let s = m.session(p) {
          Status(s: s)
        } else if p.issue != nil {
          Label("À vérifier", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        } else if let script = p.scripts.first {
          Text(p.stack == "HTML" ? "HTTP" : (p.runner ?? "") + " run " + script).fontDesign(
            .monospaced)
        } else {
          Text("—").accessibilityLabel("Sans commande")
        }
      }.font(.system(size: 12)).foregroundStyle(Ink.muted).frame(
        width: 116, alignment: .leading)
      Color.clear.frame(width: 28, height: 28).overlay { RunButton(p: p) }
      Menu {
        Button("Ouvrir dans VS Code") { m.code(p) }
        Button("Afficher dans le Finder") { m.reveal(p) }
        ForEach(p.scripts.dropFirst(), id: \.self) { script in
          Button("Lancer " + script) { m.pending = Session(p, script) }.disabled(
            m.session(p)?.active == true)
        }
        Divider()
        Button("Placer dans la Corbeille…", role: .destructive) { m.requestRemoval(p) }
      } label: {
        Image(systemName: "ellipsis").frame(width: 28, height: 28)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Actions du projet")
    }.buttonStyle(.plain).lineLimit(1).rowHighlight()
  }
}
struct Status: View {
  @Environment(Workspace.self) var m
  let s: Session
  var body: some View {
    HStack(spacing: 6) {
      if s.active { Circle().fill(s.stopping ? Color.orange : .green).frame(width: 7, height: 7) }
      Text(s.status)
      if let port = m.listeners(s).first?.port { Text(":\(String(port))").monospacedDigit() }
    }
  }
}
