//
//  DistanceMeter.swift
//  Shutterdrop
//

import AVFoundation
import os

/// Measures the distance to the middle of the picture, from the depth a LiDAR camera streams
/// beside it.
///
/// The stream is not filtered, because the filter fills holes by interpolating: it would give
/// a distance where none was measured.
///
/// **Concurrency.** `onReading` is set once, before the output has a delegate; `lastReport`
/// is only touched on `queue`, where every sample arrives; the readings are behind a lock.
/// That is what `@unchecked Sendable` asserts.
nonisolated final class DistanceMeter: NSObject, @unchecked Sendable {
  /// To be added to the camera's session.
  let output = AVCaptureDepthDataOutput()

  /// A queue of its own, because a sample that finds the queue busy is thrown away.
  private let queue = DispatchQueue(label: "DistanceMeter", qos: .userInitiated,
                                    autoreleaseFrequency: .workItem)
  private let readings = OSAllocatedUnfairLock(uncheckedState: DistanceReadings())
  private var onReading: (@Sendable (Distance?) -> Void)?
  private var lastReport = -TimeInterval.infinity
  private let log = Logger(category: "camera")

  /// Starts listening. `onReading` is told the distance at most four times a second, or nil
  /// when there is none, on a queue of the meter's own.
  func listen(onReading: @escaping @Sendable (Distance?) -> Void) {
    self.onReading = onReading
    output.isFilteringEnabled = false
    output.setDelegate(self, callbackQueue: queue)
  }

  /// The distance when a photo was taken, by the photo's timestamp.
  func distance(at time: CMTime) -> Distance? {
    guard time.isNumeric else { return nil }
    let (distance, gap) = readings.withLock { ($0.distance(at: time.seconds), $0.gap(at: time.seconds)) }
    // The gap is a few frames. When there is no distance, a gap within what is allowed means
    // that none was measured, and a longer one that no map was near enough.
    let age = String(format: "%.3f s", CMClock.hostTimeClock.time.seconds - time.seconds)
    let nearest = gap.map { String(format: "%+.3f s", $0) } ?? "no map"
    log.notice("[distance] photo=\(distance?.fileNamePart ?? "none", privacy: .public) taken=\(age, privacy: .public) ago nearest map=\(nearest, privacy: .public)")
    return distance
  }
}

extension DistanceMeter: AVCaptureDepthDataOutputDelegate {
  func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData,
                       timestamp: CMTime, connection: AVCaptureConnection) {
    let depth = depthData.depthDataType == kCVPixelFormatType_DepthFloat32
      ? depthData : depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
    let distance = Distance(middleOf: depth.depthDataMap)
    let time = timestamp.seconds
    readings.withLock { $0.add(distance, at: time) }
    guard time - lastReport >= 0.25 else { return }
    lastReport = time
    onReading?(distance)
  }
}
