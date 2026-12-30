import SwiftUI
import Testing

@testable import Localhost

@Test @MainActor func alignedProjectColumns() throws {
  let workspace = Workspace()
  for width in [574, 794, 960] {
    for scheme in [ColorScheme.light, .dark] {
      func render(_ scripts: [String]) throws -> CGImage {
        let project = Project(
          id: URL(fileURLWithPath: "/tmp/local-project-with-a-long-name"), stack: "Vite",
          branch: "feature/frontend", scripts: scripts, runner: "npm", issue: nil, modified: .now)
        let row = ProjectRow(p: project).environment(workspace).frame(
          width: CGFloat(width), height: 60
        )
        .background(.background).environment(\.colorScheme, scheme)
        return try #require(ImageRenderer(content: row).cgImage)
      }
      let plain = try render([])
      let runnable = try render(["dev"])
      func branchPixels(_ image: CGImage) throws -> Data {
        let region = try #require(
          image.cropping(to: CGRect(x: width - 370, y: 0, width: 138, height: 60)))
        let context = try #require(
          CGContext(
            data: nil, width: 138, height: 60, bitsPerComponent: 8, bytesPerRow: 552,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(region, in: CGRect(x: 0, y: 0, width: 138, height: 60))
        return Data(bytes: try #require(context.data), count: 552 * 60)
      }
      let baseline = try branchPixels(plain)
      #expect(Set(baseline).count > 5)
      let actual = try branchPixels(runnable)
      #expect(baseline == actual)
    }
  }
}
