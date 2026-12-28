//
//  Delivery.swift
//  Shutterdrop
//

import Foundation

/// What came of sending a folder the photos that were waiting for it.
nonisolated struct Delivery: Equatable, Sendable {
  /// The files now in the folder, in the order they were taken.
  var saved: [URL] = []
  /// How many are still waiting.
  var waiting = 0
  /// Why, when any are.
  var problem: SaveProblem?
  /// The folder with its new place or bookmark, when it had moved or its bookmark was old.
  var renewed: SaveFolder?
}
