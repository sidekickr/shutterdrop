//
//  DistanceMeterTests.swift
//  ShutterdropTests
//
//  Pins what the meter makes of the depth maps a camera sends, with maps made here.
//

import AVFoundation
import ImageIO
import os
import Testing
@testable import Shutterdrop

@Suite struct DistanceMeterTests {
  private let meter = DistanceMeter()
  private let told = OSAllocatedUnfairLock<[Distance?]>(initialState: [])

  init() {
    meter.listen { [told] distance in told.withLock { $0.append(distance) } }
  }

  private static func time(_ seconds: Double) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 10_000)
  }

  /// Sends the meter a map that has the same distance everywhere.
  private func send(_ meters: Float32, at seconds: Double,
                    as type: OSType = kCVPixelFormatType_DepthFloat16) throws {
    let width = 320, height = 240
    let isDisparity = [kCVPixelFormatType_DisparityFloat16, kCVPixelFormatType_DisparityFloat32].contains(type)
    let isHalf = [kCVPixelFormatType_DepthFloat16, kCVPixelFormatType_DisparityFloat16].contains(type)
    let value = isDisparity ? 1 / meters : meters
    let point = isHalf ? withUnsafeBytes(of: Float16(value)) { Data($0) }
                       : withUnsafeBytes(of: value) { Data($0) }
    var points = Data(capacity: point.count * width * height)
    for _ in 0..<(width * height) { points.append(point) }
    let map = try AVDepthData(fromDictionaryRepresentation: [
      kCGImageAuxiliaryDataInfoData: points,
      kCGImageAuxiliaryDataInfoDataDescription: [
        kCGImagePropertyPixelFormat: type, kCGImagePropertyWidth: width,
        kCGImagePropertyHeight: height, kCGImagePropertyBytesPerRow: width * point.count,
      ],
    ])
    meter.depthDataOutput(meter.output, didOutput: map, timestamp: Self.time(seconds),
                          connection: AVCaptureConnection(inputPorts: [], output: meter.output))
  }

  /// A camera may send depth or its inverse, in either precision.
  @Test(arguments: [kCVPixelFormatType_DepthFloat16, kCVPixelFormatType_DepthFloat32,
                    kCVPixelFormatType_DisparityFloat16, kCVPixelFormatType_DisparityFloat32])
  func everyKindOfMapIsInMetres(type: OSType) throws {
    try send(0.2845, at: 10, as: type)
    #expect(meter.distance(at: Self.time(10))?.fileNamePart == "11.2in")
  }

  /// The distance measured a moment before is not the photo's.
  @Test func aPhotoTakenWhenNothingWasMeasuredHasNoDistance() throws {
    try send(0.2845, at: 10)
    try send(.nan, at: 10.03)
    #expect(meter.distance(at: Self.time(10)) != nil)
    #expect(meter.distance(at: Self.time(10.03)) == nil)
    #expect(meter.distance(at: .invalid) == nil)
  }

  /// Of thirty maps in a second, the screen is told four times, holes included.
  @Test func theScreenIsToldAFewTimesASecond() throws {
    for frame in 0..<30 { try send(frame < 10 ? 0.2845 : .nan, at: 10 + Double(frame) / 30) }
    #expect(told.withLock { $0.map(\.?.fileNamePart) } == ["11.2in", "11.2in", nil, nil])
  }
}
