//
//  SaveProblem.swift
//  Shutterdrop
//

import Foundation

/// Why photos have not reached their folder.
nonisolated enum SaveProblem: Error, Equatable, Sendable {
  /// The folder is gone, or the app may no longer write to it. Picking it again puts it right.
  case folderUnavailable
  /// A photo could not be copied, for the reason given. Trying again may work.
  case copyFailed(String)
}
