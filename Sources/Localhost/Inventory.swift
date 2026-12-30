import Foundation

struct Project: Identifiable, Hashable, Sendable {
  let id: URL
  let stack: String
  let branch: String?
  let scripts: [String]
  let runner: String?
  let issue: String?
  let modified: Date
  var name: String { id.lastPathComponent }
  func command(_ script: String) -> [String] {
    if stack == "HTML" {
      return ["/usr/bin/python3", "-m", "http.server", "0", "--bind", "127.0.0.1"]
    }
    guard let runner, scripts.contains(script) else { return [] }
    return [runner, "run", script]
  }
}

enum Inventory {
  static let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    "Downloads/Projets", isDirectory: true)
  static func scan(_ extras: [String]) throws -> [Project] {
    let fm = FileManager.default
    let dirs =
      fm.fileExists(atPath: root.path)
      ? try fm.contentsOfDirectory(
        at: root, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles) : []
    let all = Set(
      (dirs + extras.map { URL(fileURLWithPath: $0, isDirectory: true) }).map {
        $0.standardizedFileURL
      })
    return try all.compactMap { url -> Project? in
      let props = try url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
      guard props.isDirectory == true else { return nil }
      return inspect(url, modified: props.contentModificationDate ?? .distantPast)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
  static func inspect(_ url: URL, modified: Date) -> Project {
    let fm = FileManager.default
    func has(_ name: String) -> Bool {
      fm.fileExists(atPath: url.appendingPathComponent(name).path)
    }
    var stack = "Dossier"
    var branch: String?
    var runner: String?
    var scripts = [String]()
    var issues = [String]()
    if has(".git") {
      do {
        var git = url.appendingPathComponent(".git")
        if !git.hasDirectoryPath {
          let ref = try String(contentsOf: git, encoding: .utf8).trimmingCharacters(
            in: .whitespacesAndNewlines)
          guard ref.hasPrefix("gitdir: ") else { throw CocoaError(.fileReadCorruptFile) }
          git = URL(fileURLWithPath: String(ref.dropFirst(8)), relativeTo: url)
        }
        let head = try String(contentsOf: git.appendingPathComponent("HEAD"), encoding: .utf8)
          .trimmingCharacters(in: .whitespacesAndNewlines)
        branch =
          head.hasPrefix("ref: refs/heads/") ? String(head.dropFirst(16)) : String(head.prefix(9))
      } catch { issues.append("Git — " + error.localizedDescription) }
    }
    if has("package.json") {
      stack = "Node.js"
      do {
        let data = try Data(contentsOf: url.appendingPathComponent("package.json"))
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
          throw CocoaError(.fileReadCorruptFile)
        }
        for (key, label) in [
          ("next", "Next.js"), ("nuxt", "Nuxt"), ("react", "React"), ("vue", "Vue"),
          ("vite", "Vite"),
        ] {
          if ["dependencies", "devDependencies"].contains(where: {
            (json[$0] as? [String: Any])?[key] != nil
          }) {
            stack = label
            break
          }
        }
        let managers = [
          "npm": ["package-lock.json", "npm-shrinkwrap.json"], "yarn": ["yarn.lock"],
          "pnpm": ["pnpm-lock.yaml"], "bun": ["bun.lock", "bun.lockb"],
        ].filter { $0.value.contains(where: has) }
        let declared = (json["packageManager"] as? String)?.components(separatedBy: "@").first
        if managers.count > 1
          || (declared != nil && !managers.isEmpty && managers.keys.first != declared)
        {
          issues.append("Gestionnaires de paquets en conflit")
        } else if let tool = declared ?? managers.keys.first,
          ["npm", "yarn", "pnpm", "bun"].contains(tool)
        {
          runner = tool
        } else if declared == nil {
          runner = "npm"
        } else {
          issues.append("Gestionnaire non pris en charge")
        }
        if runner != nil, let commands = json["scripts"] as? [String: String] {
          scripts = ["dev", "start", "serve", "preview"].filter { commands[$0] != nil }
        }
      } catch { issues.append("package.json — " + error.localizedDescription) }
    } else if has("index.html") {
      stack = "HTML"
      scripts = ["HTTP"]
    } else if has("Package.swift") {
      stack = "Swift"
    } else if has("pyproject.toml") || has("requirements.txt") {
      stack = "Python"
    } else if has("go.mod") {
      stack = "Go"
    } else if has("Cargo.toml") {
      stack = "Rust"
    }
    return Project(
      id: url, stack: stack, branch: branch, scripts: scripts, runner: runner,
      issue: issues.isEmpty ? nil : issues.joined(separator: "\n"), modified: modified)
  }
}

struct Listener: Identifiable, Sendable {
  let pid: Int32
  let process: String
  let address: String
  var id: String { "\(pid)-\(address)" }
  var port: Int { Int(address.split(separator: ":").last ?? "") ?? 0 }
  var localURL: URL? {
    let host = address.hasPrefix("[::1]:") ? "[::1]" : "127.0.0.1"
    return URL(string: "http://\(host):\(port)")
  }
  var group: Int32
  static func read() throws -> [Listener] {
    let task = Process()
    let pipe = Pipe()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
    task.arguments = ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn"]
    task.standardOutput = pipe
    try task.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationStatus == 0 || (task.terminationStatus == 1 && data.isEmpty) else {
      throw CocoaError(.fileReadUnknown)
    }
    var pid: Int32 = 0
    var name = ""
    var items = [String: Listener]()
    for row in String(decoding: data, as: UTF8.self).split(separator: "\n") {
      let value = String(row.dropFirst())
      switch row.first {
      case "p": pid = Int32(value) ?? 0
      case "c": name = value
      case "n" where pid > 0:
        let item = Listener(pid: pid, process: name, address: value, group: getpgid(pid))
        items[item.id] = item
      default: break
      }
    }
    return items.values.sorted { ($0.port, $0.id) < ($1.port, $1.id) }
  }
}
