//
//  CGImagePropertyOrientation+Angle.swift
//  Shutterdrop
//

import CoreGraphics
import ImageIO

extension CGImagePropertyOrientation {
  /// The orientation that says a picture has to be turned clockwise by `angle` degrees, one
  /// of the four a rotation coordinator reports, to be upright.
  nonisolated init(horizonLevelAngle angle: CGFloat) {
    switch angle {
    case 90: self = .right
    case 180: self = .down
    case 270: self = .left
    default: self = .up
    }
  }
}
