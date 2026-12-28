//
//  CameraStatus.swift
//  Shutterdrop
//

/// What the screen knows of the camera.
enum CameraStatus: Equatable {
  case starting
  case running
  /// Taken away for now; the words say why.
  case interrupted(String)
  /// Stopped, or never set up; the words say why.
  case failed(String)
  /// Not allowed. The user can change that in Settings, unless the device forbids it.
  case denied(canOpenSettings: Bool)
}
