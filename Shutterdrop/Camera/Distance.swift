//
//  Distance.swift
//  Shutterdrop
//

import CoreVideo
import Foundation

/// How far the camera is from what is in the middle of the picture. To a tenth of an inch
/// everywhere it is shown, which is as steady as a hand holds it.
nonisolated struct Distance: Equatable, Sendable {
  let meters: Double

  var inches: Double { meters / 0.0254 }

  /// As a file's name has it: `11.2in`.
  var fileNamePart: String { String(format: "%.1fin", inches) }

  init(meters: Double) {
    self.meters = meters
  }

  /// Reads the middle of a depth map in metres (`DepthFloat32`): the median of a small square,
  /// so that no one point decides. Nil when most of the square has no value, as on something
  /// that shines, or too near or far to be measured.
  init?(middleOf map: CVPixelBuffer) {
    guard CVPixelBufferGetPixelFormatType(map) == kCVPixelFormatType_DepthFloat32 else { return nil }
    CVPixelBufferLockBaseAddress(map, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(map) else { return nil }
    let width = CVPixelBufferGetWidth(map), height = CVPixelBufferGetHeight(map)
    let rowBytes = CVPixelBufferGetBytesPerRow(map)

    // About a fiftieth of the picture's width, whatever the map's size.
    let reach = max(2, width / 100)
    guard width > 2 * reach, height > 2 * reach else { return nil }
    var values: [Float32] = []
    for y in (height / 2 - reach)...(height / 2 + reach) {
      let row = (base + y * rowBytes).assumingMemoryBound(to: Float32.self)
      for x in (width / 2 - reach)...(width / 2 + reach) where row[x].isFinite && row[x] > 0 {
        values.append(row[x])
      }
    }
    let side = 2 * reach + 1
    guard values.count * 2 > side * side else { return nil }
    meters = Double(values.sorted()[values.count / 2])
  }
}
