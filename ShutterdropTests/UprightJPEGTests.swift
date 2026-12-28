//
//  UprightJPEGTests.swift
//  ShutterdropTests
//
//  Pins that a photo's pixels are turned, whatever way up the camera gave them, that its colours
//  are sRGB, and that its metadata says so.
//

import CoreImage
import ImageIO
import Testing
@testable import Shutterdrop

@Suite struct UprightJPEGTests {
  private let time = ShotTime(Date(timeIntervalSince1970: 1_798_460_640.123),
                              in: TimeZone(identifier: "Europe/Berlin")!)

  private enum Corner: Equatable { case red, green, blue, white, other }

  /// An upright scene, 60 wide and 40 high, red at the top left, green at the top right, blue
  /// at the bottom left and white at the bottom right, as a sensor sees it when the picture
  /// needs `orientation` to be upright. Each pixel is worked out from the Exif definition of
  /// the tag, which says which side of the scene the file's first row and column are.
  private func pixels(needing orientation: CGImagePropertyOrientation) throws -> CVPixelBuffer {
    let isOnItsSide = orientation == .right || orientation == .left
    let width = isOnItsSide ? 40 : 60, height = isOnItsSide ? 60 : 40
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
    let pixels = try #require(buffer)
    CVBufferSetAttachment(pixels, kCVImageBufferCGColorSpaceKey,
                          try #require(CGColorSpace(name: CGColorSpace.sRGB)), .shouldPropagate)
    CVPixelBufferLockBaseAddress(pixels, [])
    defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
    let bytes = try #require(CVPixelBufferGetBaseAddress(pixels)).assumingMemoryBound(to: UInt8.self)
    for row in 0..<height {
      for column in 0..<width {
        let (x, y): (Int, Int) = switch orientation {
        case .right: (59 - row, column)          // first row: the right side; first column: the top
        case .down: (59 - column, 39 - row)      // first row: the bottom; first column: the right side
        case .left: (row, 39 - column)           // first row: the left side; first column: the bottom
        default: (column, row)
        }
        let blueGreenRed: [UInt8] = switch (x < 30, y < 20) {
        case (true, true): [0, 0, 255]
        case (false, true): [0, 255, 0]
        case (true, false): [255, 0, 0]
        case (false, false): [255, 255, 255]
        }
        let pixel = bytes + row * CVPixelBufferGetBytesPerRow(pixels) + column * 4
        for (channel, value) in (blueGreenRed + [255]).enumerated() { pixel[channel] = value }
      }
    }
    return pixels
  }

  private func buffer(of image: CIImage, colorSpace name: CFString) throws -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, Int(image.extent.width), Int(image.extent.height),
                        kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
    let pixels = try #require(buffer)
    let space = try #require(CGColorSpace(name: name))
    CVBufferSetAttachment(pixels, kCVImageBufferCGColorSpaceKey, space, .shouldPropagate)
    let origin = image.extent.origin
    CIContext().render(image.transformed(by: .init(translationX: -origin.x, y: -origin.y)),
                       to: pixels, bounds: CGRect(origin: .zero, size: image.extent.size),
                       colorSpace: space)
    return pixels
  }

  /// The file's own pixels, as a reader sees them that takes no notice of the orientation tag.
  private func decode(_ jpeg: Data) throws -> (size: CGSize, at: (Int, Int) -> [Int], properties: [String: Any]) {
    let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
    let width = image.width, height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    let context = try #require(CGContext(
      data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
      space: image.colorSpace!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let raw = bytes
    return (CGSize(width: width, height: height),
            { x, y in (0..<3).map { Int(raw[(y * width + x) * 4 + $0]) } }, properties)
  }

  private func corner(_ rgb: [Int]) -> Corner {
    switch rgb.map({ $0 > 200 ? 1 : $0 < 55 ? 0 : 9 }) {
    case [1, 0, 0]: .red
    case [0, 1, 0]: .green
    case [0, 0, 1]: .blue
    case [1, 1, 1]: .white
    default: .other
    }
  }

  @Test(arguments: [CGImagePropertyOrientation.up, .right, .down, .left])
  func thePixelsComeOutUpright(orientation: CGImagePropertyOrientation) throws {
    let jpeg = try UprightJPEG(pixels: pixels(needing: orientation), orientation: orientation,
                               metadata: [:], time: time, distance: nil).data()
    let photo = try decode(jpeg)
    #expect(photo.size == CGSize(width: 60, height: 40))
    #expect(corner(photo.at(8, 6)) == .red)
    #expect(corner(photo.at(52, 6)) == .green)
    #expect(corner(photo.at(8, 34)) == .blue)
    #expect(corner(photo.at(52, 34)) == .white)
    #expect(photo.properties[kCGImagePropertyOrientation as String] as? Int == 1)
  }

  /// The rotation coordinator's four angles, as the orientation each one means.
  @Test(arguments: [(0, .up), (90, .right), (180, .down), (270, .left)]
        as [(CGFloat, CGImagePropertyOrientation)])
  func anAngleIsAnOrientation(angle: CGFloat, orientation: CGImagePropertyOrientation) {
    #expect(CGImagePropertyOrientation(horizonLevelAngle: angle) == orientation)
  }

  /// The numbers in the file are the sRGB ones: a Display P3 colour is changed to them, not
  /// left for a reader to work out from a profile.
  @Test func wideColourBecomesSRGB() throws {
    let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
    let color = try #require(CIColor(red: 0.6, green: 0.4, blue: 0.3, colorSpace: p3))
    let expected = try #require(CGColor(colorSpace: p3, components: [0.6, 0.4, 0.3, 1])?
      .converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?
      .components).prefix(3).map { Int(($0 * 255).rounded()) }
    let scene = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 32))
    let jpeg = try UprightJPEG(pixels: buffer(of: scene, colorSpace: CGColorSpace.displayP3),
                               orientation: .up, metadata: [:], time: time, distance: nil).data()
    let photo = try decode(jpeg)
    for (got, wanted) in zip(photo.at(16, 16), expected) {
      #expect(abs(got - wanted) <= 3, "\(photo.at(16, 16)) is not \(expected)")
    }
    #expect(expected[0] > 158, "the colour should differ between the two spaces")
    #expect((photo.properties[kCGImagePropertyProfileName as String] as? String)?.contains("sRGB") == true)
  }

  /// The camera's exposure is kept. What turning the picture made untrue is put right, and so
  /// is the time it was taken, which the camera gives as when the photo was ready.
  @Test func theCamerasMetadataIsKept() throws {
    let metadata: [String: Any] = [
      kCGImagePropertyOrientation as String: 6,
      kCGImagePropertyExifDictionary as String: [
        kCGImagePropertyExifExposureTime as String: 0.01,
        kCGImagePropertyExifDateTimeOriginal as String: "2026:12:28 13:24:01",
        kCGImagePropertyExifSubsecTimeOriginal as String: "362",
      ],
      kCGImagePropertyTIFFDictionary as String: [
        kCGImagePropertyTIFFModel as String: "iPhone 16 Pro",
        kCGImagePropertyTIFFOrientation as String: 6,
      ],
    ]
    let jpeg = try UprightJPEG(pixels: pixels(needing: .right), orientation: .right,
                               metadata: metadata, time: time, distance: nil).data()
    let properties = try decode(jpeg).properties
    let exif = try #require(properties[kCGImagePropertyExifDictionary as String] as? [String: Any])
    let tiff = try #require(properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any])
    #expect(exif[kCGImagePropertyExifExposureTime as String] as? Double == 0.01)
    #expect(exif[kCGImagePropertyExifDateTimeOriginal as String] as? String == "2026:12:28 13:24:00")
    #expect(exif[kCGImagePropertyExifSubsecTimeOriginal as String] as? String == "123")
    #expect(exif[kCGImagePropertyExifPixelXDimension as String] as? Int == 60)
    #expect(exif[kCGImagePropertyExifPixelYDimension as String] as? Int == 40)
    #expect(tiff[kCGImagePropertyTIFFModel as String] as? String == "iPhone 16 Pro")
    #expect(properties[kCGImagePropertyOrientation as String] as? Int == 1)
    #expect(tiff[kCGImagePropertyTIFFOrientation as String] as? Int == 1)
  }

  /// The distance is in the standard field, in metres; without one there is no field, whatever
  /// the camera wrote.
  @Test(arguments: [Distance(meters: 0.28449), nil])
  func theDistanceIsInTheMetadata(distance: Distance?) throws {
    let metadata: [String: Any] = [
      kCGImagePropertyExifDictionary as String: [kCGImagePropertyExifSubjectDistance as String: 7.0]
    ]
    let jpeg = try UprightJPEG(pixels: pixels(needing: .up), orientation: .up, metadata: metadata,
                               time: time, distance: distance).data()
    let exif = try #require(try decode(jpeg).properties[kCGImagePropertyExifDictionary as String]
                            as? [String: Any])
    let written = exif[kCGImagePropertyExifSubjectDistance as String] as? Double
    #expect(written == (distance == nil ? nil : 0.284))
  }

  /// Without a time from the camera, the shutter's is written.
  @Test func aMissingTimeIsTheShutters() throws {
    let jpeg = try UprightJPEG(pixels: pixels(needing: .up), orientation: .up, metadata: [:],
                               time: time, distance: nil).data()
    let exif = try #require(try decode(jpeg).properties[kCGImagePropertyExifDictionary as String]
                            as? [String: Any])
    #expect(exif[kCGImagePropertyExifDateTimeOriginal as String] as? String == "2026:12:28 13:24:00")
    #expect(exif[kCGImagePropertyExifSubsecTimeOriginal as String] as? String == "123")
    #expect(exif[kCGImagePropertyExifOffsetTimeOriginal as String] as? String == "+01:00")
  }
}
