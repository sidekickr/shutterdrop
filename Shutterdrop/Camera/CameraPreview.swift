//
//  CameraPreview.swift
//  Shutterdrop
//

import SwiftUI

/// A camera's preview, in SwiftUI. The view is made before the camera starts, not here,
/// because giving a session a preview while it starts makes it set itself up twice.
struct CameraPreview: UIViewRepresentable {
  let view: UIView

  func makeUIView(context: Context) -> UIView { view }
  func updateUIView(_ view: UIView, context: Context) {}

  /// The space offered, whatever size the view would like to be: a view with a size of its
  /// own, as one showing an image has, would push the controls off the screen.
  func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
    proposal.replacingUnspecifiedDimensions()
  }
}
