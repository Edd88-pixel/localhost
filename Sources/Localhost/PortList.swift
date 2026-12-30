import SwiftUI

struct PortList: View {
  @Environment(Workspace.self) var m
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var lastStopped: Session?
  @State private var devOnly = true
  @State private var alternative: String?
  private func session(_ item: Listener) -> Session? { m.active.first { $0.group == item.group } }
  private func application(_ item: Listener) -> String {
    if let s = session(item) { return s.project.name }
    if item.process.lowercased().contains("dock"),
      let c = m.docker.items.first(where: {
        $0.mappings.contains(where: { $0.hasPrefix(String(item.port) + " →") })
      })
    {
      return c.service.isEmpty ? c.name : c.service
    }
    return item.projectName(in: m.projects) ?? item.process
  }
  private var selected: Int? { Int(m.query).flatMap { (1...65535).contains($0) ? $0 : nil } }
  var body: some View {
    @Bindable var model = m
    let matching = m.ports.filter { $0.port == selected }
    let list = m.ports.filter {
      !devOnly || $0.development || session($0) != nil || $0.port == selected
    }
    let page = Slice(list, m.index, size: 8)
    let plug = page.items.firstIndex { $0.port == selected }
    VStack(alignment: .leading, spacing: 16) {
      ServiceHero(machine: .ports, count: page.items.count, plug: plug) {
        Text("Vérifier un port").font(.system(size: 29, weight: .semibold))
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
          TextField("Numéro de port", text: $model.query).textFieldStyle(.plain).font(
            .system(size: 15, design: .monospaced))
          if !m.query.isEmpty {
            Button {
              m.query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }.buttonStyle(.plain).help("Effacer")
          }
        }.padding(.horizontal, 13).frame(maxWidth: 310, minHeight: 40).background(
          Ink.sidebar, in: RoundedRectangle(cornerRadius: 10))
        if !m.query.isEmpty && m.portError == nil {
          if selected == nil {
            Text("Saisissez un port de 1 à 65535.").foregroundStyle(Ink.muted)
          } else {
            if let item = matching.first {
              Text("Utilisé par " + application(item)).font(.system(size: 15, weight: .medium))
                .lineLimit(1)
            }
            if let alternative {
              HStack {
                if Int(alternative) != nil {
                  Text("Prochain port libre").foregroundStyle(Ink.muted)
                }
                Text(alternative).foregroundStyle(
                  Int(alternative) != nil ? Color.serviceGreen : Ink.muted)
                if let n = Int(alternative) {
                  CopyValue(value: String(n), title: "Copier le port")
                }
              }
            }
          }
        }
      }
      HStack {
        Text("Ports en écoute").font(.system(size: 18, weight: .semibold))
        Spacer()
        Menu {
          Picker("Filtre", selection: $devOnly) {
            Text("Développement").tag(true)
            Text("Tous les ports").tag(false)
          }.labelsHidden().pickerStyle(.inline)
        } label: {
          HStack(spacing: 12) {
            Text(devOnly ? "Développement" : "Tous les ports")
            Image(systemName: "chevron.down").font(.caption)
          }
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().onChange(of: devOnly) {
          m.index = (list.firstIndex { $0.port == selected } ?? 0) / 8
        }
      }
      if list.isEmpty {
        EmptyListState("Aucun port en écoute", systemImage: "cable.connector")
      } else {
        VStack(spacing: 0) {
          portRow(nil)
          ForEach(page.items) { item in portRow(item).rowHighlight() }
        }
        ServicePages(page: $model.index, total: list.count, size: 8)
      }
      if let stopped = lastStopped, !stopped.active, m.session(stopped.project) === stopped {
        HStack {
          Text(stopped.project.name).lineLimit(1)
          Text("Arrêté").foregroundStyle(Ink.muted)
          Spacer()
          Button("Relancer", systemImage: "play") {
            m.pending = Session(stopped.project, stopped.script)
          }
          .buttonStyle(.plain)
        }.transition(.opacity)
      }
    }.animation(reduced ? nil : .easeOut(duration: 0.16), value: page.items.map(\.id))
      .onChange(of: m.query) {
        m.index = (list.firstIndex { $0.port == selected } ?? 0) / 8
      }.task(id: [m.query] + m.ports.map(\.id)) {
        alternative = nil
        guard let n = selected else { return }
        do {
          let candidate = try LaunchPort.available(
            near: n, reserved: Set(m.ports.map(\.port) + m.active.compactMap(\.assignedPort)))
          alternative = candidate == n ? "Port disponible" : String(candidate)
        } catch { alternative = error.localizedDescription }
      }
  }
  func portRow(_ item: Listener?) -> some View {
    let chosen = item != nil && item?.port == selected
    return GeometryReader { proxy in
      let extra = max(0, proxy.size.width - 540)
      HStack(spacing: 14) {
        Group {
          if let item {
            Button(String(item.port)) { m.query = String(item.port) }.buttonStyle(.plain)
              .accessibilityLabel("Vérifier le port " + String(item.port))
          } else {
            Text("Port")
          }
        }.fontDesign(item == nil ? .default : .monospaced)
          .foregroundStyle(chosen ? Color.serviceGreen : item == nil ? Ink.muted : Ink.text).frame(
            width: 70 + extra * 0.26, alignment: .leading)
        Text(item.map(application) ?? "Application").fontWeight(.medium).frame(
          maxWidth: .infinity, alignment: .leading)
        Text(item?.process ?? "Processus").foregroundStyle(Ink.muted).frame(
          maxWidth: .infinity, alignment: .leading)
        Text(item.map { String($0.pid) } ?? "PID").monospacedDigit().foregroundStyle(Ink.muted)
          .frame(
            width: 66, alignment: .trailing
          ).padding(.trailing, extra * 0.29)
        if let item {
          PortActions(item: item, session: session(item), lastStopped: $lastStopped)
        } else {
          Spacer().frame(width: 34)
        }
      }.font(.system(size: item == nil ? 12 : 14)).foregroundStyle(
        item == nil ? Ink.muted : Ink.text
      )
      .lineLimit(1).frame(maxHeight: .infinity)
    }
    .frame(height: item == nil ? 32 : 57).background(
      RoundedRectangle(cornerRadius: 10).fill(chosen ? Ink.sidebar : Color.clear).padding(
        .horizontal, -10
      ).padding(.vertical, 3)
    )
  }
}
