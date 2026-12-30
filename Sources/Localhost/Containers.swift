import SwiftUI

struct Containers: View {
  @Bindable var store: DockerStore
  @Environment(Workspace.self) var m
  @State var collapsed = Set<String>()
  var body: some View {
    @Bindable var model = m
    let groups = Dictionary(grouping: store.items, by: \.group)
    let keys = groups.keys.sorted()
    let page = Slice(keys, m.index, size: 5)
    let count = store.items.filter(\.running).count
    VStack(alignment: .leading, spacing: 16) {
      ServiceHero(machine: .boxes, count: count, total: store.items.count) {
        Text("Docker").font(.system(size: 31, weight: .semibold))
        if !store.loaded {
          ProgressView("Connexion au moteur…").controlSize(.small)
        } else if let error = store.failure {
          Label("Moteur indisponible", systemImage: "exclamationmark.triangle").foregroundStyle(
            Ink.muted)
          Text(error).lineLimit(3).help(error).textSelection(.enabled).foregroundStyle(Ink.muted)
        } else {
          HStack {
            Circle().fill(Color.serviceGreen).frame(width: 8, height: 8)
            Text("Moteur actif").fontWeight(.medium)
          }
          Text(
            "\(count) conteneur\(count==1 ? "" : "s") actif\(count==1 ? "" : "s") sur \(store.items.count)"
          ).foregroundStyle(Ink.muted)
        }
        Button("Ouvrir Docker", systemImage: "arrow.up.right.square") {
          guard
            let url = NSWorkspace.shared.urlForApplication(
              withBundleIdentifier: "com.docker.docker"), NSWorkspace.shared.open(url)
          else {
            m.problem = "Docker Desktop introuvable."
            return
          }
        }.buttonStyle(ServiceButton()).padding(.top, 5)
      }
      if store.changing { ProgressView().progressViewStyle(.linear).controlSize(.mini) }
      if store.loaded && store.failure == nil && keys.isEmpty {
        EmptyListState("Aucun conteneur", systemImage: "shippingbox")
      }
      ForEach(page.items, id: \.self) { name in
        if let rows = groups[name] {
          DockerGroup(name: name, items: rows, collapsed: $collapsed, store: store).disabled(
            store.changing)
        }
      }
      ServicePages(page: $model.index, total: keys.count, size: 5)
    }.alert(
      "Confirmer l’action Docker",
      isPresented: Binding(get: { store.pending != nil }, set: { if !$0 { store.pending = nil } }),
      presenting: store.pending
    ) { action in
      Button("Annuler", role: .cancel) {}
      Button(action.verb, role: action.start ? nil : .destructive) {
        Task { await store.perform(action) }
      }
    } message: { action in
      Text(action.verb + " — " + action.items.map(\.name).joined(separator: ", "))
    }
    .onChange(of: store.actionError, initial: true) {
      if let error = store.actionError {
        m.problem = error
        store.actionError = nil
      }
    }
  }
}

struct DockerGroup: View {
  let name: String
  let items: [Container]
  @Binding var collapsed: Set<String>
  let store: DockerStore
  @State private var index = 0
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    let open = !collapsed.contains(name)
    let running = items.filter(\.running)
    let targets = running.isEmpty ? items.filter(\.canStart) : running
    VStack(spacing: 10) {
      HStack {
        Button {
          withAnimation(reduced ? nil : .easeOut(duration: 0.2)) {
            if open { collapsed.insert(name) } else { collapsed.remove(name) }
          }
        } label: {
          HStack {
            Image(systemName: "chevron.right").font(.caption).rotationEffect(
              .degrees(open ? 90 : 0))
            Text(name).font(.system(size: 17, weight: .semibold)).lineLimit(1)
          }
        }.help(open ? "Replier " + name : "Développer " + name)
        Spacer()
        if items.first?.project.isEmpty == false && !targets.isEmpty && items.count > 1 {
          Button(running.isEmpty ? "Démarrer le groupe" : "Arrêter le groupe") {
            store.pending = ContainerAction(items: targets, start: running.isEmpty)
          }.foregroundStyle(Ink.muted)
        }
      }.buttonStyle(.plain)
      if open {
        ForEach(Slice(items, index, size: 6).items) { c in row(c).rowHighlight() }
        ServicePages(page: $index, total: items.count, size: 6)
      }
    }.padding(.bottom, 14)
  }
  func row(_ c: Container) -> some View {
    HStack(spacing: 14) {
      Image(systemName: "shippingbox").font(.system(size: 18)).foregroundStyle(Ink.muted)
      VStack(alignment: .leading, spacing: 4) {
        Text(
          c.service.isEmpty || items.filter { $0.service == c.service }.count > 1
            ? c.name : c.service
        ).font(.system(size: 15, weight: .medium))
        Text(c.image).font(.caption).foregroundStyle(Ink.muted)
      }.frame(maxWidth: .infinity, alignment: .leading).help(c.name + "\n" + c.image)
      HStack {
        if c.running {
          Circle().fill(Color.serviceGreen).frame(width: 7, height: 7)
        } else {
          Circle().stroke(Ink.muted).frame(width: 7, height: 7)
        }
        Text(c.label)
      }.frame(width: 112, alignment: .leading)
      Text(c.mappings.first ?? "—").font(.system(size: 13, design: .monospaced)).foregroundStyle(
        Ink.muted
      ).frame(maxWidth: .infinity).help(c.ports)
      Button {
        store.pending = ContainerAction(items: [c], start: c.canStart)
      } label: {
        Image(systemName: c.running ? "stop.fill" : "play.fill").frame(width: 28, height: 28)
      }.buttonStyle(.plain).disabled(!c.running && !c.canStart).help(
        (c.running ? "Arrêter " : "Démarrer ") + c.name)
      Menu {
        Text(c.name)
        if !c.ports.isEmpty { Text(c.ports) }
        Button("Copier l’identifiant") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(c.id, forType: .string)
        }
      } label: {
        Image(systemName: "ellipsis")
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Détails du conteneur")
    }.lineLimit(1).frame(height: 57).padding(.leading, 30)
  }
}
