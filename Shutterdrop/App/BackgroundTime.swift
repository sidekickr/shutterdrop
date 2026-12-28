//
//  BackgroundTime.swift
//  Shutterdrop
//

import UIKit

/// Time to finish a piece of work when the app is sent to the background part way
/// through it: a photo just taken is still being encoded and written.
@MainActor
final class BackgroundTime {
  private var identifier = UIBackgroundTaskIdentifier.invalid

  private init() {}

  /// Runs `work`, asking the system not to suspend the app until it returns.
  static func during(_ name: String, _ work: () async -> Void) async {
    let time = BackgroundTime()
    time.identifier = UIApplication.shared.beginBackgroundTask(withName: name) {
      time.end()
    }
    await work()
    time.end()
  }

  /// Ends the request once, whichever comes first: the work's end or the system's limit.
  private func end() {
    guard identifier != .invalid else { return }
    UIApplication.shared.endBackgroundTask(identifier)
    identifier = .invalid
  }
}
