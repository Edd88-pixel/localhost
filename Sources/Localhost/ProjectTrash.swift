import Foundation

struct ProjectTrash {
  let folder: URL
  private let identity: NSObject

  init(_ project: Project) throws {
    folder = project.id
    identity = try Self.identifier(folder)
  }

  private static func identifier(_ folder: URL) throws -> NSObject {
    // A fresh URL avoids reusing resource values cached before confirmation.
    let url = URL(fileURLWithPath: folder.path, isDirectory: true)
    let values = try url.resourceValues(forKeys: [
      .isDirectoryKey, .isSymbolicLinkKey, .fileResourceIdentifierKey,
    ])
    guard values.isSymbolicLink != true, values.isDirectory == true,
      url.resolvingSymlinksInPath().path == url.path,
      let id = values.fileResourceIdentifier as? NSObject
    else {
      throw TrashError.invalidFolder
    }
    let protected = [
      Inventory.root, Bundle.main.bundleURL, FileManager.default.homeDirectoryForCurrentUser,
    ]
    guard !protected.contains(where: { $0.pathComponents.starts(with: url.pathComponents) }) else {
      throw TrashError.protectedFolder
    }
    return id
  }

  @discardableResult func move() throws -> URL? {
    guard try Self.identifier(folder).isEqual(identity) else { throw TrashError.changed }
    var destination: NSURL?
    try FileManager.default.trashItem(at: folder, resultingItemURL: &destination)
    return destination as URL?
  }
}

enum TrashError: LocalizedError, Equatable {
  case invalidFolder, protectedFolder, changed, active, busy
  var errorDescription: String? {
    switch self {
    case .invalidFolder: "Choisissez le dossier d’origine du projet, sans lien symbolique."
    case .protectedFolder:
      "Ce dossier contient Localhost, le répertoire des projets ou le dossier personnel."
    case .changed: "Ce dossier a changé. Actualisez la liste avant de recommencer."
    case .active: "Arrêtez le service de ce projet avant de le placer dans la Corbeille."
    case .busy: "Actualisation en cours. Attendez la fin du chargement."
    }
  }
}
