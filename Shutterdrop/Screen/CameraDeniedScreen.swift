//
//  CameraDeniedScreen.swift
//  Shutterdrop
//

import SwiftUI
import UIKit

/// The whole screen when the app may not use the camera: what happened and, when the user
/// can change it, the way to.
struct CameraDeniedScreen: View {
  let canOpenSettings: Bool

  @Environment(\.openURL) private var openURL

  var body: some View {
    ContentUnavailableView {
      Label {
        Text("Shutterdrop can’t use the camera", comment: "Title when camera access is off")
      } icon: {
        Image(systemName: "camera.fill")
      }
    } description: {
      if canOpenSettings {
        Text("Turn on Camera for Shutterdrop in Settings to take photos.",
             comment: "How to give camera access")
      } else {
        Text("Camera access is turned off on this device.",
             comment: "When a device restriction forbids the camera")
      }
    } actions: {
      if canOpenSettings, let settings = URL(string: UIApplication.openSettingsURLString) {
        Button { openURL(settings) } label: {
          Text("Open Settings", comment: "A button")
        }
        .buttonStyle(.borderedProminent)
      }
    }
  }
}

#Preview("Denied") { CameraDeniedScreen(canOpenSettings: true) }
#Preview("Restricted") { CameraDeniedScreen(canOpenSettings: false) }
