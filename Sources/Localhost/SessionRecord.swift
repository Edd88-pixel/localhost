import Foundation

struct ServiceIdentity: Codable, Equatable, Sendable {
  let pid: Int32
  let birth: UInt64

  init?(_ pid: Int32) {
    guard pid > 1, getpgid(pid) == pid, pid != getpgrp() else { return nil }
    var info = proc_bsdinfo()
    let length = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, length) == length,
      info.pbi_uid == getuid(), info.pbi_ruid == getuid(), info.pbi_start_tvsec > 0,
      info.pbi_status != SZOMB
    else { return nil }
    self.pid = pid
    birth = info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
  }

  func matches(_ folder: URL) -> Bool {
    var info = proc_vnodepathinfo()
    let length = Int32(MemoryLayout<proc_vnodepathinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, length) == length else { return false }
    let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) {
      String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
    }
    var expected = stat()
    var actual = stat()
    return stat(folder.path, &expected) == 0 && stat(path, &actual) == 0
      && expected.st_dev == actual.st_dev && expected.st_ino == actual.st_ino
      && ServiceIdentity(pid) == self
  }
}

struct SessionRecord: Codable, Equatable, Sendable {
  let identity: ServiceIdentity
  let folder: URL
  let script: String
  let arguments: [String]
  let assignedPort: Int?
  let logID: UUID?

  func restore(in projects: [Project], listeners: [Listener]) -> Project? {
    guard identity.matches(folder),
      let project = projects.first(where: { $0.id.path == folder.path }),
      project.scripts.contains(script)
    else { return nil }
    // An unrelated listener on a reused port never confers ownership.
    if let port = assignedPort, listeners.contains(where: { $0.port == port }),
      !listeners.contains(where: { $0.port == port && $0.group == identity.pid })
    {
      return nil
    }
    return project
  }
}

struct SessionStore: Sendable {
  let directory: URL
  private var file: URL { directory.appendingPathComponent("sessions.json") }

  init(directory: URL) throws {
    self.directory = directory
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
  }

  func save(_ records: [SessionRecord]) throws {
    try JSONEncoder().encode(records).write(to: file, options: .atomic)
  }

  func load() throws -> [SessionRecord] {
    if !FileManager.default.fileExists(atPath: file.path) { return [] }
    return try JSONDecoder().decode([SessionRecord].self, from: Data(contentsOf: file))
  }

  func logURL(_ id: UUID) -> URL {
    directory.appendingPathComponent(id.uuidString + ".log")
  }
}

extension Workspace {
  func restoreSessions(from store: SessionStore) async {
    self.store = store
    do { pendingRecords = try store.load() } catch {
      recoveryError = "Récupération impossible : " + error.localizedDescription
      problem = recoveryError
    }
    await refresh()
  }

  func reconcileSessions() {
    guard let store else { return }
    let before = savedRecords
    for s in active { s.reconcile() }
    let previous = pendingRecords
    pendingRecords = []
    for record in previous {
      if ServiceIdentity(record.identity.pid) != record.identity {
        if let id = record.logID {
          do { try store.removeLog(id) } catch { problem = error.localizedDescription }
        }
      } else if let project = record.restore(in: projects, listeners: ports) {
        if session(project) == nil {
          sessions.append(Session(project, record: record, store: store))
        }
      } else {
        pendingRecords.append(record)
      }
    }
    if !pendingRecords.isEmpty && !reportedRecovery {
      reportedRecovery = true
      problem =
        "Sessions non reprises : "
        + pendingRecords.map { $0.folder.lastPathComponent }.joined(separator: ", ")
        + ". Vérifiez les dossiers et les ports."
    }
    if before != savedRecords { persistSessions() }
  }

  var savedRecords: [SessionRecord] { active.compactMap(\.record) + pendingRecords }

  func persistSessions() {
    guard let store, recoveryError == nil else { return }
    do { try store.save(savedRecords) } catch {
      problem = "Sessions non enregistrées : " + error.localizedDescription
    }
  }
}
