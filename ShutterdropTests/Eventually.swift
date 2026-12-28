//
//  Eventually.swift
//  ShutterdropTests
//

import Testing

/// Waits for something to become true that happens in its own time, and fails the test when
/// it does not within ten seconds.
@MainActor
func eventually(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation,
                _ isTrue: () -> Bool) async throws {
  let deadline = ContinuousClock.now + .seconds(10)
  while !isTrue() {
    try #require(ContinuousClock.now < deadline, what, sourceLocation: sourceLocation)
    try await Task.sleep(for: .milliseconds(5))
  }
}
