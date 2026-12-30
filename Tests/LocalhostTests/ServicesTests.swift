import Foundation
import Testing

@testable import Localhost

@Test @MainActor func drawings() throws {
  for machine in [Machine.idle, .rack, .ports, .boxes] {
    for dark in [true, false] {
      let layers = try Layers.load(machine, dark: dark)
      var names = ["base"] + machine.order.flatMap { ["off\($0)", "part\($0)"] }
      if machine == .ports { names.append("plug") }
      #expect(Set(layers.images.keys) == Set(names))
      #expect(layers.images.values.allSatisfy { $0.size == layers.size && $0.isValid })
    }
  }
}

@Test func dockerPorts() throws {
  let item = Container(
    id: "bad", name: "db", project: "", service: "", image: "postgres",
    state: "running",
    ports: "0.0.0.0:55439->5432/tcp, [::]:55439->5432/tcp, 80/tcp, 127.0.0.1:81->80/tcp")
  #expect(item.mappings == ["55439 → 5432", "81 → 80"])
  #expect(item.running && !item.canStart)
  #expect(item.group == "Sans projet")
  #expect(throws: LocalCommandError.self) {
    try DockerEngine.change(ContainerAction(items: [item], start: false))
  }
}

@Test func servicesPagination() {
  for count in [1, 10, 50] {
    for size in [5, 6, 8] {
      let all = Array(0..<count)
      let last = Slice(all, 100, size: size)
      #expect(last.end == count)
      #expect((0...last.last).flatMap { Slice(all, $0, size: size).items } == all)
    }
  }
}

@Test func processUsage() throws {
  let usage = try #require(try Usage.sample()[getpgrp()])
  #expect(usage.kb > 0)
  #expect(usage.cpu >= 0)
}
