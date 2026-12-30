import Foundation

// Only a single user-owned development process may receive SIGTERM, never its group.
struct ExternalListener: Sendable {
  let item: Listener
  private let started: UInt64

  private static func identity(_ item: Listener) -> UInt64? {
    guard item.pid > 1, item.pid != getpid(), item.group > 1, getpgid(item.pid) == item.group,
      item.process.lowercased().wholeMatch(
        of:
          /(?:node|bun|deno|python|ruby|java|php|dotnet|vite|uvicorn|cargo)(?:[0-9]+(?:\.[0-9]+)*)?/
      ) != nil
    else { return nil }
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(item.pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
      info.pbi_uid == getuid(), info.pbi_ruid == getuid(), info.pbi_uid != 0,
      info.pbi_ppid != 1, info.pbi_start_tvsec > 0
    else { return nil }
    return info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
  }

  init?(_ item: Listener) {
    guard let started = Self.identity(item) else { return nil }
    self.item = item
    self.started = started
  }

  func stop() async throws {
    let current = try Listener.read()
    guard
      current.contains(where: {
        $0.id == item.id && $0.process == item.process && $0.group == item.group
      }),
      Self.identity(item) == started
    else { throw LocalCommandError("Ce processus a changé. Actualisez les ports.") }
    guard kill(item.pid, SIGTERM) == 0 else {
      throw LocalCommandError("Arrêt impossible : " + String(cString: strerror(errno)))
    }
    for _ in 0..<40 {
      try await Task.sleep(for: .milliseconds(125))
      if Self.identity(item) != started { return }
    }
    if try Listener.read().contains(where: { $0.id == item.id }) {
      throw LocalCommandError("Le processus écoute toujours sur le port \(item.port).")
    }
  }
}
