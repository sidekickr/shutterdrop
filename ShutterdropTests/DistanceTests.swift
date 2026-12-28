//
//  DistanceTests.swift
//  ShutterdropTests
//
//  Pins which distance is read from a depth map, which one belongs to a photo, and how it is
//  written.
//

import CoreVideo
import Foundation
import Testing
@testable import Shutterdrop

@Suite struct DistanceTests {
  // MARK: - Reading a depth map

  /// A map in metres, by its points' places from the middle.
  private func map(width: Int = 322, height: Int = 240, format: OSType = kCVPixelFormatType_DepthFloat32,
                   value: (_ dx: Int, _ dy: Int) -> Float32) throws -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    // Rows longer than their points, as a camera's can be.
    CVPixelBufferCreate(nil, width, height, format,
                        [kCVPixelBufferBytesPerRowAlignmentKey: 256] as CFDictionary, &buffer)
    let map = try #require(buffer)
    CVPixelBufferLockBaseAddress(map, [])
    defer { CVPixelBufferUnlockBaseAddress(map, []) }
    let base = try #require(CVPixelBufferGetBaseAddress(map))
    for y in 0..<height {
      let row = (base + y * CVPixelBufferGetBytesPerRow(map)).assumingMemoryBound(to: Float32.self)
      for x in 0..<width { row[x] = value(x - width / 2, y - height / 2) }
    }
    return map
  }

  @Test func theMiddleIsRead() throws {
    let map = try map { dx, dy in abs(dx) <= 3 && abs(dy) <= 3 ? 0.25 : 2 }
    #expect(CVPixelBufferGetBytesPerRow(map) > 322 * 4, "the rows should be padded")
    #expect(Distance(middleOf: map) == Distance(meters: 0.25))
  }

  /// Points without a value, or with one far from the rest, don't change it.
  @Test(arguments: [Float32.nan, .infinity, 0, -1, 9])
  func aFewBadPointsAreIgnored(bad: Float32) throws {
    let map = try map { dx, _ in dx < -1 ? bad : 0.25 }
    #expect(Distance(middleOf: map) == Distance(meters: 0.25))
  }

  /// Too little was measured to say.
  @Test(arguments: [Float32.nan, .infinity, 0])
  func mostlyHolesIsNoDistance(hole: Float32) throws {
    let map = try map { dx, _ in dx < 1 ? hole : 0.25 }
    #expect(Distance(middleOf: map) == nil)
  }

  @Test func aMapThatCantBeReadIsNoDistance() throws {
    #expect(Distance(middleOf: try map(width: 4, height: 4) { _, _ in 0.25 }) == nil)
    #expect(Distance(middleOf: try map(format: kCVPixelFormatType_DisparityFloat32) { _, _ in 4 }) == nil)
  }

  // MARK: - The photo's own

  @Test func thePhotoGetsTheReadingNearestToIt() {
    var readings = DistanceReadings()
    for (time, meters) in [(10.0, 0.1), (10.1, 0.2), (10.2, 0.3), (12, 0.9)] {
      readings.add(Distance(meters: meters), at: time)
    }
    #expect(readings.distance(at: 10.11) == Distance(meters: 0.2))
    #expect(readings.distance(at: 10.16) == Distance(meters: 0.3))
    #expect(readings.distance(at: 9.95) == Distance(meters: 0.1))
  }

  /// No map comes with the photo itself: the nearest is five frames before it, at thirty frames
  /// a second or at fifteen.
  @Test(arguments: [0.167, 0.334])
  func aPhotoGetsTheReadingFromJustBeforeIt(gap: TimeInterval) {
    var readings = DistanceReadings()
    readings.add(Distance(meters: 0.1), at: 10 - 0.033)
    readings.add(Distance(meters: 0.2), at: 10)
    readings.add(Distance(meters: 0.9), at: 11.2)
    #expect(readings.distance(at: 10 + gap) == Distance(meters: 0.2))
  }

  /// The camera is lowered once the photo is taken, and depth comes back only then: nearer in
  /// time than the last map before the photo, but not the photo's.
  @Test(arguments: [(0.3, Distance(meters: 0.2)), (0.45, nil)] as [(TimeInterval, Distance?)])
  func aReadingFromAfterThePhotoIsNotItsDistance(gap: TimeInterval, expected: Distance?) {
    var readings = DistanceReadings()
    readings.add(Distance(meters: 0.2), at: 10)
    readings.add(Distance(meters: 0.9), at: 10 + gap + 0.2)
    #expect(readings.distance(at: 10 + gap) == expected)
  }

  /// None is better than one from another moment.
  @Test func aReadingFromAnotherMomentIsNotThePhotos() {
    var readings = DistanceReadings()
    #expect(readings.distance(at: 10) == nil)
    readings.add(Distance(meters: 0.1), at: 10)
    #expect(readings.distance(at: 10.4) == nil)
    #expect(readings.distance(at: 9.85) == nil)
  }

  /// A map with no distance speaks for its moment as much as any other.
  @Test func aPhotoTakenWhenNothingWasMeasuredHasNoDistance() {
    var readings = DistanceReadings()
    readings.add(Distance(meters: 0.1), at: 10)
    readings.add(nil, at: 10.03)
    readings.add(Distance(meters: 0.2), at: 10.06)
    #expect(readings.distance(at: 10.01) == Distance(meters: 0.1))
    #expect(readings.distance(at: 10.031) == nil)
    #expect(readings.distance(at: 10.05) == Distance(meters: 0.2))
  }

  /// Signed, so that the log tells a map before the photo from one after it. The map that
  /// speaks for the photo comes before a nearer one that does not.
  @Test func theGapIsToTheMapThatCounts() throws {
    var readings = DistanceReadings()
    #expect(readings.gap(at: 10) == nil)
    for time in [8.0, 10, 14] { readings.add(nil, at: time) }
    #expect(try #require(readings.gap(at: 11)) == -1)
    #expect(try #require(readings.gap(at: 13)) == 1)
    readings.add(nil, at: 14.5)
    #expect(abs(try #require(readings.gap(at: 14.3)) - -0.3) < 0.001)
  }

  @Test func readingsAreKeptForAWhile() {
    var readings = DistanceReadings()
    readings.add(Distance(meters: 0.1), at: 10)
    readings.add(Distance(meters: 0.2), at: 19)
    #expect(readings.distance(at: 10) == Distance(meters: 0.1))
    readings.add(Distance(meters: 0.3), at: 21)
    #expect(readings.distance(at: 10) == nil)
    #expect(readings.distance(at: 19) == Distance(meters: 0.2))
  }

  // MARK: - How it is written

  @Test func aPhotosNameEndsWithItsDistance() throws {
    let time = ShotTime(Date(timeIntervalSince1970: 1_798_460_640.123),
                        in: try #require(TimeZone(identifier: "Europe/Berlin")))
    func name(_ distance: Distance?) -> String {
      Photo(jpeg: Data(), time: time, distance: distance).fileName
    }
    #expect(name(Distance(meters: 0.2845)) == "20261228_132400_123_11.2in.jpg")
    #expect(name(Distance(meters: 0.3048)) == "20261228_132400_123_12.0in.jpg")
    #expect(name(nil) == "20261228_132400_123.jpg")
  }

  @Test func theReadoutIsInInches() {
    let distance = Distance(meters: 0.2845)
    let american = Locale(identifier: "en_US"), german = Locale(identifier: "de_DE")
    #expect(DistanceReadout.words(for: distance, width: .abbreviated, locale: american) == "11.2 in")
    #expect(DistanceReadout.words(for: distance, width: .wide, locale: american) == "11.2 inches")
    #expect(DistanceReadout.words(for: distance, width: .wide, locale: german) == "11,2 Zoll")
  }
}
