import SwiftUI
import Testing

@testable import Localhost

@Test @MainActor func emptyListCentering() throws {

  for width in [542, 762, 960] {
    for scheme in [ColorScheme.light, .dark] {
      let workspace = Workspace()
      workspace.docker.loaded = true
      func verify(_ title: String, _ view: some View) throws {
        let content = VStack(alignment: .leading, spacing: 24) { view }
          .frame(width: CGFloat(width), alignment: .leading)
          .environment(workspace).environment(\.colorScheme, scheme)
        let image = try #require(ImageRenderer(content: content).cgImage)
        // Only inspect the bottom of the list, below the header and filters.
        let height = min(96, image.height)
        let context = try #require(
          CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let columns = (0..<width).filter { x in
          (0..<height).contains { y in pixels[(y * width + x) * 4 + 3] > 32 }
        }
        let left = try #require(columns.first)
        let right = try #require(columns.last)
        #expect(abs(left + right + 1 - width) <= 4, "\(title) at \(width) pt")
      }
      for page in [Page.home, .projects, .git] {
        workspace.page = page
        try verify(page.rawValue, Dashboard())
      }
      workspace.page = .services
      workspace.serviceTab = .ports
      try verify("Ports", PortList())
      try verify("Docker", Containers(store: workspace.docker))
      let project = Project(
        id: URL(fileURLWithPath: "/tmp/empty-list"), stack: "Swift", branch: "main",
        scripts: [], runner: "swift", issue: nil, modified: .now)
      try verify("Commandes", Detail(project: project))
      workspace.query = "introuvable"
      workspace.projects = [project]
      workspace.sessions = [Session(project, "run")]
      workspace.serviceTab = .running
      try verify("Services filtrés", RunningServices())
      workspace.page = .logs
      try verify("Journaux filtrés", Dashboard())
      workspace.page = .git
      workspace.git.repository = project.id
      workspace.git.history = History(head: "main", sync: "", commits: [], more: false)
      try verify("Historique filtré", GitPage())
    }
  }
}
