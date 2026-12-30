import Foundation
import Testing

@testable import Localhost

@Test @MainActor func localBranchesAndHistory() async throws {
  let fm = FileManager.default
  let url = fm.temporaryDirectory.appendingPathComponent(
    "Git test " + UUID().uuidString, isDirectory: true)
  try fm.createDirectory(at: url, withIntermediateDirectories: false)
  defer { try? fm.removeItem(at: url) }
  func run(_ args: [String]) throws {
    _ = try LocalCommand.output(
      "/usr/bin/git",
      [
        "-C", url.path, "-c", "user.name=Local", "-c", "user.email=test@example.invalid", "-c",
        "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false",
      ] + args)
  }
  try run(["init", "-b", "main"])
  let repo = GitRepository(folder: url)
  #expect(try repo.history(page: 0, search: "").commits.isEmpty)
  let file = url.appendingPathComponent("a")
  try "one".write(to: file, atomically: true, encoding: .utf8)
  try run(["add", "--", "a"])
  try run(["commit", "-m", "Départ"])
  try run(["branch", "feat/ports"])
  for i in 1...10 { try run(["commit", "--allow-empty", "-m", "Changement \(i)"]) }
  let model = Workspace()
  let project = Inventory.inspect(url, modified: .now)
  model.projects = [project]
  model.show(.git)
  await model.git.load(url, page: 0, search: "")
  let first = try #require(model.git.history)
  #expect(first.commits.count == 10 && first.more)
  let last = try repo.history(page: 1, search: "")
  #expect(last.commits.count == 1 && !last.more)
  #expect(Set((first.commits + last.commits).map(\.id)).count == 11)
  #expect(try repo.history(page: 0, search: "Départ").commits.count == 1)
  try "edit".write(to: file, atomically: true, encoding: .utf8)
  #expect(throws: LocalCommandError.self) { try repo.select("feat/ports", from: "main") }
  #expect(try String(contentsOf: file, encoding: .utf8) == "edit")
  try "one".write(to: file, atomically: true, encoding: .utf8)
  #expect(throws: LocalCommandError.self) { try repo.select("--discard-changes", from: "main") }
  await model.changeBranch("feat/ports", from: "main", in: project)
  #expect(model.problem == nil)
  #expect(model.projects.first?.branch == "feat/ports")
  #expect(try repo.history(page: 0, search: "").commits.count == 1)
  #expect(throws: LocalCommandError.self) { try repo.select("main", from: "main") }
}
