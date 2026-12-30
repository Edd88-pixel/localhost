import Foundation
import Testing

@testable import Localhost

@Test @MainActor func commandPalette() throws {
  let m = Workspace()
  #expect(Palette.actions(in: m, matching: "").map(\.id) == ["add"])
  for count in [1, 10, 50] {
    m.projects = (0..<count).map { i in
      Project(
        id: URL(fileURLWithPath: "/tmp/projet-\(i)"), stack: "HTML", branch: nil, scripts: ["HTTP"],
        runner: nil, issue: nil, modified: Date(timeIntervalSince1970: Double(i)))
    }
    m.sessions = [Session(m.projects[0], "HTTP")]
    let top = Palette.actions(in: m, matching: "  ")
    #expect(top.count == min(count, 5))
    #expect(top.first?.title == "projet-0")
    if count > 1 { #expect(top[1].title == "projet-\(count-1)") }
    #expect(Set(top.map(\.id)).count == top.count)
    let all = Palette.actions(in: m, matching: "projet-")
    #expect(all.count == 3 * count)
    #expect(Set(all.map(\.id)).count == all.count)
    #expect(Palette.actions(in: m, matching: "introuvable").isEmpty)
    #expect(Palette.actions(in: m, matching: "arreter").count == 1)
    #expect(Palette.actions(in: m, matching: "git").count == 1)
  }
  let hidden = try #require(Palette.actions(in: m, matching: "projet-22 afficher").first)
  hidden.perform()
  #expect(m.selected?.name == "projet-22")
  #expect(Palette.actions(in: m, matching: "demarrer projet-22").count == 1)
}
