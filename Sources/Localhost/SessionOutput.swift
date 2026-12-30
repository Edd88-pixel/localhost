import Foundation

extension SessionStore {
  func removeLog(_ id: UUID) throws {
    let url = logURL(id)
    if FileManager.default.fileExists(atPath: url.path) {
      try FileManager.default.removeItem(at: url)
    }
  }

  // An append-only descriptor keeps the child's output usable across an app crash.
  func output(_ id: UUID) throws -> FileHandle {
    let fd = open(logURL(id).path, O_CREAT | O_EXCL | O_WRONLY | O_APPEND | O_CLOEXEC, 0o600)
    guard fd >= 0 else { throw LocalCommandError(String(cString: strerror(errno))) }
    return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
  }
}

extension Session {
  func followOutput(_ id: UUID, in store: SessionStore) {
    Task.detached { [weak self] in
      do {
        let fd = open(store.logURL(id).path, O_RDWR | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw LocalCommandError(String(cString: strerror(errno))) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var offset: UInt64 = 0
        while let session = self {
          let running = await session.active
          let end = try file.seekToEnd()
          if end > offset {
            let start = max(offset, end - min(end, 240_000))
            try file.seek(toOffset: start)
            if let data = try file.read(upToCount: Int(end - start)) {
              offset = start + UInt64(data.count)
              await session.consume(data)
            }
          }
          if offset >= 2_000_000 {
            try file.truncate(atOffset: 0)
            offset = 0
          }
          if !running { break }
          try await Task.sleep(for: .milliseconds(150))
        }
        try file.close()
        try store.removeLog(id)
      } catch {
        await self?.append("\nJournal indisponible : " + error.localizedDescription + "\n")
      }
    }
  }
}
