//
//  FolderHold.swift
//  ShutterdropTests
//

import Foundation

/// Something else moving a folder, for as long as a test wants: whoever coordinates a write in
/// it waits until `letGo()`.
final class FolderHold: Sendable {
  private let release = DispatchSemaphore(value: 0)

  /// Returns once the folder is held.
  init(on folder: URL) async throws {
    let release = release
    try await withCheckedThrowingContinuation { (held: CheckedContinuation<Void, any Error>) in
      // A thread of its own, since it blocks until let go.
      Thread.detachNewThread {
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forMoving, error: &error) { _ in
          held.resume()
          release.wait()
        }
        if let error { held.resume(throwing: error) }
      }
    }
  }

  func letGo() { release.signal() }

  deinit { release.signal() }
}
