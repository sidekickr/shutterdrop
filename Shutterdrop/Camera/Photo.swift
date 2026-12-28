//
//  Photo.swift
//  Shutterdrop
//

import Foundation

/// A photo taken and ready to be saved.
nonisolated struct Photo: Sendable {
  let jpeg: Data
  let time: ShotTime
  /// To the middle of the picture. Nil when it was not measured.
  let distance: Distance?

  /// `yyyyMMdd_HHmmss_SSS_11.2in.jpg`, or without the distance when there is none.
  var fileName: String {
    let parts = [time.fileNamePart, distance?.fileNamePart].compactMap(\.self)
    return parts.joined(separator: "_") + ".jpg"
  }
}
