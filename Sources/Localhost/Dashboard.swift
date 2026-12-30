import SwiftUI

struct Dashboard: View {
  @Environment(Workspace.self) var m
  var body: some View {
    @Bindable var model = m
    if m.page == .home {
      home
    } else if m.page == .services {
      Services()
    } else if m.page == .git {
      GitPage()
    } else {
      HStack {
        Text(m.page.rawValue).font(.system(size: 25, weight: .semibold))
        Spacer()
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
          TextField("Rechercher", text: $model.query).textFieldStyle(.plain)
          if !m.query.isEmpty {
            Button {
              m.query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }.buttonStyle(.plain).help("Effacer")
          }
        }.padding(9).frame(width: 220).background(
          Ink.sidebar, in: RoundedRectangle(cornerRadius: 9)
        )
        .onChange(of: m.query) { m.index = 0 }
      }
      switch m.page {
      case .logs:
        if !m.sessions.isEmpty { logs }
      default:
        let projects = m.projects.filter {
          matches($0.name + " " + ($0.branch ?? "") + " " + $0.stack)
        }
        paged(projects) { p in ProjectRow(p: p) }
      }
    }
  }
  func matches(_ value: String) -> Bool {
    m.query.isEmpty || value.localizedCaseInsensitiveContains(m.query)
  }
  @ViewBuilder var home: some View {
    HStack {
      Text("Sur ce Mac").font(.system(size: 26, weight: .semibold))
      Spacer()

    }
    if !m.active.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Text("Services en cours").font(.headline).padding(.bottom, 10)
        ForEach(m.active.prefix(3)) { s in ProjectRow(p: s.project) }
      }
    }
    let recent = m.projects.filter { m.session($0)?.active != true }.sorted {
      $0.modified > $1.modified
    }.prefix(7)
    if !recent.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Text("Dossiers récemment modifiés").font(.headline).foregroundStyle(Ink.muted).padding(
          .bottom, 10)
        ForEach(recent) { p in ProjectRow(p: p) }
      }
    } else if m.projects.isEmpty && !m.busy {
      EmptyListState("Ajoutez un dossier", systemImage: "folder.badge.plus")
    }
  }
  var logs: some View {
    paged(m.sessions.filter { matches($0.project.name) }) { s in
      Button {
        m.selected = s.project
      } label: {
        VStack(alignment: .leading, spacing: 7) {
          HStack {
            Text(s.project.name).bold()
            Spacer()
            Status(s: s)
          }
          Text(s.log.split(separator: "\n").last.map(String.init) ?? "Aucune sortie").font(
            .system(.caption, design: .monospaced)
          ).foregroundStyle(Ink.muted).lineLimit(1)
        }.padding(.vertical, 12).contentShape(Rectangle())
      }.buttonStyle(.plain).rowHighlight()
    }
  }
  @ViewBuilder func paged<T: Identifiable, V: View>(
    _ all: [T], @ViewBuilder row: @escaping (T) -> V
  ) -> some View {
    let slice = Slice(all, m.index)
    if all.isEmpty && !m.busy {
      EmptyListState("Aucun résultat", systemImage: m.page.symbol)
    }
    VStack(spacing: 0) { ForEach(slice.items, content: row) }
    if slice.last > 0 {
      HStack {
        Text("\(slice.begin+1)–\(slice.end) sur \(all.count)").foregroundStyle(Ink.muted)
          .monospacedDigit()
        Spacer()
        Button("Précédent") { m.index = max(0, min(m.index, slice.last) - 1) }.disabled(
          slice.begin == 0)
        Button("Suivant") { m.index += 1 }.disabled(slice.end == all.count)
      }
    }
  }
}

struct EmptyListState: View {
  let title: LocalizedStringKey
  let systemImage: String

  init(_ title: LocalizedStringKey, systemImage: String) {
    self.title = title
    self.systemImage = systemImage
  }

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: systemImage).font(.system(size: 28)).accessibilityHidden(true)
      Text(title).font(.system(size: 15, weight: .medium)).multilineTextAlignment(.center)
    }
    .foregroundStyle(Ink.muted)
    .frame(maxWidth: .infinity, minHeight: 144)
  }
}
