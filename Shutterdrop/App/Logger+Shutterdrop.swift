//
//  Logger+Shutterdrop.swift
//  Shutterdrop
//

import Foundation
import os

extension Logger {
  /// One of the app's log channels: its bundle ID as the subsystem, the feature as the
  /// category (AGENTS.md, *Logging*).
  nonisolated init(category: String) {
    self.init(subsystem: Bundle.main.bundleIdentifier ?? "com.sidekickr.Shutterdrop",
              category: category)
  }
}
