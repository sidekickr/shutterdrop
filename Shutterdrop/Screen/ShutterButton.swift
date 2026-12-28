//
//  ShutterButton.swift
//  Shutterdrop
//

import SwiftUI

/// A white disc in a ring, which takes a photo. The disc shrinks while one is being taken.
struct ShutterButton: View {
  nonisolated static let discDiameter: CGFloat = 60
  nonisolated static let ringSpace: CGFloat = 7

  let isTakingPhoto: Bool
  let action: () -> Void

  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    Button(action: action) {
      Circle()
        .fill(.white)
        .frame(width: Self.discDiameter, height: Self.discDiameter)
        .scaleEffect(isTakingPhoto ? 0.8 : 1)
        .padding(Self.ringSpace)
        .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
        .opacity(isEnabled || isTakingPhoto ? 1 : 0.35)
        .animation(.easeOut(duration: 0.15), value: isTakingPhoto)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Take a photo", comment: "The shutter button"))
  }
}

#Preview {
  HStack(spacing: 30) {
    ShutterButton(isTakingPhoto: false) {}
    ShutterButton(isTakingPhoto: true) {}.disabled(true)
    ShutterButton(isTakingPhoto: false) {}.disabled(true)
  }
  .padding(40)
  .background(.black)
}
