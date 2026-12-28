//
//  CameraPreview.swift
//  Shutterdrop
//

import SwiftUI

/// What a camera sees, in SwiftUI.
struct CameraPreview: UIViewRepresentable {
  let camera: any PhotoCamera

  func makeUIView(context: Context) -> UIView { camera.makePreview() }
  func updateUIView(_ view: UIView, context: Context) {}

  /// The space offered, whatever size the view would like to be: a view with a size of its
  /// own, as one showing an image has, would push the controls off the screen.
  func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
    proposal.replacingUnspecifiedDimensions()
  }
}
