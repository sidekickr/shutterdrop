//
//  CameraSessionError.swift
//  Shutterdrop
//

import Foundation

/// Why the camera could not be set up, a torch lit, or a photo taken.
enum CameraSessionError: Error {
  case noCamera
  case cameraInput(any Error)
  case cannotAddInput
  case cannotAddPhotoOutput
  case torchUnavailable
  case notRunning
  case noPixelFormat
  case noPixels
  case cannotEncode
  case stopped
}

extension CameraSessionError: LocalizedError {
  var errorDescription: String? {
    switch self {
    case .noCamera:
      String(localized: "This device has no back camera.",
             comment: "Shown in place of the camera")
    case .cameraInput(let error):
      String(localized: "The camera could not be opened. \(error.localizedDescription)",
             comment: "Shown in place of the camera; the placeholder is the system's reason, a whole sentence")
    case .cannotAddInput, .cannotAddPhotoOutput:
      String(localized: "The camera could not be set up for photos.",
             comment: "Shown in place of the camera")
    case .torchUnavailable:
      String(localized: "The flashlight is not available. The device may be too warm.",
             comment: "Shown when the flashlight could not be turned on")
    case .notRunning:
      String(localized: "The camera is not running.",
             comment: "Why a photo was not taken")
    case .noPixelFormat, .noPixels:
      String(localized: "The camera gave no picture.",
             comment: "Why a photo was not taken")
    case .cannotEncode:
      String(localized: "The picture could not be turned into a JPEG.",
             comment: "Why a photo was not taken")
    case .stopped:
      String(localized: "The camera stopped before the photo was finished.",
             comment: "Why a photo was not taken")
    }
  }
}
