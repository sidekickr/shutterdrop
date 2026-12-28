//
//  PhotoSaver.swift
//  Shutterdrop
//

import Foundation
import os

/// Copies waiting photos into the folders they were taken for.
///
/// It works through one delivery at a time on a queue of its own, not Swift's shared
/// threads, because a coordinated write waits, for as long as it takes, for whatever else
/// has the folder open. A photo is removed from the app's own folder only once its copy is
/// in place, so one is never only half saved.
actor PhotoSaver {
  private let queue = DispatchSerialQueue(label: "PhotoSaver", qos: .userInitiated)
  nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

  private let kept: KeptPhotos
  private let log = Logger(category: "save")

  init(kept: KeptPhotos) {
    self.kept = kept
  }

  /// Sends `folder` every photo waiting for it, oldest first. One that fails does not stop
  /// the rest, but a folder that can't be reached does.
  func deliver(to folder: SaveFolder) -> Delivery {
    let files = kept.waiting(for: folder)
    guard !files.isEmpty else { return Delivery() }
    var delivery = Delivery(waiting: files.count)

    var isStale = false
    guard let url = try? URL(resolvingBookmarkData: folder.bookmark, bookmarkDataIsStale: &isStale)
    else {
      log.error("[save] the folder's bookmark did not resolve")
      delivery.problem = .folderUnavailable
      return delivery
    }
    // False when the URL needs no scope, as inside the app's own folder, as well as when
    // access was refused. The write below tells the two apart.
    let isScoped = url.startAccessingSecurityScopedResource()
    defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    guard Self.isUsable(url) else {
      log.error("[save] the folder is gone or in the trash")
      delivery.problem = .folderUnavailable
      return delivery
    }
    if isStale || url.standardizedFileURL.path != folder.path {
      delivery.renewed = try? folder.renewed(at: url)
    }

    for file in files {
      guard FileManager.default.fileExists(atPath: file.path) else {
        // Deleted in Files since the list was read.
        delivery.waiting -= 1
        continue
      }
      do {
        delivery.saved.append(try copy(file, into: url))
        try? FileManager.default.removeItem(at: file)
        delivery.waiting -= 1
      } catch {
        log.error("[save] copy failed: \((error as NSError).domain, privacy: .public) \((error as NSError).code, privacy: .public)")
        let problem = Self.problem(for: error)
        delivery.problem = problem
        if problem == .folderUnavailable { break }
      }
    }
    if delivery.waiting == 0 { kept.removeDirectoryIfEmpty(for: folder) }
    log.notice("[save] saved=\(delivery.saved.count, privacy: .public) waiting=\(delivery.waiting, privacy: .public)")
    return delivery
  }

  /// Gives up on reaching a folder that is being forgotten: its waiting photos join those
  /// taken for no folder. Here so it never runs beside a delivery of the same photos.
  func release(_ folder: SaveFolder) throws {
    try kept.release(folder)
  }

  /// Copies one photo into the folder under the first free name, and returns where it went.
  /// A file already there with the same contents is this photo: the app was stopped between
  /// copying it and removing its own.
  private func copy(_ file: URL, into folder: URL) throws -> URL {
    let wanted = folder.appending(path: file.lastPathComponent)
    var number = 1
    while true {
      let target = wanted.numbered(number)
      if FileManager.default.fileExists(atPath: target.path) {
        if FileManager.default.contentsEqual(atPath: file.path, andPath: target.path) { return target }
        number += 1
        continue
      }
      do {
        try coordinatedCopy(file, to: target)
        return target
      } catch CocoaError.fileWriteFileExists {
        number += 1
      }
    }
  }

  private func coordinatedCopy(_ file: URL, to target: URL) throws {
    var coordinationError: NSError?
    var copying: Result<Void, any Error>?
    NSFileCoordinator().coordinate(writingItemAt: target, options: [], error: &coordinationError) { url in
      copying = Result { try FileManager.default.copyItem(at: file, to: url) }
    }
    if let coordinationError { throw coordinationError }
    try copying?.get()
  }

  /// Whether photos can go there: a folder that exists and is not in the trash. Files keeps
  /// a deleted folder for a while, and a bookmark follows it there, where photos would be
  /// thrown away with it.
  static func isUsable(_ url: URL) -> Bool {
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
      && isDirectory.boolValue
      && !url.pathComponents.contains(".Trash")
  }

  /// A refusal, or a folder gone from under the copy, is put right by picking the folder
  /// again; anything else by trying again.
  static func problem(for error: any Error) -> SaveProblem {
    switch (error as? CocoaError)?.code {
    case .fileWriteNoPermission, .fileReadNoPermission, .fileNoSuchFile: .folderUnavailable
    default: .copyFailed(error.localizedDescription)
    }
  }
}
