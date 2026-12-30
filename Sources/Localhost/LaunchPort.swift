import Foundation

struct LaunchPort {
  let preferred: Int
  let assigned: Int
  let arguments: [String]

  static func plan(for project: Project, script: String, reserved: Set<Int>) throws -> LaunchPort? {
    guard let runner = project.runner else { return nil }
    let data = try Data(contentsOf: project.id.appendingPathComponent("package.json"))
    let scripts = try JSONDecoder().decode(Manifest.self, from: data).scripts
    guard let command = scripts[script] else { throw CocoaError(.fileReadCorruptFile) }
    return try plan(
      command, runner: runner, script: script, reserved: reserved,
      hasHooks: scripts["pre" + script] != nil || scripts["post" + script] != nil)
  }

  private struct Manifest: Decodable { let scripts: [String: String] }

  static func plan(
    _ command: String, runner: String, script: String, reserved: Set<Int>,
    hasHooks: Bool = false
  ) throws -> LaunchPort? {
    // Never append options to a pipeline, a compound command or a shell expansion.
    guard command.range(of: #"^[a-zA-Z0-9_.:= /-]+$"#, options: .regularExpression) != nil else {
      return nil
    }
    let tokens = command.split(separator: " ").map(String.init)
    let base = [runner, "run", script]
    let python =
      tokens.starts(with: ["python3", "-m", "http.server"]) && tokens.count == 6
      && tokens.suffix(2) == ["--bind", "127.0.0.1"]
    let next = tokens.starts(with: ["next", "dev"]) || tokens.starts(with: ["next", "start"])
    let vite =
      tokens.first == "vite" && !["build", "optimize"].contains(tokens.dropFirst().first ?? "")
    guard vite || next || python else { return nil }
    let preferred: Int
    if python {
      guard let number = Int(tokens[3]) else { return nil }
      preferred = number
    } else if let index = tokens.lastIndex(where: { $0 == "--port" || (next && $0 == "-p") }) {
      guard index + 1 < tokens.count, let number = Int(tokens[index + 1]) else { return nil }
      preferred = number
    } else if let flag = tokens.last(where: { $0.hasPrefix("--port=") }) {
      guard let number = Int(flag.dropFirst(7)) else { return nil }
      preferred = number
    } else {
      preferred = next ? 3000 : (tokens.dropFirst().first == "preview" ? 4173 : 5173)
    }
    guard (1...65535).contains(preferred) else { return nil }
    let assigned = try available(near: preferred, reserved: reserved)
    var args = base
    if assigned != preferred {
      if python {
        guard !hasHooks else { throw PortError.hooks(preferred) }
        args = tokens
        args[3] = String(assigned)
      } else {
        if runner == "npm" { args.append("--") }
        args += ["--port", String(assigned)]
      }
    }
    return LaunchPort(preferred: preferred, assigned: assigned, arguments: args)
  }

  static func available(near port: Int, reserved: Set<Int>) throws -> Int {
    for offset in 0..<100 {
      let candidate = port + offset <= 65535 ? port + offset : 1024 + port + offset - 65536
      if reserved.contains(candidate) { continue }
      if try free(UInt16(candidate), family: AF_INET) && free(UInt16(candidate), family: AF_INET6) {
        return candidate
      }
    }
    throw PortError.unavailable(port)
  }

  private static func free(_ port: UInt16, family: Int32) throws -> Bool {
    let fd = socket(family, SOCK_STREAM, 0)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(fd) }
    var storage = sockaddr_storage()
    storage.ss_family = sa_family_t(family)
    let size = family == AF_INET ? MemoryLayout<sockaddr_in>.size : MemoryLayout<sockaddr_in6>.size
    storage.ss_len = UInt8(size)
    let result = withUnsafeMutablePointer(to: &storage) { pointer in
      if family == AF_INET {
        pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
          $0.pointee.sin_port = port.bigEndian
        }
      } else {
        pointer.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
          $0.pointee.sin6_port = port.bigEndian
        }
      }
      return pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(fd, $0, socklen_t(size))
      }
    }
    if result == 0 { return true }
    if errno == EADDRINUSE { return false }
    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
  }
}
enum PortError: LocalizedError {
  case unavailable(Int)
  case hooks(Int)
  var errorDescription: String? {
    switch self {
    case .unavailable(let port):
      "Aucun port disponible parmi les 100 ports testés à partir de \(port)."
    case .hooks(let port):
      "Le port \(port) est occupé. Ce script Python comporte des étapes supplémentaires et ne peut pas être redirigé automatiquement."
    }
  }
}
