//
//  FakeCamera.swift
//  ShutterdropTests
//

import UIKit
@testable import Shutterdrop

/// A camera whose photos are handed out by the test.
final class FakeCamera: PhotoCamera {
  var onEvent: (@MainActor (CameraEvent) -> Void)?
  var hasTorch = true
  let measuresDistance = true
  var torchError: (any Error)?
  private(set) var isRunning = false
  private(set) var isTorchOn = false
  /// What each photo will be, or why there is none.
  var photo: Result<Data, any Error> = .success(Data("photo".utf8))
  /// How far away each photo was taken from.
  var distance: Distance?
  /// Set to hold a photo back until `finishPhoto()`.
  var holdsPhotos = false
  private(set) var photosAsked = 0
  /// What was asked of it, in order.
  private(set) var calls: [String] = []
  private var held: CheckedContinuation<Void, Never>?

  func start() {
    calls.append("start")
    isRunning = true
    onEvent?(.running)
  }

  func stop() { isRunning = false }

  func setTorch(on: Bool) throws {
    if let torchError { throw torchError }
    isTorchOn = on
  }

  func capturePhoto(at time: ShotTime,
                    willCapture: @escaping @MainActor @Sendable () -> Void) async throws -> Photo {
    photosAsked += 1
    willCapture()
    if holdsPhotos { await withCheckedContinuation { held = $0 } }
    return Photo(jpeg: try photo.get(), time: time, distance: distance)
  }

  func finishPhoto() {
    held?.resume()
    held = nil
  }

  func makePreview() -> UIView {
    calls.append("preview")
    return UIView()
  }
}
