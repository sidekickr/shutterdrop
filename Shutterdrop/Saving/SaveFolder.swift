//
//  SaveFolder.swift
//  Shutterdrop
//

import Foundation

/// A folder the user picked in Files and the app remembers.
nonisolated struct SaveFolder: Codable, Equatable, Identifiable, Sendable {
  let id: UUID
  var name: String
  /// The name of the folder it is in, to tell two folders of the same name apart.
  var parentName: String
  /// Where it was last seen, to know it again when it is picked a second time.
  var path: String
  /// What keeps the app's access to it across launches, and finds it after it is moved.
  var bookmark: Data
  /// The name of its own folder under the app's `Unsaved`, which holds the photos that have
  /// yet to reach it. Settled when the folder is first picked, so renaming the folder
  /// strands nothing.
  let unsavedName: String

  /// Remembers a folder just picked. Making the bookmark needs access to it, which a picked
  /// URL gives only between a start and a stop.
  init(picked url: URL, id: UUID = UUID(), unsavedName: String) throws {
    let isScoped = url.startAccessingSecurityScopedResource()
    defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    self.id = id
    self.unsavedName = unsavedName
    name = Self.displayName(of: url)
    parentName = Self.displayName(of: url.deletingLastPathComponent())
    path = url.standardizedFileURL.path
    bookmark = try Self.bookmark(for: url)
  }

  /// The same folder, found where it is now. Called with access to `url` already started.
  func renewed(at url: URL) throws -> SaveFolder {
    var folder = self
    folder.name = Self.displayName(of: url)
    folder.parentName = Self.displayName(of: url.deletingLastPathComponent())
    folder.path = url.standardizedFileURL.path
    folder.bookmark = try Self.bookmark(for: url)
    return folder
  }

  private static func bookmark(for url: URL) throws -> Data {
    try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil,
                         relativeTo: nil)
  }

  /// The name Files shows, which for iCloud Drive's top folder is not the one on disk.
  static func displayName(of url: URL) -> String {
    (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? url.lastPathComponent
  }
}
