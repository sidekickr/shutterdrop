//
//  FolderStoreTests.swift
//  ShutterdropTests
//
//  Pins what is remembered of the folders picked, across launches.
//

import Foundation
import Testing
@testable import Shutterdrop

@MainActor
@Suite struct FolderStoreTests {
  private let place: TemporaryFolder
  private let defaults: UserDefaults

  init() throws {
    place = try TemporaryFolder()
    defaults = try #require(UserDefaults(suiteName: "FolderStoreTests-\(UUID().uuidString)"))
  }

  @Test func aFolderPickedIsChosenAndRemembered() throws {
    let store = FolderStore(defaults: defaults)
    #expect(store.chosen == nil)
    let cards = try store.remember(place.makeFolder("Cards"))
    #expect(store.chosen == cards)

    let next = FolderStore(defaults: defaults)
    #expect(next.folders == [cards])
    #expect(next.chosen == cards)
  }

  @Test func aChoiceIsRemembered() throws {
    let store = FolderStore(defaults: defaults)
    let cards = try store.remember(place.makeFolder("Cards"))
    try store.remember(place.makeFolder("Plants"))
    store.choose(cards)
    #expect(FolderStore(defaults: defaults).chosen == cards)
    store.choose(nil)
    #expect(FolderStore(defaults: defaults).chosen == nil)
  }

  @Test func aFolderPickedTwiceIsOneFolder() throws {
    let store = FolderStore(defaults: defaults)
    let url = try place.makeFolder("Cards")
    let first = try store.remember(url)
    let second = try store.remember(url)
    #expect(store.folders.count == 1)
    #expect(first.id == second.id)
  }

  /// A folder picked in place of a lost one takes over its place and its waiting photos.
  @Test func aLostFolderIsReplaced() throws {
    let store = FolderStore(defaults: defaults)
    let lost = try store.remember(place.makeFolder("Cards"))
    try store.remember(place.makeFolder("Plants"))
    let found = try store.remember(place.makeFolder("New cards"), inPlaceOf: lost)
    #expect(store.folders.map(\.name) == ["New cards", "Plants"])
    #expect(found.id == lost.id)
    #expect(found.unsavedName == lost.unsavedName)
    #expect(store.chosen == found)
  }

  /// Two folders of one name are told apart on screen, and their photos wait apart.
  @Test func namesakesAreToldApart() throws {
    let store = FolderStore(defaults: defaults)
    let first = try store.remember(place.makeFolder("One/Photos"))
    #expect(store.label(for: first) == "Photos")
    let second = try store.remember(place.makeFolder("Two/Photos"))
    #expect(store.label(for: first) == "Photos in One")
    #expect(store.label(for: second) == "Photos in Two")
    #expect(first.unsavedName == "Photos")
    #expect(second.unsavedName == "Photos 2")
  }

  @Test func forgettingTheChosenFolderGoesBackToTheAppsOwn() throws {
    let store = FolderStore(defaults: defaults)
    let cards = try store.remember(place.makeFolder("Cards"))
    store.forget(cards)
    #expect(store.folders.isEmpty && store.chosen == nil)
    store.update(cards)
    #expect(store.folders.isEmpty, "a late delivery must not bring it back")
    #expect(FolderStore(defaults: defaults).folders.isEmpty)
  }
}
