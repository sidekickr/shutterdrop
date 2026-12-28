//
//  CameraPreviewView.swift
//  Shutterdrop
//

import AVFoundation
import os
import UIKit

/// The live picture, whole and upright in the interface, and the watch on which way the
/// device is held.
///
/// There are two angles here, for two questions. **The photo's** is the rotation
/// coordinator's horizon-level capture angle, which follows gravity; it is handed to the
/// camera. **The preview's** is worked out from the interface's orientation, so the picture
/// stays upright on the screen whether the interface turns with the device or not. The
/// coordinator has a preview angle of its own, which is not used: it follows the device even
/// when the interface is held still, and would turn the picture under the user.
final class CameraPreviewView: UIView {
  private let camera: CameraSession
  private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
  private var captureAngleObservation: NSKeyValueObservation?
  private var geometryObservation: NSKeyValueObservation?
  private let log = Logger(category: "camera")

  override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

  private var previewLayer: AVCaptureVideoPreviewLayer {
    // The layer is made from `layerClass`, so it is never another kind.
    layer as! AVCaptureVideoPreviewLayer
  }

  init(session: AVCaptureSession, camera: CameraSession) {
    self.camera = camera
    super.init(frame: .zero)
    previewLayer.session = session
    previewLayer.videoGravity = .resizeAspect
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    geometryObservation = nil
    guard let scene = window?.windowScene else { return }
    // A half turn leaves the view's size alone, so no layout follows it; the scene's
    // geometry changes all the same.
    geometryObservation = scene.observe(\.effectiveGeometry) { [weak self] _, _ in
      MainActor.assumeIsolated { self?.levelPreview() }
    }
    levelPreview()
    observeCaptureAngle()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    levelPreview()
  }

  private func observeCaptureAngle() {
    guard rotationCoordinator == nil else { return }
    let coordinator = AVCaptureDevice.RotationCoordinator(device: camera.device,
                                                          previewLayer: previewLayer)
    rotationCoordinator = coordinator
    captureAngleObservation = coordinator.observe(
      \.videoRotationAngleForHorizonLevelCapture, options: [.initial]
    ) { [camera, log] coordinator, _ in
      let angle = coordinator.videoRotationAngleForHorizonLevelCapture
      camera.horizonLevelCaptureAngle = angle
      log.notice("[orientation] captureAngle=\(Double(angle), privacy: .public)")
    }
  }

  /// Turns the preview for the interface it is in. Only on a change: every layout comes
  /// through here.
  private func levelPreview() {
    guard let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation,
          let connection = previewLayer.connection else { return }
    let angle = Self.previewAngle(for: orientation)
    guard connection.videoRotationAngle != angle,
          connection.isVideoRotationAngleSupported(angle) else { return }
    connection.videoRotationAngle = angle
  }

  /// How far the back camera's picture is turned, in degrees clockwise, to be upright in an
  /// interface of this orientation. An unknown one is taken as portrait.
  nonisolated static func previewAngle(for orientation: UIInterfaceOrientation) -> CGFloat {
    switch orientation {
    case .portraitUpsideDown: 270
    case .landscapeRight: 0
    case .landscapeLeft: 180
    default: 90
    }
  }
}
