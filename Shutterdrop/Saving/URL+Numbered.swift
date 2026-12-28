//
//  URL+Numbered.swift
//  Shutterdrop
//

import Foundation

extension URL {
  /// The names to try in turn for a file that must not replace another: its own, then
  /// `name_2.jpg`, `name_3.jpg` and so on.
  nonisolated func numbered(_ number: Int) -> URL {
    guard number > 1 else { return self }
    let name = "\(deletingPathExtension().lastPathComponent)_\(number)"
    return deletingLastPathComponent().appending(path: name).appendingPathExtension(pathExtension)
  }
}
