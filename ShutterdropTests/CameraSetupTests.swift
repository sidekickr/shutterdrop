//
//  CameraSetupTests.swift
//  ShutterdropTests
//
//  Pins the choices made in setting the camera up, which no simulator can run.
//

import AVFoundation
import Testing
import UIKit
@testable import Shutterdrop

@Suite struct CameraSetupTests {
  /// The largest by its pixels, wherever it is in the list.
  @Test func theLargestPhotoIsChosen() {
    let sizes = [CMVideoDimensions(width: 4032, height: 3024),
                 CMVideoDimensions(width: 8064, height: 6048),
                 CMVideoDimensions(width: 5712, height: 4284)]
    #expect(CameraSession.largest(of: sizes)?.width == 8064)
    #expect(CameraSession.largest(of: []) == nil)
  }

  /// The camera's own format before BGRA, and either before one the app does not know.
  @Test func theCamerasOwnFormatIsPreferred() {
    let own = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
    let bgra = kCVPixelFormatType_32BGRA
    let unknown = kCVPixelFormatType_420YpCbCr10BiPlanarFullRange
    #expect(CameraSession.pixelFormat(from: [bgra, unknown, own]) == own)
    #expect(CameraSession.pixelFormat(from: [unknown, bgra]) == bgra)
    #expect(CameraSession.pixelFormat(from: [unknown]) == unknown)
    #expect(CameraSession.pixelFormat(from: []) == nil)
  }

  @Test(arguments: [(.portrait, 90), (.landscapeRight, 0), (.portraitUpsideDown, 270),
                    (.landscapeLeft, 180), (.unknown, 90)] as [(UIInterfaceOrientation, CGFloat)])
  func thePreviewFollowsTheInterface(orientation: UIInterfaceOrientation, angle: CGFloat) {
    #expect(CameraPreviewView.previewAngle(for: orientation) == angle)
  }

  @Test func theControlsStandBesideAWideWindow() {
    #expect(!CameraScreen.isWide(CGSize(width: 402, height: 874)))
    #expect(CameraScreen.isWide(CGSize(width: 1210, height: 834)))
  }
}
