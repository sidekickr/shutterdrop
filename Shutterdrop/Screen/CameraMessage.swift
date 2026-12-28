//
//  CameraMessage.swift
//  Shutterdrop
//

import SwiftUI

/// What stands over the preview when the camera is not running: why, and a button when there
/// is something to try.
struct CameraMessage: View {
  let status: CameraStatus
  let restart: () -> Void

  var body: some View {
    switch status {
    case .running, .denied:
      EmptyView()
    case .starting:
      ProgressView().tint(.white)
        .accessibilityLabel(Text("Starting the camera", comment: "While the camera starts"))
    case .interrupted(let words):
      message(words, image: "pause.circle")
    case .failed(let words):
      VStack(spacing: 16) {
        message(words, image: "exclamationmark.triangle")
        Button(action: restart) {
          Text("Try again", comment: "A button that starts the camera again")
        }
        .buttonStyle(.bordered)
        .tint(.white)
      }
    }
  }

  private func message(_ words: String, image: String) -> some View {
    VStack(spacing: 12) {
      Image(systemName: image).font(.largeTitle).accessibilityHidden(true)
      Text(words).multilineTextAlignment(.center)
    }
    .foregroundStyle(.white)
    .padding(24)
    .background(.black.opacity(0.6), in: .rect(cornerRadius: 20))
    .padding()
  }
}
