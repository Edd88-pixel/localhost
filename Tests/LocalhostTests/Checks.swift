import Foundation
import Testing

@testable import Localhost

@Test func pagination() {
  for count in [1, 10, 50] {
    let items = Array(0..<count)
    let last = Slice(items, 0).last
    #expect((0...last).flatMap { Slice(items, $0).items } == items)
    #expect(Slice(items, 100).end == count)
  }
}
@Test func inventory() throws {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString, isDirectory: true)
  try FileManager.default.createDirectory(
    at: dir.appendingPathComponent(".git"), withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  try "ref: refs/heads/feature/test\n".write(
    to: dir.appendingPathComponent(".git/HEAD"), atomically: true, encoding: .utf8)
  try #"{"scripts":{"dev":"vite"},"dependencies":{"vite":"1"}}"#.write(
    to: dir.appendingPathComponent("package.json"), atomically: true, encoding: .utf8)
  try Data().write(to: dir.appendingPathComponent("pnpm-lock.yaml"))
  let p = Inventory.inspect(dir, modified: .now)
  #expect(p.branch == "feature/test")
  #expect(p.command("dev") == ["pnpm", "run", "dev"])
  #expect(p.command("build").isEmpty)
  try Data().write(to: dir.appendingPathComponent("yarn.lock"))
  #expect(Inventory.inspect(dir, modified: .now).issue != nil)
}
@Test @MainActor func server() async throws {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString, isDirectory: true)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  try "Localhost OK".write(
    to: dir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
  let s = Session(Inventory.inspect(dir, modified: .now), "HTTP")
  try s.run()
  defer { if s.task.isRunning { s.task.terminate() } }
  var port: Int?
  for _ in 0..<25 {
    try await Task.sleep(for: .milliseconds(150))
    port = try Listener.read().first { $0.group == s.group }?.port
    if port != nil { break }
  }
  let found = try #require(port)
  let url = try #require(URL(string: "http://127.0.0.1:\(found)"))
  let (data, _) = try await URLSession.shared.data(from: url)
  #expect(String(decoding: data, as: UTF8.self) == "Localhost OK")
  try await Task.sleep(for: .milliseconds(100))
  #expect(s.log.contains("GET"))
  try s.stop()
  try await Task.sleep(for: .milliseconds(500))
  #expect(!s.active)
  #expect(try !Listener.read().contains { $0.group == s.group })
}
