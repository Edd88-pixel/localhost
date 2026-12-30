import SwiftUI

@MainActor @Observable final class Session: Identifiable {
  let project: Project
  let script: String
  let task = Process()
  var log = ""
  var outcome: String?
  private(set) var started = Date()
  var stopping = false
  var active: Bool { outcome == nil }
  private(set) var record: SessionRecord?
  var group: Int32 { record?.identity.pid ?? task.processIdentifier }
  var restored: Bool { record != nil && task.processIdentifier == 0 }
  convenience init(_ project: Project, record: SessionRecord, store: SessionStore) {
    self.init(project, record.script)
    self.record = record
    started = Date(timeIntervalSince1970: Double(record.identity.birth) / 1_000_000)
    assignedPort = record.assignedPort
    task.arguments = record.arguments
    if let id = record.logID {
      followOutput(id, in: store)
    } else {
      append("Session reprise. Journal antérieur indisponible.\n")
    }
  }

  func reconcile() {
    guard restored, active, let record, ServiceIdentity(group) != record.identity else { return }
    outcome = stopping ? "Arrêté" : "Terminé"
  }
  var status: String { outcome ?? (stopping ? "Arrêt en cours" : "En cours") }
  init(_ project: Project, _ script: String) {
    self.project = project
    self.script = script
  }
  private(set) var assignedPort: Int?
  func run(reserved: Set<Int> = [], store: SessionStore? = nil) throws {
    let plan = try LaunchPort.plan(for: project, script: script, reserved: reserved)
    let args = plan?.arguments ?? project.command(script)
    assignedPort = plan?.assigned
    if let plan, plan.preferred != plan.assigned {
      append("Port \(plan.preferred) occupé. Démarrage sur le port \(plan.assigned).\n")
    }
    guard !args.isEmpty else { throw CocoaError(.executableNotLoadable) }
    let logID = UUID()
    let pipe = store == nil ? Pipe() : nil
    task.currentDirectoryURL = project.id
    task.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    task.arguments = args
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = Self.paths()
    env["NO_COLOR"] = "1"
    env["PYTHONUNBUFFERED"] = "1"
    task.environment = env
    if let store {
      let output = try store.output(logID)
      task.standardOutput = output
      task.standardError = output
    } else {
      task.standardOutput = pipe
      task.standardError = pipe
    }
    task.standardInput = FileHandle.nullDevice
    task.terminationHandler = { [weak self] process in
      let code = process.terminationStatus
      Task { @MainActor in
        guard let self else { return }
        self.outcome = self.stopping ? "Arrêté" : (code == 0 ? "Terminé" : "Échec (\(code))")
      }
    }
    do { try task.run() } catch {
      try store?.removeLog(logID)
      throw error
    }
    if let store {
      (task.standardOutput as? FileHandle)?.closeFile()
      if let identity = ServiceIdentity(group) {
        record = SessionRecord(
          identity: identity, folder: project.id, script: script, arguments: args,
          assignedPort: assignedPort, logID: logID)
      } else if task.isRunning {
        append("Identité non vérifiable, reprise indisponible.\n")
      }
      followOutput(logID, in: store)
    }
    started = Date()
    guard let pipe else { return }
    pipe.fileHandleForWriting.closeFile()
    let reader = pipe.fileHandleForReading
    Task.detached { [weak self] in
      while true {
        let data = reader.availableData
        if data.isEmpty { break }
        await self?.consume(data)
      }
    }
  }
  func consume(_ data: Data) {
    append(
      String(decoding: data, as: UTF8.self).replacingOccurrences(
        of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression))
  }
  static func paths() -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser
    var paths = [".bun/bin", "Library/pnpm", ".volta/bin"].map {
      home.appendingPathComponent($0).path
    }
    let versions = home.appendingPathComponent(".nvm/versions/node")
    if FileManager.default.fileExists(atPath: versions.path) {
      do {
        if let latest = try FileManager.default.contentsOfDirectory(atPath: versions.path).filter({
          $0.hasPrefix("v")
        }).sorted(by: { $0.localizedStandardCompare($1) == .orderedDescending }).first {
          paths.append(versions.appendingPathComponent(latest + "/bin").path)
        }
      } catch { NSLog("nvm: %@", error.localizedDescription) }
    }
    return
      (paths + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"])
      .joined(separator: ":")
  }
  func append(_ text: String) { log = String((log + text).suffix(60000)) }
  func stop() throws {
    guard active, !stopping, group > 1 else { return }
    if restored {
      guard record?.identity.matches(project.id) == true else {
        throw LocalCommandError("Le processus a changé. Arrêt annulé.")
      }
    } else if !task.isRunning {
      return
    }
    guard getpgid(group) == group else {
      throw CocoaError(
        .userCancelled,
        userInfo: [NSLocalizedDescriptionKey: "Impossible d’isoler le groupe de processus."])
    }
    guard kill(-group, SIGTERM) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    stopping = true
  }
}
