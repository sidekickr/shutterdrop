//
//  ShutterdropApp.swift
//  Shutterdrop
//

import SwiftUI

@main
struct AppLauncher {
  static func main() {
    if NSClassFromString("XCTestCase") == nil {
      ShutterdropApp.main()
    } else {
      TestApp.main()
    }
  }
}

/// What a hosted test run launches instead of the app: a plain window, so the tests run
/// without a camera session starting underneath them.
struct TestApp: App {
  var body: some Scene {
    WindowGroup { Text(verbatim: "Running Unit Tests") }
  }
}

struct ShutterdropApp: App {
  @State private var state = CameraScreenState.live()

  var body: some Scene {
    WindowGroup {
      CameraScreen(state: state)
    }
  }
}
