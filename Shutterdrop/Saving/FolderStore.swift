//
//  FolderStore.swift
//  Shutterdrop
//

import Foundation
import Observation

/// The folders the user has picked, and which one photos go to now. Kept in the app's
/// defaults.
@MainActor
@Observable
final class FolderStore {
  private static let foldersKey = "folders"
  private static let chosenKey = "chosenFolder"

  private(set) var folders: [SaveFolder]
  private var chosenID: SaveFolder.ID?
  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
    folders = defaults.data(forKey: Self.foldersKey)
      .flatMap { try? JSONDecoder().decode([SaveFolder].self, from: $0) } ?? []
    chosenID = defaults.string(forKey: Self.chosenKey).flatMap(UUID.init(uuidString:))
  }

  /// The folder photos go to, or nil for the app's own.
  var chosen: SaveFolder? {
    folders.first { $0.id == chosenID }
  }

  func choose(_ folder: SaveFolder?) {
    chosenID = folder?.id
    defaults.set(folder?.id.uuidString, forKey: Self.chosenKey)
  }

  /// Remembers a folder just picked. One already known keeps its place and gets fresh access.
  ///
  /// A new one is chosen. One picked in place of `lost` takes over its place, its waiting
  /// photos and whether it is chosen; if it was known already, the two become one and `lost`
  /// is forgotten.
  @discardableResult
  func remember(_ url: URL, inPlaceOf lost: SaveFolder? = nil) throws -> SaveFolder {
    // One forgotten since it was lost has no place to take over.
    let lost = lost.flatMap { lost in folders.first { $0.id == lost.id } }
    let path = url.standardizedFileURL.path
    let known = folders.first { $0.path == path } ?? lost
    let folder = try SaveFolder(
      picked: url, id: known?.id ?? UUID(),
      unsavedName: known?.unsavedName ?? unusedName(like: SaveFolder.displayName(of: url)))
    if known == nil { folders.append(folder) }
    update(folder)
    if lost == nil || lost?.id == chosenID { choose(folder) }
    if let lost, lost.id != folder.id { forget(lost) }
    return folder
  }

  /// Takes a folder's new name, place or bookmark. One since forgotten stays forgotten.
  func update(_ folder: SaveFolder) {
    guard let index = folders.firstIndex(where: { $0.id == folder.id }) else { return }
    if folders[index] != folder { folders[index] = folder }
    save()
  }

  func forget(_ folder: SaveFolder) {
    if chosenID == folder.id { choose(nil) }
    folders.removeAll { $0.id == folder.id }
    save()
  }

  /// The folder's name, with its parent's when another has the same.
  func label(for folder: SaveFolder) -> String {
    let namesakes = folders.filter { $0.name == folder.name }
    guard namesakes.count > 1 else { return folder.name }
    return String(localized: "\(folder.name) in \(folder.parentName)",
                  comment: "A folder's name and the name of the folder it is in, when two have the same name")
  }

  /// A name for a folder under `Unsaved` that no other remembered folder has.
  private func unusedName(like name: String) -> String {
    let base = name.replacing("/", with: "-")
    let used = Set(folders.map { $0.unsavedName.lowercased() })
    var candidate = base
    var number = 2
    while used.contains(candidate.lowercased()) {
      candidate = "\(base) \(number)"
      number += 1
    }
    return candidate
  }

  private func save() {
    defaults.set(try? JSONEncoder().encode(folders), forKey: Self.foldersKey)
  }
}
