import SwiftUI

@MainActor @Observable final class GitState {
  var repository: URL?
  var revision = 0
  var changing: URL?
  var loading = false
  var history: History?
  var failure: String?
  private var request = 0
  func load(_ url: URL, page: Int, search: String) async {
    request += 1
    let token = request
    loading = true
    defer { if request == token { loading = false } }
    if repository != url {
      history = nil
      repository = url
    }
    failure = nil
    do {
      if !search.isEmpty { try await Task.sleep(for: .milliseconds(180)) }
      let value = try await Task.detached {
        try GitRepository(folder: url).history(page: page, search: search)
      }.value
      guard request == token else { return }
      history = value
    } catch is CancellationError { return } catch {
      guard request == token else { return }
      history = nil
      failure = error.localizedDescription
    }
  }
}

extension Workspace {
  func changeBranch(_ name: String, from current: String, in project: Project) async {
    guard !busy, git.changing == nil, name != current else { return }
    guard session(project)?.active != true else {
      problem = "Arrêtez le service de ce projet avant de changer de branche."
      return
    }
    git.changing = project.id
    defer {
      git.changing = nil
      git.revision += 1
    }
    do {
      try await Task.detached {
        try GitRepository(folder: project.id).select(name, from: current)
      }.value
      if page == .git && git.repository == project.id {
        index = 0
        query = ""
      }
    } catch { problem = error.localizedDescription }
    let updated = Inventory.inspect(project.id, modified: project.modified)
    if let i = projects.firstIndex(where: { $0.id == project.id }) { projects[i] = updated }
    if selected?.id == project.id { selected = updated }
  }
}
