//
//  DistanceReadings.swift
//  Shutterdrop
//

import Foundation

/// The distances measured lately and when, to find the one that belongs to a photo. A photo
/// arrives some time after it was taken, when the camera may be pointing elsewhere.
nonisolated struct DistanceReadings {
  /// How long readings are kept, in seconds: longer than a photo takes to arrive.
  static let span: TimeInterval = 10
  /// How far from the photo's moment a reading may be and still be its distance.
  static let tolerance: TimeInterval = 0.25

  private var readings: [(time: TimeInterval, distance: Distance)] = []

  var latestTime: TimeInterval? { readings.last?.time }

  /// Times are the capture session's, and come in order.
  mutating func add(_ distance: Distance, at time: TimeInterval) {
    readings.removeAll { $0.time < time - Self.span }
    readings.append((time, distance))
  }

  /// The reading nearest to `time`, or nil when none is near enough.
  func distance(at time: TimeInterval) -> Distance? {
    readings
      .filter { abs($0.time - time) <= Self.tolerance }
      .min { abs($0.time - time) < abs($1.time - time) }?
      .distance
  }
}
