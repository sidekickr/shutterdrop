//
//  CameraEvent.swift
//  Shutterdrop
//

import AVFoundation

/// What happens to a camera without being asked for.
enum CameraEvent: Equatable, Sendable {
  /// The camera is running and can take a photo.
  case running
  /// The system has taken the camera away for now, and says why when it can.
  case interrupted(AVCaptureSession.InterruptionReason?)
  /// The camera stopped and will not come back by itself.
  case failed(String)
  /// The torch went on or out, asked to or not: a warm device puts it out by itself.
  case torch(isOn: Bool)
  /// The distance to the middle of the picture, a few times a second. Nil when it can't be
  /// measured.
  case distance(Distance?)
}
