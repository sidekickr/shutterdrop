//
//  UnwrittenPhoto.swift
//  Shutterdrop
//

import Foundation

/// A photo that could not be written, held in memory until it can be.
struct UnwrittenPhoto {
  let jpeg: Data
  let time: ShotTime
  let folder: SaveFolder?
  let reason: String
}
