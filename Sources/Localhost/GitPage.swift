import SwiftUI

struct GitPage: View {
  @Environment(Workspace.self) private var m
  @State private var choosing = false
  @State private var searching = false
  @FocusState private var focus: Bool

  private struct Request: Equatable {
    let id: URL
    let revision: Int
    let page: Int
    let search: String
  }

  var body: some View {
    let repos = m.projects.filter { $0.branch != nil }.sorted { $0.modified > $1.modified }
    if let repo = repos.first(where: { $0.id == m.git.repository }) ?? repos.first {
      let key = Request(id: repo.id, revision: m.git.revision, page: m.index, search: m.query)
      let history = m.git.history.flatMap { m.git.repository == repo.id ? $0 : nil }
      VStack(alignment: .leading, spacing: 26) {
        HStack(spacing: 16) {
          VStack(alignment: .leading, spacing: 10) {
            Button {
              choosing = true
            } label: {
              HStack {
                Text(repo.name).font(.system(size: 26, weight: .semibold)).lineLimit(1)
                  .truncationMode(.middle)
                Image(systemName: "chevron.down").foregroundStyle(Ink.muted)
              }
            }.buttonStyle(.plain).help(repo.id.path).popover(isPresented: $choosing) {
              GitChoices(
                values: repos.map(\.id.path), current: repo.id.path,
                placeholder: "Rechercher un dépôt", symbol: "folder"
              ) { path in
                choosing = false
                guard let next = repos.first(where: { $0.id.path == path }), next.id != repo.id
                else { return }
                m.git.history = nil
                m.git.repository = next.id
                m.query = ""
                m.index = 0
              }.frame(width: 335).presentationBackground(Ink.menu)
            }
            HStack(spacing: 18) {
              if let head = history?.head ?? repo.branch {
                BranchPicker(project: repo, current: head).font(.system(size: 14, weight: .medium))
              }
              if let history {
                Text(history.sync).font(.callout).foregroundStyle(Ink.muted).lineLimit(2)
                  .help("Comparaison avec la dernière référence locale connue")
              }
            }
          }
          Spacer(minLength: 0)
          Button("Ouvrir dans VS Code", systemImage: "chevron.left.forwardslash.chevron.right") {
            m.code(repo)
          }
          .buttonStyle(ServiceButton()).fixedSize()
        }.padding(.vertical, 24)
        historyHeader
        if let error = m.git.failure {
          Label(error, systemImage: "exclamationmark.triangle").textSelection(.enabled)
        } else if let history {
          timeline(history)
        }
      }.task(id: key) { await m.git.load(key.id, page: key.page, search: key.search) }
    } else if !m.busy {
      EmptyListState("Aucun dépôt Git", systemImage: "arrow.triangle.branch")
    }
  }

  var historyHeader: some View {
    @Bindable var model = m
    return HStack {
      Text("Historique").font(.system(size: 18, weight: .semibold))
      Spacer()
      if searching || !m.query.isEmpty {
        TextField("Message de commit", text: $model.query).focused($focus).frame(width: 190)
          .onChange(of: m.query) { m.index = 0 }
      }
      Button {
        searching = !searching && m.query.isEmpty
        m.query = ""
        focus = searching
      } label: {
        Image(systemName: searching || !m.query.isEmpty ? "xmark" : "magnifyingglass").frame(
          width: 28, height: 28)
      }.buttonStyle(.plain).accessibilityLabel(
        searching ? "Fermer la recherche" : "Rechercher un commit")
    }
  }

  @ViewBuilder func timeline(_ history: History) -> some View {
    let rows = history.commits
    if rows.isEmpty && history.sync != "Aucun commit" {
      EmptyListState("Aucun résultat", systemImage: "magnifyingglass")
    }
    VStack(spacing: 0) {
      ForEach(rows) { c in
        HStack(spacing: 16) {
          ZStack {
            Rectangle().fill(Ink.muted.opacity(0.35)).frame(width: 1)
              .padding(.top, c.id == rows.first?.id ? 27 : 0)
              .padding(.bottom, c.id == rows.last?.id ? 27 : 0)
            Circle().fill(Ink.canvas).stroke(Ink.muted, lineWidth: 1).frame(width: 8, height: 8)
          }.frame(width: 14)
          Text(c.subject).lineLimit(1).help(c.subject).frame(
            maxWidth: .infinity, alignment: .leading)
          CopyValue(value: c.id, title: "Copier " + c.id, label: String(c.id.prefix(8)))
            .font(.caption).frame(width: 78, height: 28).foregroundStyle(Ink.muted)
          Text(
            c.date, format: .relative(presentation: .numeric).locale(Locale(identifier: "fr_FR"))
          )
          .font(.callout).foregroundStyle(Ink.muted).frame(width: 128, alignment: .trailing)
          .help(c.date.formatted())
        }.frame(height: 54).rowHighlight()
      }
    }
    if m.index > 0 || history.more {
      HStack {
        let start = m.index * History.size
        if !rows.isEmpty { Text("\(start+1)–\(start+rows.count)").foregroundStyle(Ink.muted) }
        Spacer()
        Button("Précédent") { m.index -= 1 }.disabled(m.index == 0)
        Button("Suivant") { m.index += 1 }.disabled(!history.more)
      }.disabled(m.git.loading)
    }
  }
}
