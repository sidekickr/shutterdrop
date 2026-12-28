//
//  PhotoCamera.swift
//  Shutterdrop
//

import UIKit

/// A camera the screen can show, start, stop and take photos with: the device's
/// (`CameraSession`), or a stand-in where there is none.
@MainActor
protocol PhotoCamera: AnyObject {
  /// Told, on the main actor, when the camera starts, stops or fails.
  var onEvent: (@MainActor (CameraEvent) -> Void)? { get set }

  /// Whether there is a torch to turn on.
  var hasTorch: Bool { get }

  /// Whether it measures the distance to the middle of the picture.
  var measuresDistance: Bool { get }

  func start()
  func stop()
  func setTorch(on: Bool) throws

  /// Takes one photo and returns it, an upright JPEG. `willCapture` is called as the
  /// picture is taken, which is some time before it is ready. One photo at a time: the
  /// next is asked for only once this returns.
  func capturePhoto(at time: ShotTime,
                    willCapture: @escaping @MainActor @Sendable () -> Void) async throws -> Photo

  /// A view of what the camera sees, the whole of it, upright in the interface. Asked for
  /// once, before the first `start()`.
  func makePreview() -> UIView
}
