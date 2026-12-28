//
//  CameraAccess.swift
//  Shutterdrop
//

import AVFoundation

/// The user's permission to use the camera, as two questions, so a test can answer them.
struct CameraAccess {
  var status: @MainActor () -> AVAuthorizationStatus
  var request: @MainActor () async -> Bool

  static let device = CameraAccess(
    status: { AVCaptureDevice.authorizationStatus(for: .video) },
    request: { await AVCaptureDevice.requestAccess(for: .video) })

  /// For a camera that needs no permission.
  static let notNeeded = CameraAccess(status: { .authorized }, request: { true })
}
