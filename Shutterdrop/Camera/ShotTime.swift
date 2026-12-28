//
//  ShotTime.swift
//  Shutterdrop
//

import Foundation

/// The moment the shutter was pressed, to the millisecond, in the time zone the device was
/// in: what a photo's name starts with, and its metadata's time when the camera gives none.
nonisolated struct ShotTime: Equatable, Sendable {
  let milliseconds: Int64
  let timeZone: TimeZone

  init(_ date: Date, in timeZone: TimeZone) {
    milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded())
    self.timeZone = timeZone
  }

  static var now: ShotTime { ShotTime(.now, in: .current) }

  /// `yyyyMMdd_HHmmss_SSS`, in local time.
  var fileNamePart: String {
    "\(formatted("yyyyMMdd_HHmmss"))_\(thousandths)"
  }

  /// `yyyy:MM:dd HH:mm:ss`, as Exif writes a time.
  var exifDate: String { formatted("yyyy:MM:dd HH:mm:ss") }

  /// The three digits after the second.
  var thousandths: String {
    let digits = String(milliseconds % 1000)
    return String(repeating: "0", count: 3 - digits.count) + digits
  }

  /// The time zone as Exif writes it: `+01:00`.
  var exifOffset: String { formatted("xxx") }

  private func formatted(_ format: String) -> String {
    // The fixed locale keeps the digits and the calendar the same whatever the device's
    // region is.
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = timeZone
    formatter.dateFormat = format
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(milliseconds / 1000)))
  }
}
