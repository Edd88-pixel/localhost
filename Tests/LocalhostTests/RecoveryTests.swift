import Foundation
import Testing

@testable import Localhost

@Test func exclusiveInstance() throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let store = try SessionStore(directory: root)
  do {
    let owner = try #require(try InstanceLock(in: root))
    let second = try withExtendedLifetime(owner) { try InstanceLock(in: root) }
    #expect(second == nil)
  }
  #expect(try InstanceLock(in: root) != nil)
  #expect(try store.load().isEmpty)
  try Data("invalid".utf8).write(to: root.appendingPathComponent("sessions.json"))
  #expect(throws: DecodingError.self) { try store.load() }
}

@Test @MainActor func recoverService() async throws {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString, isDirectory: true)
  defer { try? FileManager.default.removeItem(at: root) }
  let store = try SessionStore(directory: root.appendingPathComponent("state"))
  let folder = root.appendingPathComponent("server", isDirectory: true)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try "recovered".write(
    to: folder.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
  let project = Inventory.inspect(folder, modified: .now)
  let session = Session(project, "HTTP")
  let model = Workspace()
  model.store = store
  model.start(session)
  defer { if session.task.isRunning { session.task.terminate() } }
  let record = try #require(try store.load().first)
  var endpoint: Listener?
  for _ in 0..<25 {
    try await Task.sleep(for: .milliseconds(100))
    endpoint = try Listener.read().first { $0.group == session.group }
    if endpoint != nil { break }
  }
  let item = try #require(endpoint)
  #expect(record.restore(in: [project], listeners: [item]) == project)
  #expect(record.restore(in: [], listeners: [item]) == nil)
  #expect(!record.identity.matches(root))
  let wrongPort = SessionRecord(
    identity: record.identity, folder: folder, script: "HTTP", arguments: [],
    assignedPort: item.port, logID: nil)
  let foreign = Listener(pid: 1, process: "other", address: item.address, group: 1)
  #expect(wrongPort.restore(in: [project], listeners: [foreign]) == nil)
  let restored = Session(project, record: record, store: store)
  #expect(restored.restored && restored.group == session.group)
  let url = try #require(item.localURL)
  let (data, _) = try await URLSession.shared.data(from: url)
  #expect(String(decoding: data, as: UTF8.self) == "recovered")
  for _ in 0..<20 where !restored.log.contains("GET") {
    try await Task.sleep(for: .milliseconds(100))
  }
  #expect(restored.log.contains("GET"))
  try restored.stop()
  for _ in 0..<30 where restored.active {
    try await Task.sleep(for: .milliseconds(100))
    restored.reconcile()
  }
  #expect(!restored.active)
  #expect(record.restore(in: [project], listeners: [item]) == nil)
}
