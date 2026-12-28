//
//  DistanceReadings.swift
//  Shutterdrop
//

import Foundation

/// What the latest depth maps said and when, to find what belongs to a photo. A photo arrives
/// some time after it was taken, when the camera may be pointing elsewhere.
///
/// A map that gave no distance is remembered as well: a photo taken then has none, whatever
/// was measured just before or after.
nonisolated struct DistanceReadings {
  /// How long readings are kept, in seconds: longer than a photo takes to arrive.
  static let span: TimeInterval = 10
  /// How far from the photo's moment a map may be and still speak for it. No map comes with the
  /// photo itself: on an iPhone 16 Pro the nearest was four or five frames before it, 0.13 to
  /// 0.17 s at 30 a second, as if depth paused for the photo. This leaves room for the slower
  /// frames of a dim room.
  static let tolerance: TimeInterval = 0.5

  private var readings: [(time: TimeInterval, distance: Distance?)] = []

  /// Times are the capture session's, and come in order.
  mutating func add(_ distance: Distance?, at time: TimeInterval) {
    readings.removeAll { $0.time < time - Self.span }
    readings.append((time, distance))
  }

  /// How long after `time` the map nearest to it came, negative for before; nil without any.
  func gap(at time: TimeInterval) -> TimeInterval? {
    nearest(to: time).map { $0.time - time }
  }

  /// What the map nearest to `time` said, or nil when none is near enough.
  func distance(at time: TimeInterval) -> Distance? {
    guard let nearest = nearest(to: time), abs(nearest.time - time) <= Self.tolerance else { return nil }
    return nearest.distance
  }

  private func nearest(to time: TimeInterval) -> (time: TimeInterval, distance: Distance?)? {
    readings.min { abs($0.time - time) < abs($1.time - time) }
  }
}
