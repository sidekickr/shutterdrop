//
//  ShotTimeTests.swift
//  ShutterdropTests
//
//  Pins what a photo is called, and the time in its metadata.
//

import Foundation
import Testing
@testable import Shutterdrop

@Suite struct ShotTimeTests {
  private let berlin = TimeZone(identifier: "Europe/Berlin")!

  /// Local time, to the millisecond, with the zeros kept.
  @Test(arguments: [
    (1_798_460_640.123, "20261228_132400_123.jpg"),
    (1_798_460_640.007, "20261228_132400_007.jpg"),
    (1_798_460_640.0, "20261228_132400_000.jpg"),
    (1_798_460_640.9996, "20261228_132401_000.jpg"),
  ])
  func theNameIsTheLocalTime(seconds: TimeInterval, name: String) {
    #expect(ShotTime(Date(timeIntervalSince1970: seconds), in: berlin).fileName == name)
  }

  @Test func exifHasItsOwnWayOfWritingIt() {
    let time = ShotTime(Date(timeIntervalSince1970: 1_798_460_640.123), in: berlin)
    #expect(time.exifDate == "2026:12:28 13:24:00")
    #expect(time.thousandths == "123")
    #expect(time.exifOffset == "+01:00")
  }
}
