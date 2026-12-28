//
//  PhotoSaverTests.swift
//  ShutterdropTests
//
//  Pins that a photo leaves the app's own folder only for its place in the user's.
//

import Foundation
import Testing
@testable import Shutterdrop

@Suite struct PhotoSaverTests {
  private let place: TemporaryFolder
  private let kept: KeptPhotos
  private let saver: PhotoSaver
  private let target: URL
  private let cards: SaveFolder

  init() throws {
    place = try TemporaryFolder()
    kept = KeptPhotos(documents: try place.makeFolder("Documents"))
    saver = PhotoSaver(kept: kept)
    target = try place.makeFolder("Cards")
    cards = try SaveFolder(picked: target, unsavedName: "Cards")
  }

  private func keep(_ text: String, second: Int) async throws -> URL {
    let time = ShotTime(Date(timeIntervalSince1970: 1_798_460_640 + Double(second)), in: .gmt)
    return try await kept.keep(Photo(jpeg: Data(text.utf8), time: time, distance: nil), for: cards)
  }

  private func text(_ name: String, in folder: URL) throws -> String {
    try String(contentsOf: folder.appending(path: name), encoding: .utf8)
  }

  @Test func waitingPhotosReachTheFolderInOrder() async throws {
    _ = try await keep("second", second: 2)
    _ = try await keep("first", second: 1)
    let delivery = await saver.deliver(to: cards)
    #expect(delivery.saved.map(\.lastPathComponent)
            == ["20261228_122401_000.jpg", "20261228_122402_000.jpg"])
    #expect(delivery.waiting == 0 && delivery.problem == nil)
    #expect(try text("20261228_122401_000.jpg", in: target) == "first")
    #expect(names(in: kept.documents).isEmpty, "nothing should be left behind")
  }

  @Test func aFileAlreadyThereIsNotReplaced() async throws {
    _ = try await keep("new", second: 1)
    try Data("old".utf8).write(to: target.appending(path: "20261228_122401_000.jpg"))
    let delivery = await saver.deliver(to: cards)
    #expect(delivery.saved.map(\.lastPathComponent) == ["20261228_122401_000_2.jpg"])
    #expect(try text("20261228_122401_000.jpg", in: target) == "old")
    #expect(try text("20261228_122401_000_2.jpg", in: target) == "new")
  }

  /// The app was stopped after copying a photo and before removing its own.
  @Test func aPhotoAlreadyCopiedIsNotCopiedAgain() async throws {
    let file = try await keep("same", second: 1)
    try FileManager.default.copyItem(at: file, to: target.appending(path: file.lastPathComponent))
    let delivery = await saver.deliver(to: cards)
    #expect(delivery.waiting == 0)
    #expect(names(in: target) == [file.lastPathComponent])
    #expect(kept.waiting(for: cards).isEmpty)
  }

  @Test func aFolderThatIsGoneKeepsThePhotoWaiting() async throws {
    let file = try await keep("a", second: 1)
    try FileManager.default.removeItem(at: target)
    let delivery = await saver.deliver(to: cards)
    #expect(delivery == Delivery(waiting: 1, problem: .folderUnavailable))
    #expect(try text(file.lastPathComponent, in: file.deletingLastPathComponent()) == "a")
  }

  @Test func aFolderThatRefusesKeepsThePhotoWaiting() async throws {
    _ = try await keep("a", second: 1)
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: target.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path) }
    let delivery = await saver.deliver(to: cards)
    #expect(delivery == Delivery(waiting: 1, problem: .folderUnavailable))
    #expect(names(in: target).isEmpty)
    #expect(kept.waiting(for: cards).count == 1)
  }

  /// A renamed or moved folder is found, and what is remembered of it brought up to date.
  @Test func aMovedFolderIsFollowed() async throws {
    _ = try await keep("a", second: 1)
    let moved = try place.makeFolder("Elsewhere").appending(path: "Playing cards")
    try FileManager.default.moveItem(at: target, to: moved)
    let delivery = await saver.deliver(to: cards)
    #expect(names(in: moved) == ["20261228_122401_000.jpg"])
    #expect(delivery.renewed?.name == "Playing cards")
    #expect(delivery.renewed?.parentName == "Elsewhere")
    #expect(delivery.renewed?.id == cards.id)
    #expect(delivery.renewed?.unsavedName == "Cards", "where its photos wait must not change")
  }

  /// A folder that is where its own photos wait would have each taken for its own copy, and
  /// removed.
  @Test func aPhotoIsNeverItsOwnCopy() async throws {
    let file = try await keep("a", second: 1)
    let itself = try SaveFolder(picked: file.deletingLastPathComponent(), id: cards.id,
                                unsavedName: "Cards")
    let delivery = await saver.deliver(to: itself)
    #expect(delivery == Delivery(waiting: 1, problem: .folderUnavailable))
    #expect(try text(file.lastPathComponent, in: file.deletingLastPathComponent()) == "a")
  }

  /// A folder something else is writing to is not waited for without end, and gets the photo
  /// the next time.
  @Test func aBusyFolderIsGivenUpOn() async throws {
    _ = try await keep("a", second: 1)
    let hold = try await FolderHold(on: target)
    let hasty = PhotoSaver(kept: kept, patience: .milliseconds(200))
    let delivery = await hasty.deliver(to: cards)
    #expect(delivery == Delivery(waiting: 1, problem: .folderBusy))
    #expect(names(in: target).isEmpty)
    hold.letGo()
    #expect(await saver.deliver(to: cards).saved.count == 1)
  }

  /// Photos queued up for a busy folder wait for it together, not one after another.
  @Test func aBusyFolderIsWaitedForOnce() async throws {
    _ = try await keep("a", second: 1)
    let hold = try await FolderHold(on: target)
    defer { hold.letGo() }
    let hasty = PhotoSaver(kept: kept, patience: .seconds(1))
    let started = ContinuousClock.now
    async let first = hasty.deliver(to: cards)
    async let second = hasty.deliver(to: cards)
    async let third = hasty.deliver(to: cards)
    async let fourth = hasty.deliver(to: cards)
    for delivery in await [first, second, third, fourth] {
      #expect(delivery == Delivery(waiting: 1, problem: .folderBusy))
    }
    #expect(ContinuousClock.now - started < .seconds(2.5))
  }

  /// Files moves a deleted folder to its trash, and a bookmark follows it there.
  @Test func aFolderInTheTrashIsNotUsed() async throws {
    _ = try await keep("a", second: 1)
    let trashed = try place.makeFolder(".Trash").appending(path: "Cards")
    try FileManager.default.moveItem(at: target, to: trashed)
    let delivery = await saver.deliver(to: cards)
    #expect(delivery == Delivery(waiting: 1, problem: .folderUnavailable))
    #expect(names(in: trashed).isEmpty)
  }

  @Test func onlyALostFolderIsPickedAgain() {
    #expect(PhotoSaver.problem(for: CocoaError(.fileWriteNoPermission)) == .folderUnavailable)
    #expect(PhotoSaver.problem(for: CocoaError(.fileNoSuchFile)) == .folderUnavailable)
    #expect(PhotoSaver.problem(for: CocoaError(.userCancelled)) == .folderBusy)
    let full = CocoaError(.fileWriteOutOfSpace)
    #expect(PhotoSaver.problem(for: full) == .copyFailed(full.localizedDescription))
  }
}
