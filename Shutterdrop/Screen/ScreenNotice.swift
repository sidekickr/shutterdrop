//
//  ScreenNotice.swift
//  Shutterdrop
//

import Foundation

/// The one thing the screen's status line has to tell.
enum ScreenNotice: Equatable {
  case nothing
  /// The last photo is where it should be. `folder` is nil for the app's own.
  case saved(name: String, folder: String?)
  /// The last press of the shutter gave no photo.
  case notTaken(reason: String)
  /// A photo is taking its time to reach its folder.
  case stillSaving(folder: String)
  /// Photos are safe in the app's own folder but have not reached theirs.
  case waiting(count: Int, folder: String, problem: SaveProblem)
  /// Photos could not be written at all, and are only in memory.
  case notWritten(count: Int, reason: String)
  case folderNotAdded(reason: String)
  case torchNotLit(reason: String)

  /// What it says, read out by VoiceOver as well as shown.
  var words: AttributedString {
    switch self {
    case .nothing:
      AttributedString()
    case .saved(let name, let folder?):
      AttributedString(localized: "Saved to \(folder)\n\(name)",
                       comment: "A folder's name, then on its own line a file's name")
    case .saved(let name, nil):
      AttributedString(localized: "Saved in Shutterdrop’s own folder\n\(name)",
                       comment: "A file's name, on its own line")
    case .notTaken(let reason):
      AttributedString(localized: "No photo was taken. \(reason)",
                       comment: "The placeholder is a whole sentence saying why")
    case .waiting(let count, let folder, .folderUnavailable):
      AttributedString(localized: "Can’t reach \(folder). ^[\(count) photo](inflect: true) safe in Shutterdrop’s own folder. Choose the folder again to finish saving.",
                       comment: "A folder's name and a number of photos")
    case .stillSaving(let folder):
      AttributedString(localized: "Still saving to \(folder). Until then photos are safe in Shutterdrop’s own folder.",
                       comment: "A folder's name, when saving takes longer than a moment")
    case .waiting(let count, let folder, .folderBusy):
      AttributedString(localized: "\(folder) is busy. ^[\(count) photo](inflect: true) safe in Shutterdrop’s own folder.",
                       comment: "A folder's name, when something else is using it, and a number of photos")
    case .waiting(let count, let folder, .copyFailed(let reason)):
      AttributedString(localized: "^[\(count) photo](inflect: true) not yet in \(folder), but safe in Shutterdrop’s own folder. \(reason)",
                       comment: "A number of photos, a folder's name, and a whole sentence saying why")
    case .notWritten(let count, let reason):
      AttributedString(localized: "^[\(count) photo](inflect: true) not saved. Keep Shutterdrop open and try again. \(reason)",
                       comment: "A number of photos, and a whole sentence saying why")
    case .folderNotAdded(let reason):
      AttributedString(localized: "That folder can’t be used. \(reason)",
                       comment: "The placeholder is a whole sentence saying why")
    case .torchNotLit(let reason):
      AttributedString(reason)
    }
  }

  /// What the user can do about it here.
  var remedy: Remedy? {
    switch self {
    case .waiting(_, _, .folderUnavailable), .folderNotAdded: .chooseFolder
    case .waiting, .notWritten: .tryAgain
    default: nil
    }
  }

  enum Remedy: Equatable {
    case tryAgain
    case chooseFolder
  }

  /// Whether it is good news, or none.
  var isTrouble: Bool {
    switch self {
    case .nothing, .saved, .stillSaving: false
    default: true
    }
  }
}
