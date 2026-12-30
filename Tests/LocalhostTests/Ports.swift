import Foundation
import Testing

@testable import Localhost

@Test func portOptions() throws {
  let vite = try #require(
    try LaunchPort.plan(
      "vite --port 4321 --strictPort", runner: "npm", script: "dev", reserved: [4321, 4322]))
  #expect(vite.assigned > 4322)
  #expect(vite.arguments == ["npm", "run", "dev", "--", "--port", String(vite.assigned)])
  let next = try #require(
    try LaunchPort.plan("next dev --turbopack", runner: "pnpm", script: "dev", reserved: [3000]))
  #expect(next.assigned != 3000)
  #expect(next.arguments == ["pnpm", "run", "dev", "--port", String(next.assigned)])
  #expect(
    try LaunchPort.plan("vite && echo done", runner: "npm", script: "dev", reserved: [5173]) == nil)
  #expect(
    try LaunchPort.plan("pnpm --parallel dev", runner: "pnpm", script: "dev", reserved: [5173])
      == nil)
  #expect(throws: PortError.self) {
    try LaunchPort.plan(
      "vite preview", runner: "npm", script: "preview", reserved: Set(4173..<4273))
  }
}

@Test @MainActor func simultaneousServers() async throws {
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: root, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: root) }
  let model = Workspace()
  defer { for s in model.active { try? s.stop() } }
  func launch(_ name: String, port: Int) throws -> Session {
    let folder = root.appendingPathComponent(name, isDirectory: true)
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    try name.write(
      to: folder.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
    let manifest = ["scripts": ["dev": "python3 -m http.server \(port) --bind 127.0.0.1"]]
    try JSONEncoder().encode(manifest).write(to: folder.appendingPathComponent("package.json"))
    let session = Session(Inventory.inspect(folder, modified: .now), "dev")
    model.start(session)
    return session
  }
  func verify(_ s: Session) async throws {
    let port = try #require(s.assignedPort)
    for _ in 0..<45 {
      try await Task.sleep(for: .milliseconds(120))
      let ports = try Listener.read()
      if let url = ports.first(where: { $0.group == s.group && $0.port == port })?.localURL {
        let (body, _) = try await URLSession.shared.data(from: url)
        #expect(String(decoding: body, as: UTF8.self) == s.project.name)
        return
      }
      if !s.active { break }
    }
    Issue.record("Serveur inaccessible : \(s.log)")
  }
  let first = try launch("one", port: 18371)
  let second = try launch("two", port: 18371)
  #expect(first.assignedPort != second.assignedPort)
  #expect(second.log.contains("18371"))
  try await verify(first)
  try await verify(second)
  let used = try #require(first.assignedPort)
  let external = try #require(
    try LaunchPort.plan("vite --port \(used)", runner: "npm", script: "dev", reserved: []))
  #expect(external.assigned != used)
  model.selected = nil
  await model.restart(first)
  let restarted = try #require(model.session(first.project))
  #expect(restarted !== first)
  #expect(model.selected == nil)
  try await verify(restarted)
  try restarted.stop()
  try await verify(second)
  try second.stop()
  for _ in 0..<30 where !model.active.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
  #expect(model.active.isEmpty)
  #expect(try !Listener.read().contains { $0.group == first.group || $0.group == second.group })
}
