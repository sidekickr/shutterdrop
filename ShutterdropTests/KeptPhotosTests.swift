//
//  KeptPhotosTests.swift
//  ShutterdropTests
//
//  Pins that a photo is written to the app's own folder without replacing another.
//

import Foundation
import Testing
@testable import Shutterdrop

@Suite struct KeptPhotosTests {
  private let place: TemporaryFolder
  private let kept: KeptPhotos
  private let time = ShotTime(Date(timeIntervalSince1970: 1_798_460_640.123), in: .gmt)
  private let name = "20261228_122400_123"

  init() throws {
    place = try TemporaryFolder()
    kept = KeptPhotos(documents: try place.makeFolder("Documents"))
  }

  private func folder(_ name: String) throws -> SaveFolder {
    try SaveFolder(picked: place.makeFolder(name), unsavedName: name)
  }

  @Test func withNoFolderItStaysInDocuments() async throws {
    let file = try await kept.keep(Photo(jpeg: Data("a".utf8), time: time, distance: nil), for: nil)
    #expect(file.lastPathComponent == "\(name).jpg")
    #expect(names(in: kept.documents) == ["\(name).jpg"])
  }

  /// Two at the same millisecond are both kept, each with its own contents.
  @Test func anotherOfTheSameNameIsNotReplaced() async throws {
    for text in ["a", "b", "c"] {
      _ = try await kept.keep(Photo(jpeg: Data(text.utf8), time: time, distance: nil), for: nil)
    }
    #expect(names(in: kept.documents) == ["\(name).jpg", "\(name)_2.jpg", "\(name)_3.jpg"])
    #expect(try String(contentsOf: kept.documents.appending(path: "\(name).jpg"), encoding: .utf8) == "a")
    #expect(try String(contentsOf: kept.documents.appending(path: "\(name)_3.jpg"), encoding: .utf8) == "c")
  }

  @Test func aFoldersPhotosWaitInItsOwnPlace() async throws {
    let cards = try folder("Cards"), plants = try folder("Plants")
    _ = try await kept.keep(Photo(jpeg: Data("a".utf8), time: time, distance: nil), for: cards)
    #expect(kept.waiting(for: cards).map(\.lastPathComponent) == ["\(name).jpg"])
    #expect(kept.waiting(for: plants).isEmpty)
    #expect(names(in: kept.documents.appending(path: "Unsaved/Cards")) == ["\(name).jpg"])
  }

  /// Forgetting a folder loses none of the photos waiting for it, and leaves no empty
  /// `Unsaved` behind.
  @Test func aForgottenFoldersPhotosJoinTheAppsOwn() async throws {
    let cards = try folder("Cards")
    _ = try await kept.keep(Photo(jpeg: Data("own".utf8), time: time, distance: nil), for: nil)
    _ = try await kept.keep(Photo(jpeg: Data("card".utf8), time: time, distance: nil), for: cards)
    try kept.handOver(cards, to: nil)
    #expect(names(in: kept.documents) == ["\(name).jpg", "\(name)_2.jpg"])
    #expect(try String(contentsOf: kept.documents.appending(path: "\(name)_2.jpg"), encoding: .utf8) == "card")
  }

  @Test func aFoldersPhotosCanWaitForAnotherInstead() async throws {
    let cards = try folder("Cards"), plants = try folder("Plants")
    _ = try await kept.keep(Photo(jpeg: Data("card".utf8), time: time, distance: nil), for: cards)
    _ = try await kept.keep(Photo(jpeg: Data("plant".utf8), time: time, distance: nil), for: plants)
    try kept.handOver(cards, to: plants)
    #expect(kept.waiting(for: plants).map(\.lastPathComponent) == ["\(name).jpg", "\(name)_2.jpg"])
    #expect(names(in: kept.documents.appending(path: "Unsaved")) == ["Plants"])
  }

  /// Photos left waiting for a folder nobody remembers turn up with the app's own.
  @Test func strayPhotosAreFound() async throws {
    let cards = try folder("Cards"), plants = try folder("Plants")
    _ = try await kept.keep(Photo(jpeg: Data("card".utf8), time: time, distance: nil), for: cards)
    _ = try await kept.keep(Photo(jpeg: Data("plant".utf8), time: time, distance: nil), for: plants)
    kept.releaseStrays(besides: [plants])
    #expect(names(in: kept.documents) == ["\(name).jpg", "Unsaved"])
    #expect(kept.waiting(for: plants).count == 1 && kept.waiting(for: cards).isEmpty)
  }

  /// Clearing away a folder's empty place never gets in the way of a photo on its way there.
  @Test func clearingAwayNeverStopsAPhotoBeingWritten() async throws {
    let cards = try folder("Cards")
    let clearing = Task.detached { [kept] in
      while !Task.isCancelled { kept.removeDirectoryIfEmpty(for: cards) }
    }
    defer { clearing.cancel() }
    for _ in 0..<500 {
      let file = try await kept.keep(Photo(jpeg: Data("a".utf8), time: time, distance: nil), for: cards)
      try FileManager.default.removeItem(at: file)
    }
  }

  @Test func whereUnsavedPhotosWaitIsKnown() async throws {
    let cards = try folder("Cards")
    #expect(!kept.isUnsavedPlace(place.url.appending(path: "Cards")), "there is no Unsaved yet")
    let file = try await kept.keep(Photo(jpeg: Data("a".utf8), time: time, distance: nil), for: cards)
    let waiting = file.deletingLastPathComponent()
    #expect(kept.isUnsavedPlace(waiting))
    #expect(kept.isUnsavedPlace(waiting.deletingLastPathComponent()))
    #expect(!kept.isUnsavedPlace(kept.documents))
    #expect(!kept.isUnsavedPlace(place.url.appending(path: "Cards")))
  }

  /// Something else left in `Unsaved` keeps it there.
  @Test func anUnsavedFolderInUseIsNotCleared() async throws {
    let cards = try folder("Cards"), plants = try folder("Plants")
    _ = try await kept.keep(Photo(jpeg: Data("a".utf8), time: time, distance: nil), for: plants)
    kept.removeDirectoryIfEmpty(for: cards)
    kept.removeDirectoryIfEmpty(for: plants)
    #expect(kept.waiting(for: plants).count == 1)
  }
}
