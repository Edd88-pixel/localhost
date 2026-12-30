import SwiftUI

struct ServicePicker: View {
  @Environment(Workspace.self) var m
  var body: some View {
    HStack(spacing: 2) {
      ForEach(ServiceTab.allCases, id: \.self) { tab in
        let selected = m.serviceTab == tab
        Button {
          m.serviceTab = tab
          m.index = 0
          m.query = ""
        } label: {
          Text(tab.rawValue).font(.system(size: 13, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Ink.text : Ink.muted)
            .frame(width: tab == .containers ? 114 : tab == .ports ? 76 : 96, height: 27)
            .background(
              selected ? Color.primary.opacity(0.13) : Color.clear,
              in: RoundedRectangle(cornerRadius: 7)
            ).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
      }
    }.padding(2).background(Ink.sidebar, in: RoundedRectangle(cornerRadius: 9))
  }
}

struct Services: View {
  @Environment(Workspace.self) var m
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      switch m.serviceTab {
      case .running: RunningServices()
      case .ports: PortList()
      case .containers: Containers(store: m.docker)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
      .task(id: m.serviceTab) {
        guard m.serviceTab != .running else { return }
        while !Task.isCancelled {
          await m.docker.refresh()
          do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
      }
  }
}

struct ServiceHero<Content: View>: View {
  let machine: Machine
  let count: Int
  var total: Int = 0
  var plug: Int?
  @ViewBuilder let content: () -> Content
  var body: some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 14) { content() }.frame(
        maxWidth: .infinity, alignment: .leading)
      MachineView(machine: machine, count: count, total: total, plug: plug).frame(
        maxWidth: machine.width, minHeight: 286
      ).padding(.trailing, 12)
    }.frame(height: 266)
  }
}
struct ServiceButton: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 13, weight: .medium)).padding(.horizontal, 14)
      .frame(height: 32).background(
        configuration.isPressed ? Ink.selected : Ink.hover, in: RoundedRectangle(cornerRadius: 8))
  }
}
struct ServicePages: View {
  @Binding var page: Int
  let total: Int
  let size: Int
  var body: some View {
    if total > size {
      let current = min(page, (total - 1) / size)
      HStack {
        Text("\(current*size+1)–\(min(total,(current+1)*size)) sur \(total)").foregroundStyle(
          Ink.muted)
        Spacer()
        Button("Précédent") { page = current - 1 }.disabled(current == 0)
        Button("Suivant") { page = current + 1 }.disabled((current + 1) * size >= total)
      }
    }
  }
}
