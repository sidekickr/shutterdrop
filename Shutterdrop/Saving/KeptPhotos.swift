//
//  KeptPhotos.swift
//  Shutterdrop
//

import Foundation

/// The photos in the app's own Documents folder, which Files shows: where every photo is
/// written first, and where it stays until it has reached the folder it was taken for.
///
///     Documents/20261228_132400_123.jpg                  taken with no folder chosen
///     Documents/Unsaved/Cards/20261228_132400_123.jpg    waiting to reach Cards
nonisolated struct KeptPhotos: Sendable {
  static let unsavedFolderName = "Unsaved"

  let documents: URL

  /// Writes a photo, whole or not at all, without replacing another.
  @concurrent
  func keep(_ jpeg: Data, at time: ShotTime, for folder: SaveFolder?) async throws -> URL {
    let directory = folder.map(self.directory(for:)) ?? documents
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let file = Self.free(directory.appending(path: time.fileName))
    try jpeg.write(to: file, options: .atomic)
    return file
  }

  /// The photos that have yet to reach `folder`, oldest first.
  func waiting(for folder: SaveFolder) -> [URL] {
    let files = try? FileManager.default.contentsOfDirectory(
      at: directory(for: folder), includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
    return (files ?? [])
      .filter { $0.pathExtension.lowercased() == "jpg" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  /// Moves the photos waiting for a folder that is being forgotten in with those that were
  /// taken for none.
  func release(_ folder: SaveFolder) throws {
    for file in waiting(for: folder) {
      let target = Self.free(documents.appending(path: file.lastPathComponent))
      try FileManager.default.moveItem(at: file, to: target)
    }
    removeDirectoryIfEmpty(for: folder)
  }

  /// Clears away the folder's empty place under `Unsaved`, and `Unsaved` with the last of
  /// them, so an `Unsaved` folder in Files always means something is in it. `rmdir` refuses
  /// a folder that has anything in it, whatever arrived in the meantime.
  func removeDirectoryIfEmpty(for folder: SaveFolder) {
    let directory = directory(for: folder)
    rmdir(directory.path)
    rmdir(directory.deletingLastPathComponent().path)
  }

  private func directory(for folder: SaveFolder) -> URL {
    documents.appending(path: Self.unsavedFolderName).appending(path: folder.unsavedName)
  }

  private static func free(_ file: URL) -> URL {
    var number = 1
    while FileManager.default.fileExists(atPath: file.numbered(number).path) { number += 1 }
    return file.numbered(number)
  }
}
