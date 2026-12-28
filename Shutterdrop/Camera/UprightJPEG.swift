//
//  UprightJPEG.swift
//  Shutterdrop
//

import CoreImage
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A photo's pixels as the JPEG the app saves: turned upright and in sRGB, with the camera's
/// metadata.
///
/// The pixels are turned, rather than tagged with an orientation, because the tools that
/// read these files disagree about the tag: OpenCV applies it and Pillow does not, so one
/// file would be read two ways up. They are converted to sRGB because neither reads a colour
/// profile. Both happen on the uncompressed picture, which is then encoded once.
nonisolated struct UprightJPEG {
  static let quality = 0.95

  /// Shared because a context is costly to make and safe to use from any thread. Nothing is
  /// cached between photos, which are large.
  private static let context = CIContext(options: [.cacheIntermediates: false])

  let pixels: CVPixelBuffer
  /// Which way up the pixels are.
  let orientation: CGImagePropertyOrientation
  let metadata: [String: Any]
  let time: ShotTime
  /// To the middle of the picture, when it was measured.
  var distance: Distance?

  func data() throws -> Data {
    let upright = CIImage(cvPixelBuffer: pixels).oriented(orientation)
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let image = Self.context.createCGImage(upright, from: upright.extent,
                                                 format: .RGBA8, colorSpace: colorSpace) else {
      throw CameraSessionError.cannotEncode
    }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
      data, UTType.jpeg.identifier as CFString, 1, nil) else {
      throw CameraSessionError.cannotEncode
    }
    var properties = uprightMetadata(width: image.width, height: image.height)
    properties[kCGImageDestinationLossyCompressionQuality as String] = Self.quality
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CameraSessionError.cannotEncode }
    return data as Data
  }

  /// The camera's metadata made true of the turned picture: upright, its new size, sRGB. A
  /// time is added only where the camera wrote none, since the camera's is the exposure's.
  func uprightMetadata(width: Int, height: Int) -> [String: Any] {
    var metadata = metadata
    metadata[kCGImagePropertyOrientation as String] = CGImagePropertyOrientation.up.rawValue
    metadata[kCGImagePropertyPixelWidth as String] = width
    metadata[kCGImagePropertyPixelHeight as String] = height
    metadata[kCGImagePropertyProfileName as String] = nil

    var tiff = metadata[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
    tiff[kCGImagePropertyTIFFOrientation as String] = CGImagePropertyOrientation.up.rawValue
    if tiff[kCGImagePropertyTIFFDateTime as String] == nil {
      tiff[kCGImagePropertyTIFFDateTime as String] = time.exifDate
    }
    metadata[kCGImagePropertyTIFFDictionary as String] = tiff

    var exif = metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
    exif[kCGImagePropertyExifPixelXDimension as String] = width
    exif[kCGImagePropertyExifPixelYDimension as String] = height
    exif[kCGImagePropertyExifColorSpace as String] = 1
    if exif[kCGImagePropertyExifDateTimeOriginal as String] == nil {
      exif[kCGImagePropertyExifDateTimeOriginal as String] = time.exifDate
      exif[kCGImagePropertyExifSubsecTimeOriginal as String] = time.thousandths
      exif[kCGImagePropertyExifOffsetTimeOriginal as String] = time.exifOffset
    }
    // Only ever a distance that was measured, to the millimetre.
    exif[kCGImagePropertyExifSubjectDistance as String] = distance.map {
      ($0.meters * 1000).rounded() / 1000
    }
    metadata[kCGImagePropertyExifDictionary as String] = exif
    return metadata
  }
}
