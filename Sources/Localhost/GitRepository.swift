import Foundation

struct Commit: Identifiable, Sendable {
  let id: String
  let date: Date
  let subject: String
}

struct History: Sendable {
  let head: String
  let sync: String
  let commits: [Commit]
  let more: Bool
  static let size = 10
}

struct GitRepository: Sendable {
  let folder: URL

  private func git(_ args: [String]) throws -> String {
    try LocalCommand.output(
      "/usr/bin/git",
      [
        "-C", folder.path, "--git-dir=.git", "--work-tree=.", "--no-pager",
        "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
        "-c", "color.ui=false",
      ] + args)
  }

  func branches() throws -> [String] {
    try git(["for-each-ref", "--sort=-committerdate", "--format=%(refname:strip=2)", "refs/heads/"])
      .split(separator: "\n").map(String.init)
  }

  func select(_ branch: String, from expected: String) throws {
    guard try branches().contains(branch), !branch.hasPrefix("-"),
      Inventory.inspect(folder, modified: .now).branch == expected
    else {
      throw LocalCommandError("Les branches ont changé. Actualisez le projet.")
    }
    guard try git(["status", "--porcelain=v1", "--untracked-files=no"]).isEmpty else {
      throw LocalCommandError(
        "Des changements locaux sont en attente. Enregistrez-les ou remisez-les dans VS Code avant de changer de branche."
      )
    }
    _ = try git([
      "switch", "--no-guess", "--no-overwrite-ignore", "--no-recurse-submodules", "--", branch,
    ])
  }

  func history(page: Int, search: String) throws -> History {
    let lines = try git(["status", "--porcelain=v2", "--branch", "-uno", "--ignore-submodules=all"])
      .split(separator: "\n")
    func field(_ key: String) -> String? {
      let prefix = "# branch." + key + " "
      return lines.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }
    guard let oid = field("oid"), let name = field("head") else {
      throw CocoaError(.fileReadCorruptFile)
    }
    if oid == "(initial)" {
      return History(head: name, sync: "Aucun commit", commits: [], more: false)
    }
    let detached = name == "(detached)"
    var sync = detached ? "HEAD détachée" : "Sans branche de suivi"
    if let upstream = field("upstream") {
      sync = upstream + " indisponible"
      if let ab = field("ab") {
        let counts = ab.split(separator: " ").compactMap { Int($0) }
        guard counts.count == 2 else { throw CocoaError(.fileReadCorruptFile) }
        sync =
          counts == [0, 0]
          ? "À jour avec " + upstream : "\(upstream)   ↑ \(counts[0])   ↓ \(-counts[1])"
      }
    }
    var args = [
      "log", "--no-show-signature", "--format=%H%x00%ct%x00%s", "--skip=\(page*History.size)", "-n",
      "\(History.size+1)",
    ]
    if !search.isEmpty { args += ["-i", "--fixed-strings", "--grep=" + search] }
    let rows = try git(args + [oid, "--"]).split(separator: "\n")
    let commits = try rows.prefix(History.size).map { line in
      let values = line.split(separator: "\0", maxSplits: 2, omittingEmptySubsequences: false)
      guard values.count == 3, let seconds = Double(values[1]) else {
        throw CocoaError(.fileReadCorruptFile)
      }
      return Commit(
        id: String(values[0]), date: Date(timeIntervalSince1970: seconds),
        subject: String(values[2]))
    }
    return History(
      head: detached ? String(oid.prefix(9)) : name, sync: sync, commits: commits,
      more: rows.count > History.size)
  }
}
