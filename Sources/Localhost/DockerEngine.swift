import Foundation

struct Container: Decodable, Identifiable, Sendable {
  let id: String
  let name: String
  let project: String
  let service: String
  let image: String
  let state: String
  let ports: String
  var running: Bool { state == "running" }
  var canStart: Bool { ["created", "exited"].contains(state) }
  var label: String {
    switch state {
    case "running": "En cours"
    case "exited": "Arrêté"
    case "created": "Créé"
    case "paused": "En pause"
    case "restarting": "Redémarrage"
    case "removing": "Suppression"
    case "dead": "En échec"
    default: state
    }
  }
  var mappings: [String] {
    var seen = Set<String>()
    return ports.components(separatedBy: ", ").compactMap { part in
      let pair = part.components(separatedBy: "->")
      guard pair.count == 2, let source = pair[0].split(separator: ":").last else { return nil }
      let value = String(source) + " → " + pair[1].replacingOccurrences(of: "/tcp", with: "")
      return seen.insert(value).inserted ? value : nil
    }
  }
  var group: String { project.isEmpty ? "Sans projet" : project }
}

enum DockerEngine {
  static let home = FileManager.default.homeDirectoryForCurrentUser
  static let socket = home.appendingPathComponent(".docker/run/docker.sock").path
  static let template =
    #"{"id":{{json .ID}},"name":{{json .Names}},"image":{{json .Image}},"state":{{json .State}},"ports":{{json .Ports}},"project":{{json (.Label "com.docker.compose.project")}},"service":{{json (.Label "com.docker.compose.service")}}}"#
  static func run(_ args: [String]) throws -> String {
    let binaries = [
      home.appendingPathComponent(".docker/bin/docker").path,
      "/Applications/Docker.app/Contents/Resources/bin/docker", "/usr/local/bin/docker",
      "/opt/homebrew/bin/docker",
    ]
    guard let path = binaries.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      throw LocalCommandError("Commande Docker introuvable.")
    }
    guard FileManager.default.fileExists(atPath: socket) else {
      throw LocalCommandError("Docker Desktop est arrêté ou son moteur local est inaccessible.")
    }
    return try LocalCommand.output(path, ["--host", "unix://" + socket] + args)
  }
  static func read() throws -> [Container] {
    let lines = try run(["ps", "-a", "--no-trunc", "--format", template])
    return try lines.split(separator: "\n").map {
      try JSONDecoder().decode(Container.self, from: Data($0.utf8))
    }.sorted { ($0.group, $0.name) < ($1.group, $1.name) }
  }
  static func change(_ action: ContainerAction) throws {
    let ids = action.items.map(\.id)
    guard !ids.isEmpty, ids.allSatisfy({ $0.count == 64 && $0.allSatisfy(\.isHexDigit) }) else {
      throw LocalCommandError("Identifiant Docker incorrect.")
    }
    _ = try run([action.start ? "start" : "stop"] + ids)
  }
}

struct ContainerAction: Identifiable, Sendable {
  let id = UUID()
  let items: [Container]
  let start: Bool
  var verb: String { start ? "Démarrer" : "Arrêter" }
}
@MainActor @Observable final class DockerStore {
  var items = [Container]()
  var failure: String?
  var loaded = false
  var changing = false
  var pending: ContainerAction?
  var actionError: String?
  private var generation = 0
  func refresh() async {
    guard !changing else { return }
    generation += 1
    let request = generation
    let result = await Task.detached { Result { try DockerEngine.read() } }.value
    guard request == generation else { return }
    loaded = true
    switch result {
    case .success(let rows):
      items = rows
      failure = nil
    case .failure(let error):
      items = []
      failure = error.localizedDescription
    }
  }
  func perform(_ action: ContainerAction) async {
    guard !changing else { return }
    changing = true
    generation += 1
    do { try await Task.detached { try DockerEngine.change(action) }.value } catch {
      actionError = error.localizedDescription
    }
    changing = false
    await refresh()
  }
}
