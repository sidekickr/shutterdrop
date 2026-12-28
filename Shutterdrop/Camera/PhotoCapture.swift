//
//  PhotoCapture.swift
//  Shutterdrop
//

import AVFoundation
import os

/// One photo, from the request to its upright JPEG.
///
/// AVFoundation calls the delegate methods on a queue of its own, in order. The picture is
/// encoded inside the callback that delivers it, because an uncompressed photo's memory has
/// to be given back before the next can be taken. The answer goes out once, whichever comes
/// first: the capture's end, or `abandon()`.
nonisolated final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate, Sendable {
  private struct State {
    var result: Result<Data, any Error>?
    var finish: (@Sendable (Result<Data, any Error>) -> Void)?
  }

  private let time: ShotTime
  private let angle: CGFloat
  private let willCapture: @MainActor @Sendable () -> Void
  private let state: OSAllocatedUnfairLock<State>
  private let log = Logger(category: "capture")

  /// `angle` is the horizon-level angle the photo is taken at, in degrees.
  init(time: ShotTime, angle: CGFloat,
       willCapture: @escaping @MainActor @Sendable () -> Void,
       finish: @escaping @Sendable (Result<Data, any Error>) -> Void) {
    self.time = time
    self.angle = angle
    self.willCapture = willCapture
    state = OSAllocatedUnfairLock(initialState: State(finish: finish))
  }

  /// Answers that the photo will not come.
  func abandon() {
    answer(orElse: CameraSessionError.stopped)
  }

  private func answer(orElse error: any Error) {
    let (finish, result) = state.withLock { state in
      defer { state.finish = nil }
      return (state.finish, state.result)
    }
    finish?(result ?? .failure(error))
  }

  func photoOutput(_ output: AVCapturePhotoOutput,
                   willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
    Task { @MainActor [willCapture] in willCapture() }
  }

  func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                   error: (any Error)?) {
    let result = Result {
      if let error { throw error }
      return try autoreleasepool { try jpeg(from: photo) }
    }
    state.withLock { $0.result = result }
  }

  /// The last callback for a photo, sent whether or not it worked.
  func photoOutput(_ output: AVCapturePhotoOutput,
                   didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                   error: (any Error)?) {
    if let error {
      log.error("[capture] failed: \(error.localizedDescription, privacy: .public)")
    }
    answer(orElse: error ?? CameraSessionError.noPixels)
  }

  private func jpeg(from photo: AVCapturePhoto) throws -> Data {
    guard let pixels = photo.pixelBuffer else { throw CameraSessionError.noPixels }
    let tag = (photo.metadata[kCGImagePropertyOrientation as String] as? NSNumber)
      .flatMap { CGImagePropertyOrientation(rawValue: $0.uint32Value) }
    let orientation = tag ?? CGImagePropertyOrientation(horizonLevelAngle: angle)
    let started = ContinuousClock.now
    let jpeg = try UprightJPEG(pixels: pixels, orientation: orientation,
                               metadata: photo.metadata, time: time).data()
    log.notice("[capture] \(CVPixelBufferGetWidth(pixels), privacy: .public)x\(CVPixelBufferGetHeight(pixels), privacy: .public) angle=\(Double(self.angle), privacy: .public) tag=\(tag?.rawValue ?? 0, privacy: .public) turned=\(orientation.rawValue, privacy: .public) bytes=\(jpeg.count, privacy: .public) encoded in \(String(describing: ContinuousClock.now - started), privacy: .public)")
    return jpeg
  }
}
