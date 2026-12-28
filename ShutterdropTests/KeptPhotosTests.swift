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
    let file = try await kept.keep(Data("a".utf8), at: time, for: nil)
    #expect(file.lastPathComponent == "\(name).jpg")
    #expect(names(in: kept.documents) == ["\(name).jpg"])
  }

  /// Two at the same millisecond are both kept, each with its own contents.
  @Test func anotherOfTheSameNameIsNotReplaced() async throws {
    for text in ["a", "b", "c"] {
      _ = try await kept.keep(Data(text.utf8), at: time, for: nil)
    }
    #expect(names(in: kept.documents) == ["\(name).jpg", "\(name)_2.jpg", "\(name)_3.jpg"])
    #expect(try String(contentsOf: kept.documents.appending(path: "\(name).jpg"), encoding: .utf8) == "a")
    #expect(try String(contentsOf: kept.documents.appending(path: "\(name)_3.jpg"), encoding: .utf8) == "c")
  }

  @Test func aFoldersPhotosWaitInItsOwnPlace() async throws {
    let cards = try folder("Cards"), plants = try folder("Plants")
    _ = try await kept.keep(Data("a".utf8), at: time, for: cards)
    #expect(kept.waiting(for: cards).map(\.lastPathComponent) == ["\(name).jpg"])
    #expect(kept.waiting(for: plants).isEmpty)
    #expect(names(in: kept.documents.appending(path: "Unsaved/Cards")) == ["\(name).jpg"])
  }

  /// Forgetting a folder loses none of the photos waiting for it, and leaves no empty
  /// `Unsaved` behind.
  @Test func aForgottenFoldersPhotosJoinTheAppsOwn() async throws {
    let cards = try folder("Cards")
    _ = try await kept.keep(Data("own".utf8), at: time, for: nil)
    _ = try await kept.keep(Data("card".utf8), at: time, for: cards)
    try kept.release(cards)
    #expect(names(in: kept.documents) == ["\(name).jpg", "\(name)_2.jpg"])
    #expect(try String(contentsOf: kept.documents.appending(path: "\(name)_2.jpg"), encoding: .utf8) == "card")
  }

  /// Something else left in `Unsaved` keeps it there.
  @Test func anUnsavedFolderInUseIsNotCleared() async throws {
    let cards = try folder("Cards"), plants = try folder("Plants")
    _ = try await kept.keep(Data("a".utf8), at: time, for: plants)
    kept.removeDirectoryIfEmpty(for: cards)
    kept.removeDirectoryIfEmpty(for: plants)
    #expect(kept.waiting(for: plants).count == 1)
  }
}
