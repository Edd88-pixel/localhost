import SwiftUI

struct BranchPicker: View {
  @Environment(Workspace.self) private var m
  @Environment(\.accessibilityReduceMotion) private var reduced
  let project: Project
  let current: String
  @State private var open = false
  @State private var choices = [String]()
  @State private var failure: String?
  @State private var loading = true
  var body: some View {
    Button {
      choices = []
      loading = true
      failure = nil
      open = true
    } label: {
      HStack(spacing: 6) {
        Image(systemName: "arrow.triangle.branch")
        Text(current).lineLimit(1).truncationMode(.middle).contentTransition(.opacity)
          .animation(reduced ? nil : .easeOut(duration: 0.16), value: current)
        Image(systemName: "chevron.down").font(.caption2).rotationEffect(.degrees(open ? 180 : 0))
          .animation(reduced ? nil : .easeOut(duration: 0.15), value: open)
      }.frame(minHeight: 28).contentShape(Rectangle())
        .background(
          RoundedRectangle(cornerRadius: 6).fill(open ? Ink.selected : Color.clear).padding(
            .horizontal, -5))
    }.buttonStyle(.plain).help(current).accessibilityLabel("Branche de " + project.name)
      .accessibilityValue(current)
      .disabled(m.git.changing != nil || m.busy)
      .popover(isPresented: $open, arrowEdge: .bottom) {
        VStack(spacing: 0) {
          if loading {
            ProgressView().controlSize(.small).padding()
          } else if let failure {
            Text(failure).padding().textSelection(.enabled)
          } else if choices.isEmpty {
            Text("Aucune branche locale").padding()
          } else {
            GitChoices(
              values: choices, current: current, placeholder: "Rechercher une branche",
              symbol: "arrow.triangle.branch"
            ) { value in
              open = false
              Task { await m.changeBranch(value, from: current, in: project) }
            }
          }
        }.frame(width: 274).presentationBackground(Ink.menu).task {
          do {
            let names = try await Task.detached { try GitRepository(folder: project.id).branches() }
              .value
            choices = names.filter { $0 == current } + names.filter { $0 != current }
          } catch { failure = error.localizedDescription }
          loading = false
        }
      }
  }
}

struct GitChoices: View {
  let values: [String]
  let current: String
  let placeholder: String
  let symbol: String
  let select: (String) -> Void
  @State private var query = ""
  @State private var position = 0
  @State private var shown = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  @FocusState private var focus: Bool
  var body: some View {
    let results = values.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
    let slice = Slice(results, position / 8, size: 8)
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
        TextField(placeholder, text: $query).textFieldStyle(.plain).focused($focus)
          .onChange(of: query) { position = 0 }
          .onSubmit { if results.indices.contains(position) { select(results[position]) } }
          .onKeyPress(.downArrow) {
            position = min(max(0, results.count - 1), position + 1)
            return .handled
          }
          .onKeyPress(.upArrow) {
            position = max(0, position - 1)
            return .handled
          }
      }.padding(10)
      if results.isEmpty { Text("Aucun résultat").foregroundStyle(Ink.muted).padding() }
      ForEach(slice.items.indices, id: \.self) { i in
        let item = slice.items[i]
        Button {
          select(item)
        } label: {
          HStack {
            Image(systemName: symbol).foregroundStyle(Ink.muted)
            Text(symbol == "folder" ? (item as NSString).lastPathComponent : item).lineLimit(1)
              .truncationMode(.middle)
            Spacer(minLength: 4)
            if item == current { Image(systemName: "checkmark") }
          }.padding(.horizontal, 10).frame(height: 33).contentShape(Rectangle())
            .background(
              position == i + slice.begin ? Ink.selected : Color.clear,
              in: RoundedRectangle(cornerRadius: 7)
            )
            .animation(reduced ? nil : .easeOut(duration: 0.12), value: position)
        }.buttonStyle(.plain).help(item).accessibilityAddTraits(item == current ? .isSelected : [])
          .onHover { if $0 { position = slice.begin + i } }
      }
      if slice.last > 0 {
        HStack {
          Text("\(slice.begin+1)–\(slice.end) sur \(results.count)").foregroundStyle(Ink.muted)
          Spacer()
          Button("Précédent", systemImage: "chevron.left") { position = slice.begin - 8 }.disabled(
            slice.begin == 0)
          Button("Suivant", systemImage: "chevron.right") { position = slice.end }.disabled(
            slice.last * 8 == slice.begin)
        }.labelStyle(.iconOnly).padding(8)
      }
    }.font(.system(size: 13)).padding(6).opacity(shown ? 1 : 0).offset(y: shown || reduced ? 0 : -4)
      .onAppear {
        focus = true
        withAnimation(reduced ? nil : .easeOut(duration: 0.15)) { shown = true }
      }
  }
}
