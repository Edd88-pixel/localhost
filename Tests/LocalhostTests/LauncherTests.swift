import Foundation
import Testing

@testable import Localhost

@Test @MainActor func journalAndBrowsers() throws {
  let project = Inventory.inspect(FileManager.default.temporaryDirectory, modified: .now)
  let s = Session(project, "HTTP")
  #expect(ProjectJournal.output("", filter: "") == "Aucune sortie")
  s.append(String(repeating: "0123456789\n", count: 8000))
  s.append("Dernière ligne\n")
  #expect(s.log.count == 60000)
  #expect(ProjectJournal.output(s.log, filter: "DERNIÈRE") == "Dernière ligne")
  #expect(ProjectJournal.output(s.log, filter: "absent") == "Aucun résultat")
  let url = try #require(URL(string: "http://localhost:5174"))
  let apps = LocalBrowser.installed(for: url)
  #expect(Set(apps.map(\.id)).count == apps.count)
  #expect(apps.allSatisfy { FileManager.default.fileExists(atPath: $0.app.path) })
}

@Test func externalPortStop() async throws {
  let task = Process()
  task.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
  task.arguments = ["-m", "http.server", "0", "--bind", "127.0.0.1"]
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: root, withIntermediateDirectories: false)
  defer { try? fm.removeItem(at: root) }
  task.currentDirectoryURL = root
  try task.run()
  defer { if task.isRunning { task.terminate() } }
  let pid = task.processIdentifier
  var found: Listener?
  for _ in 0..<25 {
    try await Task.sleep(for: .milliseconds(100))
    found = try Listener.read().first { $0.pid == pid }
    if found != nil { break }
  }
  let item = try #require(found)
  let target = try #require(ExternalListener(item))
  #expect(
    ExternalListener(
      Listener(pid: pid, process: "com.docker.backend", address: item.address, group: item.group))
      == nil)
  #expect(
    ExternalListener(Listener(pid: 1, process: "node", address: item.address, group: 1)) == nil)
  let stale = try #require(
    ExternalListener(
      Listener(pid: pid, process: item.process, address: "127.0.0.1:0", group: item.group)))
  await #expect(throws: LocalCommandError.self) { try await stale.stop() }
  #expect(task.isRunning)
  try await target.stop()
  #expect(try !Listener.read().contains { $0.pid == pid })
  await #expect(throws: LocalCommandError.self) { try await target.stop() }
}
