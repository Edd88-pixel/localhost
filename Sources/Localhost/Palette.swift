import SwiftUI

struct Palette: View {
  @Environment(Workspace.self) private var m
  @State private var search = ""
  @State private var position = 0
  @FocusState private var focused: Bool

  struct Action: Identifiable {
    let id: String
    let title: String
    let icon: String
    var detail: String = ""
    let perform: () -> Void
  }

  static func actions(in model: Workspace, matching search: String) -> [Action] {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    if query.isEmpty {
      let active = Set(model.active.map { $0.project.id })
      let recent = model.projects.sorted { a, b in
        if active.contains(a.id) != active.contains(b.id) { return active.contains(a.id) }
        return a.modified > b.modified
      }
      if recent.isEmpty {
        return [
          Action(id: "add", title: "Ajouter un dossier", icon: "folder.badge.plus") { model.add() }
        ]
      }
      return recent.prefix(5).map { p in
        Action(
          id: p.id.path, title: p.name, icon: "folder",
          detail: active.contains(p.id) ? "En cours" : p.stack
        ) { model.selected = p }
      }
    }
    var list = Page.allCases.map { page in
      Action(id: page.rawValue, title: page.rawValue, icon: page.symbol) { model.show(page) }
    }
    for p in model.projects {
      list.append(
        Action(id: "show" + p.id.path, title: "Afficher " + p.name, icon: "folder") {
          model.selected = p
        })
      list.append(
        Action(
          id: "code" + p.id.path, title: "VS Code — " + p.name,
          icon: "chevron.left.forwardslash.chevron.right"
        ) { model.code(p) })
      if let s = model.session(p), s.active {
        if !s.stopping {
          list.append(
            Action(id: "stop" + p.id.path, title: "Arrêter " + p.name, icon: "stop") {
              model.stop(s)
            })
        }
      } else if let script = p.scripts.first {
        list.append(
          Action(id: "run" + p.id.path, title: "Démarrer " + p.name, icon: "play") {
            model.pending = Session(p, script)
          })
      }
    }
    let words = query.split(whereSeparator: { $0.isWhitespace })
    return list.filter { action in
      words.allSatisfy { action.title.localizedStandardContains(String($0)) }
    }
  }

  func choose(_ action: Action) {
    m.palette = false
    action.perform()
  }

  var body: some View {
    let results = Self.actions(in: m, matching: search)
    VStack(spacing: 6) {
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
        TextField("Projet ou commande", text: $search).focused($focused).textFieldStyle(.plain)
          .font(.title3)
          .onChange(of: search) { position = 0 }
          .onSubmit { if results.indices.contains(position) { choose(results[position]) } }
          .onKeyPress(.downArrow) {
            position = min(max(0, results.count - 1), position + 1)
            return .handled
          }
          .onKeyPress(.upArrow) {
            position = max(0, position - 1)
            return .handled
          }
        Button {
          m.palette = false
        } label: {
          Image(systemName: "xmark").frame(width: 24, height: 24).foregroundStyle(Ink.muted)
        }.buttonStyle(.plain).accessibilityLabel("Fermer").keyboardShortcut(.cancelAction)
      }.padding(.horizontal, 10).frame(height: 40)
      if results.isEmpty {
        Text("Aucun résultat").foregroundStyle(Ink.muted).frame(height: 44)
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 0) {
              ForEach(Array(results.enumerated()), id: \.element.id) { i, action in
                Button {
                  choose(action)
                } label: {
                  HStack(spacing: 10) {
                    Image(systemName: action.icon).frame(width: 18)
                    Text(action.title).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 6)
                    if !action.detail.isEmpty {
                      Text(action.detail).font(.caption).foregroundStyle(Ink.muted)
                    }
                  }.padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
                    .background(
                      i == position ? Ink.selected : Color.clear,
                      in: RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain).accessibilityAddTraits(i == position ? .isSelected : [])
                  .help(action.title)
              }
            }
          }.frame(height: CGFloat(min(results.count, 6)) * 36)
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: position) {
              if results.indices.contains(position) { proxy.scrollTo(results[position].id) }
            }
            .onChange(of: search) {
              if let first = results.first { proxy.scrollTo(first.id, anchor: .top) }
            }
        }
      }
    }.padding(10).frame(width: 490).onAppear { focused = true }
  }
}
