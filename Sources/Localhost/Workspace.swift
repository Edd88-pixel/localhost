import SwiftUI

enum Page: String, CaseIterable {
  case home = "Accueil"
  case projects = "Projets"
  case services = "Services"
  case logs = "Journaux"
  case git = "Git"
  var symbol: String {
    switch self {
    case .home: "house"
    case .projects: "folder"
    case .services: "point.3.connected.trianglepath.dotted"
    case .logs: "terminal"
    case .git: "arrow.triangle.branch"
    }
  }
}

@MainActor @Observable final class Workspace {
  var projects = [Project]()
  var serviceTab = ServiceTab.running
  let docker = DockerStore()
  let git = GitState()
  var ports = [Listener]()
  var store: SessionStore?
  var pendingRecords = [SessionRecord]()
  var recoveryError: String?
  var reportedRecovery = false
  var sessions = [Session]()
  var page = Page.home
  var selected: Project?
  var query = ""
  var index = 0
  var busy = false
  var problem: String?
  var portError: String?
  var palette = false
  var pending: Session?
  var removal: ProjectTrash?
  private let defaults: UserDefaults
  private var extras: [String]

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    extras = defaults.stringArray(forKey: "folders") ?? []
  }

  private func saveFolders() {
    defaults.set(extras, forKey: "folders")
  }

  func include(_ urls: [URL]) {
    let paths = urls.map { $0.standardizedFileURL.path }
    extras = Array(
      Set(
        extras
          + paths.filter {
            URL(fileURLWithPath: $0).deletingLastPathComponent().path != Inventory.root.path
          }))
    saveFolders()
  }

  private func checkRemoval(_ folder: URL) throws {
    guard !busy, git.changing == nil else { throw TrashError.busy }
    guard projects.contains(where: { $0.id == folder }) else { throw TrashError.changed }
    guard
      !active.contains(where: {
        $0.project.id.resolvingSymlinksInPath().pathComponents.starts(with: folder.pathComponents)
      })
    else { throw TrashError.active }
  }

  func requestRemoval(_ project: Project) {
    do {
      try checkRemoval(project.id)
      removal = try ProjectTrash(project)
    } catch { problem = error.localizedDescription }
  }

  func trash(_ request: ProjectTrash) throws {
    let folder = request.folder
    try checkRemoval(folder)
    try request.move()
    func inside(_ url: URL) -> Bool { url.pathComponents.starts(with: folder.pathComponents) }
    extras.removeAll { inside(URL(fileURLWithPath: $0)) }
    saveFolders()
    projects.removeAll { inside($0.id) }
    sessions.removeAll { inside($0.project.id) }
    if let selected, inside(selected.id) { self.selected = nil }
  }
  var active: [Session] { sessions.filter { $0.active } }
  func show(_ page: Page) {
    self.page = page
    selected = nil
    query = ""
    index = 0
  }
  func refresh() async {
    guard !busy, git.changing == nil else { return }
    busy = true
    defer {
      busy = false
      git.revision += 1
    }
    let paths = extras
    do {
      projects = try await Task.detached { try Inventory.scan(paths) }.value
      if let selected { self.selected = projects.first { $0.id == selected.id } }
    } catch { problem = error.localizedDescription }
  }
  func refreshPage() async {
    guard page == .services, selected == nil else {
      await refresh()
      return
    }
    if serviceTab != .containers { await refreshPorts() }
    if serviceTab != .running { await docker.refresh() }
  }
  private var readingPorts = false
  func refreshPorts() async {
    guard !readingPorts else { return }
    readingPorts = true
    defer { readingPorts = false }
    do {
      ports = try await Task.detached { try Listener.read() }.value
      portError = nil
      reconcileSessions()
    } catch {
      portError = "Ports indisponibles — " + error.localizedDescription
      ports = []
    }
  }
  func monitor() async {
    while !Task.isCancelled {
      await refreshPorts()
      do { try await Task.sleep(for: .seconds(3)) } catch { return }
    }
  }
  func add() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = true
    panel.prompt = "Ajouter"
    if panel.runModal() == .OK {
      include(panel.urls)
      show(.projects)
      Task { await refresh() }
    }
  }
  func session(_ project: Project) -> Session? { sessions.first { $0.project.id == project.id } }
  func listeners(_ session: Session) -> [Listener] {
    ports.filter { $0.group == session.group && session.active }
  }
  func start(_ session: Session, openDetail: Bool = true) {
    if let recoveryError {
      problem = recoveryError
      return
    }
    if pendingRecords.contains(where: { $0.folder.path == session.project.id.path }) {
      problem = "Une session existe déjà pour ce projet. Vérifiez ses ports."
      return
    }
    guard git.changing != session.project.id, self.session(session.project)?.active != true else {
      return
    }
    do {
      // MainActor serializes allocation and insertion, even before the server starts listening.
      try session.run(reserved: Set(active.compactMap(\.assignedPort)), store: store)
      sessions.removeAll { $0.project.id == session.project.id }
      sessions.insert(session, at: 0)
      persistSessions()
      if openDetail { selected = session.project }
    } catch { problem = error.localizedDescription }
  }
  func restart(_ session: Session) async {
    guard !session.stopping, session.active else { return }
    do { try session.stop() } catch {
      problem = error.localizedDescription
      return
    }
    for _ in 0..<100 {
      session.reconcile()
      if !session.active {
        guard self.session(session.project) === session else { return }
        start(Session(session.project, session.script), openDetail: false)
        return
      }
      do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
    }
    problem = "Le service ne s’est pas arrêté dans les dix secondes. Redémarrage annulé."
  }
  func stop(_ s: Session) { do { try s.stop() } catch { problem = error.localizedDescription } }
  func code(_ project: Project) {
    guard
      let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode")
    else {
      problem = "Visual Studio Code introuvable."
      return
    }
    Task {
      do {
        try await NSWorkspace.shared.open(
          [project.id], withApplicationAt: url, configuration: .init())
      } catch { problem = error.localizedDescription }
    }
  }
  func reveal(_ p: Project) { NSWorkspace.shared.activateFileViewerSelecting([p.id]) }
}

struct Slice<T> {
  let items: [T]
  let begin: Int
  let end: Int
  let last: Int
  init(_ all: [T], _ index: Int, size: Int = 10) {
    last = max(0, (all.count - 1) / size)
    begin = min(max(0, index), last) * size
    end = min(begin + size, all.count)
    items = Array(all[begin..<end])
  }
}
