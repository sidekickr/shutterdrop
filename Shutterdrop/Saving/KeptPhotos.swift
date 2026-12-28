//
//  KeptPhotos.swift
//  Shutterdrop
//

import Foundation

/// Why a folder picked can't be saved to: it is where photos wait to reach their folder.
nonisolated struct HoldsUnsavedPhotos: LocalizedError {
  var errorDescription: String? {
    String(localized: "Shutterdrop keeps photos there until they reach their folder.",
           comment: "Why a folder that was picked is refused; follows a sentence saying it can't be used")
  }
}

/// The photos in the app's own Documents folder, which Files shows: where every photo is
/// written first, and where it stays until it has reached the folder it was taken for.
///
///     Documents/20261228_132400_123_11.2in.jpg                  taken with no folder chosen
///     Documents/Unsaved/Cards/20261228_132400_123_11.2in.jpg    waiting to reach Cards
nonisolated struct KeptPhotos: Sendable {
  static let unsavedFolderName = "Unsaved"

  let documents: URL
  /// Held while a photo is written and while folders are cleared away or emptied, so a
  /// folder is never removed between being made and being written to.
  private let lock = NSLock()

  init(documents: URL) {
    self.documents = documents
  }

  private var unsaved: URL { documents.appending(path: Self.unsavedFolderName) }

  /// Writes a photo, whole or not at all, without replacing another.
  @concurrent
  func keep(_ photo: Photo, for folder: SaveFolder?) async throws -> URL {
    try lock.withLock {
      let directory = folder.map(self.directory(for:)) ?? documents
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let file = Self.free(directory.appending(path: photo.fileName))
      try photo.jpeg.write(to: file, options: .atomic)
      return file
    }
  }

  /// The photos that have yet to reach `folder`, oldest first.
  func waiting(for folder: SaveFolder) -> [URL] {
    Self.photos(in: directory(for: folder))
  }

  /// Moves the photos waiting for `folder` in with those waiting for `other`, or with those
  /// that were taken for no folder.
  func handOver(_ folder: SaveFolder, to other: SaveFolder?) throws {
    try lock.withLock {
      try move(from: directory(for: folder), to: other.map(directory(for:)) ?? documents)
    }
  }

  /// Moves photos waiting for a folder that is no longer remembered in with those that were
  /// taken for none: nothing else would ever mention them. One that can't be moved is left
  /// for the next time.
  func releaseStrays(besides folders: [SaveFolder]) {
    lock.withLock {
      let known = Set(folders.map(\.unsavedName))
      let directories = (try? FileManager.default.contentsOfDirectory(
        at: unsaved, includingPropertiesForKeys: nil)) ?? []
      for directory in directories where !known.contains(directory.lastPathComponent) {
        try? move(from: directory, to: documents)
      }
    }
  }

  /// Clears away the folder's empty place under `Unsaved`, and `Unsaved` with the last of
  /// them, so an `Unsaved` folder in Files always means something is in it.
  func removeDirectoryIfEmpty(for folder: SaveFolder) {
    lock.withLock { removeIfEmpty(directory(for: folder)) }
  }

  /// Whether a folder is `Unsaved` or in it. Such a folder can't be saved to: a photo waiting
  /// there would be its own copy, and be removed as already delivered.
  func isUnsavedPlace(_ url: URL) -> Bool {
    var relationship = FileManager.URLRelationship.other
    do {
      try FileManager.default.getRelationship(&relationship, ofDirectoryAt: unsaved, toItemAt: url)
    } catch {
      // One of the two is not there, so neither is in the other.
      return false
    }
    return relationship != .other
  }

  private func directory(for folder: SaveFolder) -> URL {
    unsaved.appending(path: folder.unsavedName)
  }

  private func move(from source: URL, to target: URL) throws {
    let files = Self.photos(in: source)
    if !files.isEmpty {
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    }
    for file in files {
      try FileManager.default.moveItem(
        at: file, to: Self.free(target.appending(path: file.lastPathComponent)))
    }
    removeIfEmpty(source)
  }

  /// `rmdir` refuses a folder that has anything in it.
  private func removeIfEmpty(_ directory: URL) {
    rmdir(directory.path)
    rmdir(unsaved.path)
  }

  private static func photos(in directory: URL) -> [URL] {
    let files = try? FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
    return (files ?? [])
      .filter { $0.pathExtension.lowercased() == "jpg" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  private static func free(_ file: URL) -> URL {
    var number = 1
    while FileManager.default.fileExists(atPath: file.numbered(number).path) { number += 1 }
    return file.numbered(number)
  }
}
