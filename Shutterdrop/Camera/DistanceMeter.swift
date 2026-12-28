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

  /// Starts listening. Four times a second `onReading` is told the distance a photo taken
  /// then would be given, or nil when there is none, on a queue of the meter's own.
  func listen(onReading: @escaping @Sendable (Distance?) -> Void) {
    self.onReading = onReading
    output.isFilteringEnabled = false
    output.setDelegate(self, callbackQueue: queue)
  }

  /// The distance when a photo was taken, by the photo's timestamp.
  func distance(at time: CMTime) -> Distance? {
    guard time.isNumeric else { return nil }
    let (distance, latest) = readings.withLock { ($0.distance(at: time.seconds), $0.latestTime) }
    if distance == nil {
      let gap = latest.map { String(format: "%.2f s", time.seconds - $0) } ?? "never"
      log.notice("[distance] none for the photo, last measured before it: \(gap, privacy: .public)")
    }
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
    let current = readings.withLock { readings in
      if let distance { readings.add(distance, at: time) }
      return readings.distance(at: time)
    }
    guard time - lastReport >= 0.25 else { return }
    lastReport = time
    onReading?(current)
  }
}
