import SwiftUI

enum GridSize {
  static let pad: CGFloat = 8, icon: CGFloat = 16, gap: CGFloat = 8, row: CGFloat = 32,
    radius: CGFloat = 6
  static let band = row + 2 * pad, inset = (row - icon) / 2, section = row / 2
}

struct Shell: View {
  @Environment(Workspace.self) var m
  @Environment(\.accessibilityReduceMotion) var reduced
  @AppStorage("appearance") private var appearance = Appearance.system
  @State var compact = false
  @State var hover: Page?
  typealias G = GridSize
  var body: some View {
    @Bindable var model = m
    let services = m.page == .services && m.selected == nil
    HStack(spacing: 0) {
      sidebar
      VStack(spacing: 0) {
        header
        ZStack(alignment: .top) {
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              if let error = m.portError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
              }
              if let p = m.selected { Detail(project: p).id(p.id) } else { Dashboard() }
            }.frame(maxWidth: 960, alignment: .leading).padding(.horizontal, services ? 48 : 32)
              .padding(.top, services ? 0 : 22).padding(.bottom, 22).frame(maxWidth: .infinity)
          }.id(m.selected?.id.path ?? m.page.rawValue)
            .overlay {
              if services && m.serviceTab == .running && m.active.isEmpty {
                VStack(spacing: 22) {
                  MachineView(machine: .idle, count: 0).frame(width: 184, height: 177)
                  Text("Aucun service en cours").font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Ink.muted)
                }.allowsHitTesting(false)
              } else if m.page == .logs && m.selected == nil && m.sessions.isEmpty && !m.busy {
                ContentUnavailableView(
                  m.query.isEmpty ? "Aucun service lancé" : "Aucun résultat",
                  systemImage: Page.logs.symbol
                ).allowsHitTesting(false)
              }
            }
          if m.busy || m.git.changing != nil || (m.page == .git && m.git.loading) {
            ProgressView().progressViewStyle(.linear).controlSize(.mini)
          }
        }
      }.background(Ink.canvas)
    }.frame(minWidth: 850, minHeight: 570)
      .foregroundStyle(Ink.text)
      .sheet(isPresented: $model.palette) {
        Palette().foregroundStyle(Ink.text).presentationBackground(Ink.menu)
      }
      .preferredColorScheme(appearance.scheme)
      .alert(
        "Opération impossible",
        isPresented: Binding(get: { m.problem != nil }, set: { if !$0 { m.problem = nil } })
      ) {
        Button("Fermer") { m.problem = nil }
      } message: {
        Text(m.problem ?? "")
      }
      .alert(
        "Placer ce projet dans la Corbeille ?",
        isPresented: Binding(get: { m.removal != nil }, set: { if !$0 { m.removal = nil } }),
        presenting: m.removal
      ) { project in
        Button("Annuler", role: .cancel) {}
        Button("Placer dans la Corbeille", role: .destructive) {
          do { try m.trash(project) } catch { m.problem = error.localizedDescription }
        }
      } message: { project in
        Text(
          project.folder.path
            + "\n\nLe dossier entier, y compris les fichiers cachés et les modifications locales, sera déplacé dans la Corbeille du Mac."
        )
      }
      .alert(
        "Démarrer le service ?",
        isPresented: Binding(get: { m.pending != nil }, set: { if !$0 { m.pending = nil } }),
        presenting: m.pending
      ) { s in
        Button("Annuler", role: .cancel) {}
        Button("Démarrer") { m.start(s) }
      } message: { s in
        Text(
          s.project.id.path + "\n" + s.project.command(s.script).joined(separator: " ") + "\n\n"
            + (s.project.stack == "HTML"
              ? "Le dossier et ses liens seront servis sur la boucle locale."
              : "Exécutez uniquement des scripts de confiance. Ils auront vos droits sur ce Mac."))
      }
  }
  private var sidebar: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        Button {
          withAnimation(reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.2)) {
            compact.toggle()
          }
        } label: {
          Image(systemName: "sidebar.left").frame(width: G.row, height: G.row)
        }.help("Basculer la barre latérale")
      }
      .frame(height: G.band).opacity(compact ? 0 : 1).disabled(compact)
      menuRow(nil, "Commandes", "magnifyingglass") { m.palette = true }
      Spacer().frame(height: G.section)
      ForEach(Page.allCases, id: \.self) { page in
        if page == .services { Spacer().frame(height: G.section) }
        menuRow(page, page.rawValue, page.symbol) { m.show(page) }
      }
      Spacer()
      if compact {
        menuRow(nil, "Développer", "sidebar.left") {
          withAnimation(reduced ? nil : .easeOut(duration: 0.2)) { compact = false }
        }
      }
      menuRow(nil, "Ajouter un dossier", "folder.badge.plus") { m.add() }.frame(height: G.band)
    }.padding(.horizontal, G.pad).frame(width: compact ? G.band : 212)
      .background(Ink.sidebar).buttonStyle(.plain)
  }
  func menuRow(_ page: Page?, _ title: String, _ icon: String, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      HStack(spacing: G.gap) {
        Image(systemName: icon).font(.system(size: 14)).frame(width: G.icon)
        if !compact {
          Text(title).lineLimit(1)
          Spacer(minLength: 0)
          if title == "Commandes" { Text("⌘K").font(.caption).foregroundStyle(Ink.muted) }
        }
      }.padding(.horizontal, G.inset).frame(maxWidth: .infinity, alignment: .leading).frame(
        height: G.row
      )
      .background(
        page == m.page ? Ink.selected : page != nil && hover == page ? Ink.hover : Color.clear,
        in: RoundedRectangle(cornerRadius: G.radius)
      ).contentShape(Rectangle())
    }.accessibilityLabel(title).help(title).onHover { inside in
      withAnimation(reduced ? nil : .easeOut(duration: 0.12)) { hover = inside ? page : nil }
    }
  }
  var header: some View {
    HStack(spacing: 12) {
      if let p = m.selected {
        Button {
          m.selected = nil
        } label: {
          HStack(spacing: 12) {
            Image(systemName: "chevron.left").frame(width: 28, height: 28)
            Text(m.page.rawValue).foregroundStyle(Ink.muted)
          }.frame(minHeight: 30).contentShape(Rectangle())
        }.buttonStyle(.plain).rowHighlight().fixedSize()
          .accessibilityLabel("Retour à " + m.page.rawValue)
          .help("Retour à " + m.page.rawValue).keyboardShortcut("[")
        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
          .accessibilityHidden(true)
        Text(p.name).lineLimit(1).truncationMode(.middle).help(p.id.path)
      } else {
        Text(m.page.rawValue).foregroundStyle(Ink.muted)
      }
      Spacer()
      AppearanceMenu(selection: $appearance)
      Button {
        Task { await m.refreshPage() }
      } label: {
        Image(systemName: "arrow.clockwise").frame(width: 28, height: 28)
      }.help("Actualiser").disabled(m.busy || m.git.changing != nil)
    }.buttonStyle(.plain).padding(.horizontal, 32).frame(height: G.band)
      .overlay { if m.page == .services && m.selected == nil { ServicePicker() } }
  }
}
