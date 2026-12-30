import Foundation
import Testing

@testable import Localhost

@Test @MainActor func trashConfirmation() throws {
  let name = UUID().uuidString
  let preferences = try #require(UserDefaults(suiteName: name))
  defer { preferences.removePersistentDomain(forName: name) }
  let fm = FileManager.default
  let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
    name, isDirectory: true)
  let folder = root.appendingPathComponent("project", isDirectory: true)
  try fm.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: root) }
  let file = folder.appendingPathComponent("index.html")
  try "intact".write(to: file, atomically: true, encoding: .utf8)
  let m = Workspace(defaults: preferences)
  let project = Inventory.inspect(folder, modified: .now)
  m.include([folder])
  m.projects = [project]
  m.requestRemoval(project)
  let request = try #require(m.removal)
  m.removal = nil
  #expect(fm.fileExists(atPath: file.path))
  let session = Session(project, "HTTP")
  m.sessions = [session]
  #expect(throws: TrashError.active) { try m.trash(request) }
  session.outcome = "Terminé"
  let other = root.appendingPathComponent("original")
  try fm.moveItem(at: folder, to: other)
  try fm.createDirectory(at: folder, withIntermediateDirectories: false)
  #expect(throws: TrashError.changed) { try m.trash(request) }
  #expect(m.projects == [project])
  let link = root.appendingPathComponent("alias")
  try fm.createSymbolicLink(at: link, withDestinationURL: folder)
  #expect(throws: TrashError.invalidFolder) {
    try ProjectTrash(Inventory.inspect(link, modified: .now))
  }
  try fm.removeItem(at: folder)
  try fm.moveItem(at: other, to: folder)
  let trashed = try #require(try request.move())
  #expect(!fm.fileExists(atPath: folder.path))
  try fm.moveItem(at: trashed, to: folder)
  #expect(try String(contentsOf: file, encoding: .utf8) == "intact")
}
