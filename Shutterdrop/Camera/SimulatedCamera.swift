//
//  SimulatedCamera.swift
//  Shutterdrop
//

#if targetEnvironment(simulator)
import UIKit

/// A stand-in for the camera on the simulator, which has none, so the rest of the app can be
/// used there: it shows a test card and takes photos of it.
///
/// Its pictures come out of a sensor on its side, as a real camera's do, and go through the
/// same encoder. A photo that comes out with its arrow pointing up was turned as it should
/// have been.
///
/// Launched with `-simulatedPicture <path>`, it shows that picture in place of the card, for
/// screenshots. The picture is upright and three wide to four high, as a photo is.
final class SimulatedCamera: PhotoCamera {
  var onEvent: (@MainActor (CameraEvent) -> Void)?
  let hasTorch = true
  let measuresDistance = true

  private static let sensorSize = CGSize(width: 4032, height: 3024)
  private static let distance = Distance(meters: 0.3048)
  private static let picture = UserDefaults.standard.string(forKey: "simulatedPicture")
    .flatMap(UIImage.init(contentsOfFile:))
  private var photoCount = 0
  private var measuring: Task<Void, any Error>?

  func start() {
    onEvent?(.running)
    measuring?.cancel()
    measuring = Task { [weak self] in
      while true {
        self?.onEvent?(.distance(Self.distance))
        try await Task.sleep(for: .milliseconds(250))
      }
    }
  }

  func stop() { measuring?.cancel() }
  func setTorch(on: Bool) throws {}

  func capturePhoto(at time: ShotTime,
                    willCapture: @escaping @MainActor @Sendable () -> Void) async throws -> Photo {
    willCapture()
    try await Task.sleep(for: .milliseconds(300))
    photoCount += 1
    guard let pixels = Self.sensorPixels(number: photoCount) else {
      throw CameraSessionError.noPixels
    }
    let jpeg = try UprightJPEG(pixels: pixels, orientation: .right, metadata: [:], time: time,
                               distance: Self.distance).data()
    return Photo(jpeg: jpeg, time: time, distance: Self.distance)
  }

  func makePreview() -> UIView {
    let view = UIImageView(image: Self.picture ?? Self.testCard(size: CGSize(width: 768, height: 1024), number: nil))
    view.contentMode = .scaleAspectFit
    return view
  }

  /// A card with an arrow pointing up, and a photo's number when it has one.
  private static func testCard(size: CGSize, number: Int?) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.systemTeal.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      let center = NSMutableParagraphStyle()
      center.alignment = .center
      let text = number.map { "↑\n\($0)" } ?? "↑"
      let fontSize = size.width / 3
      (text as NSString).draw(
        in: CGRect(x: 0, y: size.height / 2 - fontSize, width: size.width, height: fontSize * 3),
        withAttributes: [.font: UIFont.boldSystemFont(ofSize: fontSize),
                         .foregroundColor: UIColor.white, .paragraphStyle: center])
    }
  }

  /// The upright picture as a sensor on its side sees it: turned a quarter anticlockwise, so
  /// that a quarter clockwise puts it right.
  private static func sensorPixels(number: Int) -> CVPixelBuffer? {
    let upright = CGSize(width: sensorSize.height, height: sensorSize.width)
    guard let picture = (picture ?? testCard(size: upright, number: number)).cgImage else { return nil }
    var pixels: CVPixelBuffer?
    CVPixelBufferCreate(nil, Int(sensorSize.width), Int(sensorSize.height),
                        kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixels)
    guard let pixels, let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    CVPixelBufferLockBaseAddress(pixels, [])
    defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
    guard let context = CGContext(
      data: CVPixelBufferGetBaseAddress(pixels), width: Int(sensorSize.width),
      height: Int(sensorSize.height), bitsPerComponent: 8,
      bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: sRGB,
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    ) else { return nil }
    // The context's y axis points up, where a positive angle is anticlockwise.
    context.translateBy(x: sensorSize.width, y: 0)
    context.rotate(by: .pi / 2)
    context.draw(picture, in: CGRect(origin: .zero, size: upright))
    return pixels
  }
}
#endif
