import SwiftUI

struct RunningServices: View {
  @Environment(Workspace.self) var m
  @State private var stats = [Int32: Usage]()
  @State private var error: String?
  @State private var search = false
  @State private var stopping = [Session]()
  @FocusState private var focus: Bool
  var body: some View {
    @Bindable var model = m
    let active = m.active
    let shown = active.filter {
      m.query.isEmpty || $0.project.name.localizedCaseInsensitiveContains(m.query)
    }
    let page = Slice(shown, m.index, size: 6)
    VStack(alignment: .leading, spacing: 16) {
      if !active.isEmpty {
        ServiceHero(machine: .rack, count: active.count) {
          Text(
            active.count == 1 ? "1 service en cours" : "\(active.count) services en cours"
          ).font(.system(size: 30, weight: .semibold))
          let values = active.compactMap { stats[$0.group] }
          let sum = values.reduce(Usage(), +)
          Text(
            error
              ?? (values.count == active.count
                ? "\(sum.percent) de CPU et \(sum.memory) de mémoire" : "Mesure en cours…")
          ).font(.system(size: 15)).foregroundStyle(Ink.muted)
          Button("Tout arrêter", systemImage: "stop.fill") { stopping = active }.buttonStyle(
            ServiceButton()
          ).padding(.top, 6)
        }
        HStack {
          Text("Applications").font(.system(size: 18, weight: .semibold))
          Spacer()
          if search || !m.query.isEmpty {
            TextField("Rechercher", text: $model.query).focused($focus).frame(width: 165).onChange(
              of: m.query
            ) { m.index = 0 }
          }
          Button {
            search = !search && m.query.isEmpty
            m.query = ""
            focus = search
          } label: {
            Image(systemName: search || !m.query.isEmpty ? "xmark" : "magnifyingglass").frame(
              width: 28, height: 28)
          }.buttonStyle(.plain).help("Rechercher un service")
        }
        if shown.isEmpty {
          EmptyListState("Aucun résultat", systemImage: "magnifyingglass")
        } else {
          VStack(spacing: 0) {
            RunningRow(session: nil, usage: nil)
            ForEach(page.items) { s in RunningRow(session: s, usage: stats[s.group]).rowHighlight()
            }
          }
          ServicePages(page: $model.index, total: shown.count, size: 6)
        }
      }
    }.task(id: active.map(\.group)) {
      guard !active.isEmpty else { return }
      while !Task.isCancelled {
        do {
          let sample = try await Task.detached { try Usage.sample() }.value
          guard !Task.isCancelled else { return }
          stats = sample
          error = nil
        } catch {
          stats = [:]
          self.error = error.localizedDescription
        }
        do { try await Task.sleep(for: .seconds(3)) } catch { return }
      }
    }.alert(
      "Arrêter les services de Localhost ?",
      isPresented: Binding(get: { !stopping.isEmpty }, set: { if !$0 { stopping = [] } }),
      presenting: stopping
    ) { list in
      Button("Annuler", role: .cancel) {}
      Button("Tout arrêter", role: .destructive) {
        for s in list where s.active && !s.stopping { m.stop(s) }
      }
    } message: { list in
      Text(list.map { $0.project.name }.joined(separator: ", "))
    }
  }
}

struct RunningRow: View {
  @Environment(Workspace.self) var m
  let session: Session?
  let usage: Usage?
  var body: some View {
    GeometryReader { proxy in
      let extra = max(0, proxy.size.width - 570)
      HStack(spacing: 10) {
        if let s = session {
          Button {
            m.selected = s.project
          } label: {
            HStack(spacing: 12) {
              Mark(p: s.project)
              VStack(alignment: .leading, spacing: 4) {
                Text(s.project.name).font(.system(size: 15, weight: .medium))
                Text(s.stopping ? s.status : s.project.stack).font(.caption).foregroundStyle(
                  Ink.muted)
              }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
          }.help(s.project.name)
        } else {
          Text("Projet").frame(maxWidth: .infinity, alignment: .leading)
        }
        Text(session.map { s in m.listeners(s).first.map { String($0.port) } ?? "—" } ?? "Port")
          .fontDesign(session == nil ? .default : .monospaced).frame(
            width: 50 + extra * 0.12, alignment: .leading)
        Text(session == nil ? "CPU" : usage?.percent ?? "—").frame(width: 65, alignment: .trailing)
        Text(session == nil ? "Mémoire" : usage?.memory ?? "—").frame(
          width: 88 + extra * 0.10, alignment: .trailing)
        Group {
          if let s = session {
            TimelineView(.periodic(from: .now, by: 10)) { context in
              Text(
                Duration.seconds(max(0, context.date.timeIntervalSince(s.started))).formatted(
                  .units(
                    allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2)
                ))
            }
          } else {
            Text("Durée")
          }
        }.foregroundStyle(Ink.muted).frame(width: 88, alignment: .trailing)
        HStack(spacing: 9) {
          if let s = session {
            Button {
              Task { await m.restart(s) }
            } label: {
              Image(systemName: "arrow.clockwise").frame(width: 28, height: 28)
            }.help("Redémarrer " + s.project.name).disabled(s.stopping)
            Button {
              m.stop(s)
            } label: {
              Image(systemName: "stop.fill").font(.caption).frame(width: 28, height: 28)
            }.help("Arrêter " + s.project.name).disabled(s.stopping)
            Menu {
              if let url = m.listeners(s).first?.localURL {
                Link("Ouvrir dans le navigateur", destination: url)
              }
              Button("Afficher dans le Finder") { m.reveal(s.project) }
              Button("Ouvrir dans VS Code") { m.code(s.project) }
            } label: {
              Image(systemName: "ellipsis").frame(width: 28, height: 28)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(
              "Actions du service")
          }
        }.frame(width: 112 + extra * 0.16, alignment: .trailing)
      }.buttonStyle(.plain).lineLimit(1).monospacedDigit().font(
        .system(size: session == nil ? 12 : 14)
      ).foregroundStyle(session == nil ? Ink.muted : Ink.text).frame(maxHeight: .infinity)
    }.frame(height: session == nil ? 32 : 78)
  }
}
