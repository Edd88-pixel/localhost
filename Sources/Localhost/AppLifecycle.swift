import SwiftUI

final class InstanceLock {
  private let fd: Int32

  init?(in directory: URL) throws {
    let path = directory.appendingPathComponent("instance.lock").path
    fd = open(path, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW, 0o600)
    if fd < 0 {
      if errno == EWOULDBLOCK { return nil }
      throw LocalCommandError(String(cString: strerror(errno)))
    }
  }
  deinit { if fd >= 0 { close(fd) } }
}

@MainActor final class AppLifecycle: NSObject, NSApplicationDelegate {
  let model = Workspace()
  private let lock: InstanceLock
  private let store: SessionStore
  private weak var window: NSWindow?
  private var reopen: (() -> Void)?
  private var monitoring: Task<Void, Never>?
  private static let wake = Notification.Name("local.eddy.Localhost.reopen")

  override init() {
    let id = Bundle.main.bundleIdentifier ?? "local.eddy.Localhost"
    do {
      let directory = URL.applicationSupportDirectory.appendingPathComponent(id, isDirectory: true)
      store = try SessionStore(directory: directory)
      guard let owner = try InstanceLock(in: directory) else {
        DistributedNotificationCenter.default().postNotificationName(
          Self.wake, object: id, userInfo: nil, deliverImmediately: true)
        NSRunningApplication.runningApplications(withBundleIdentifier: id)
          .first(where: { $0.processIdentifier != getpid() })?.activate(options: [])
        exit(EXIT_SUCCESS)
      }
      lock = owner
    } catch {
      NSAlert(error: error).runModal()
      exit(EXIT_FAILURE)
    }
    super.init()
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(activateMain), name: Self.wake, object: id)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    monitoring = Task {
      await model.restoreSessions(from: store)
      await model.monitor()
    }
  }

  func configure(_ window: NSWindow, reopen: @escaping () -> Void) {
    self.window = window
    self.reopen = reopen
    let close = window.standardWindowButton(.closeButton)
    close?.target = self
    close?.action = #selector(hideMain)
  }

  @objc private func hideMain() { window?.orderOut(nil) }

  @objc func activateMain() {
    if let window {
      if window.isMiniaturized { window.deminiaturize(nil) }
      window.makeKeyAndOrderFront(nil)
    } else {
      reopen?()
    }
    NSApp.activate(ignoringOtherApps: true)
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    activateMain()
    return false
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    let running = model.active
    guard !running.isEmpty else { return .terminateNow }
    let alert = NSAlert()
    alert.messageText = "Quitter Localhost ?"
    alert.informativeText =
      "Services en cours : " + running.map { $0.project.name }.joined(separator: ", ")
    alert.addButton(withTitle: "Annuler").keyEquivalent = "\u{1b}"
    alert.addButton(withTitle: "Quitter et laisser tourner")
    alert.addButton(withTitle: "Arrêter et quitter").hasDestructiveAction = true
    switch alert.runModal() {
    case .alertSecondButtonReturn:
      guard model.active.allSatisfy({ $0.record != nil }) else {
        activateMain()
        model.problem = "Certaines sessions ne peuvent pas être reprises."
        return .terminateCancel
      }
      do { try store.save(model.savedRecords) } catch {
        NSAlert(error: error).runModal()
        return .terminateCancel
      }
    case .alertThirdButtonReturn:
      for session in running where session.active {
        do { try session.stop() } catch {
          NSAlert(error: error).runModal()
          return .terminateCancel
        }
      }
    default: return .terminateCancel
    }
    return .terminateNow
  }
}

struct MainWindowHook: NSViewRepresentable {
  let lifecycle: AppLifecycle
  @Environment(\.openWindow) private var openWindow
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    DispatchQueue.main.async {
      if let window = view.window { lifecycle.configure(window) { openWindow(id: "main") } }
    }
    return view
  }
  func updateNSView(_ nsView: NSView, context: Context) {}
}
