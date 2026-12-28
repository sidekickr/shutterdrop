//
//  UnwrittenPhoto.swift
//  Shutterdrop
//

/// A photo that could not be written, held in memory until it can be.
struct UnwrittenPhoto {
  let photo: Photo
  let folder: SaveFolder?
  let reason: String
}
