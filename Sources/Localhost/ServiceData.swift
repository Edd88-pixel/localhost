import Foundation

struct LocalCommandError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

enum LocalCommand {
  static func output(_ executable: String, _ arguments: [String]) throws -> String {
    let task = Process()
    let pipe = Pipe()
    task.executableURL = URL(fileURLWithPath: executable)
    task.arguments = arguments
    task.standardOutput = pipe
    task.standardError = pipe
    task.standardInput = FileHandle.nullDevice
    try task.run()
    let timeout = DispatchWorkItem { if task.isRunning { task.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
    defer { timeout.cancel() }
    let result = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    task.waitUntilExit()
    guard task.terminationStatus == 0 else {
      throw LocalCommandError(
        result.isEmpty
          ? "Commande interrompue (code \(task.terminationStatus))." : String(result.prefix(500)))
    }
    return result
  }
}

struct Usage: Sendable {
  var cpu = 0.0
  var kb = 0
  var percent: String {
    cpu.formatted(.number.locale(Locale(identifier: "fr_FR")).precision(.fractionLength(1))) + " %"
  }
  var memory: String {
    ByteCountFormatter.string(fromByteCount: Int64(kb) * 1024, countStyle: .memory)
      .replacingOccurrences(of: "MB", with: "Mo").replacingOccurrences(of: "GB", with: "Go")
  }
  static func + (a: Usage, b: Usage) -> Usage { Usage(cpu: a.cpu + b.cpu, kb: a.kb + b.kb) }
  static func sample() throws -> [Int32: Usage] {
    let rows = try LocalCommand.output("/bin/ps", ["-axo", "pgid=,%cpu=,rss="])
    var result = [Int32: Usage]()
    for line in rows.split(separator: "\n") {
      let fields = line.split(whereSeparator: { $0.isWhitespace })
      guard fields.count == 3, let group = Int32(fields[0]),
        let cpu = Double(fields[1].replacingOccurrences(of: ",", with: ".")),
        let kb = Int(fields[2])
      else { continue }
      result[group] = result[group, default: Usage()] + Usage(cpu: cpu, kb: kb)
    }
    guard !result.isEmpty else { throw LocalCommandError("Mesures CPU et mémoire indisponibles.") }
    return result
  }
}

extension Listener {
  func projectName(in projects: [Project]) -> String? {
    guard development else { return nil }
    var info = proc_vnodepathinfo()
    let length = Int32(MemoryLayout<proc_vnodepathinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, length) == length else { return nil }
    let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) {
      String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
    }
    return projects.filter { path == $0.id.path || path.hasPrefix($0.id.path + "/") }
      .max { $0.id.path.count < $1.id.path.count }?.name
  }
  var development: Bool {
    let name = process.lowercased()
    return [
      "node", "bun", "deno", "python", "ruby", "java", "php", "postgres", "mysqld", "redis",
      "dotnet", "com.dock", "vite", "uvicorn", "nginx", "go-build", "cargo",
    ].contains(where: name.hasPrefix)
  }
  var scope: String {
    if address.hasPrefix("127.") || address.hasPrefix("[::1]") { return "Local" }
    return "Réseau"
  }
}

enum ServiceTab: String, CaseIterable {
  case running = "En cours"
  case ports = "Ports"
  case containers = "Conteneurs"
}
