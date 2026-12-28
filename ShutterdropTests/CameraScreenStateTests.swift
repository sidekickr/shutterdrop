//
//  CameraScreenStateTests.swift
//  ShutterdropTests
//
//  Pins what the screen does from the shutter to the folder, with a camera the test controls.
//

import AVFoundation
import Foundation
import Testing
@testable import Shutterdrop

@MainActor
@Suite struct CameraScreenStateTests {
  private let place: TemporaryFolder
  private let documents: URL
  private let camera = FakeCamera()
  private let folders: FolderStore

  init() throws {
    place = try TemporaryFolder()
    documents = try place.makeFolder("Documents")
    folders = FolderStore(defaults: try #require(
      UserDefaults(suiteName: "CameraScreenStateTests-\(UUID().uuidString)")))
  }

  private func makeState(access: CameraAccess = .notNeeded, documents: URL? = nil) -> CameraScreenState {
    CameraScreenState(folders: folders, kept: KeptPhotos(documents: documents ?? self.documents),
                      access: access) { [camera] in camera }
  }

  private func activeState() async -> CameraScreenState {
    let state = makeState()
    await state.activate()
    return state
  }

  private func isSaved(_ notice: ScreenNotice, in folder: String?) -> Bool {
    if case .saved(_, folder) = notice { true } else { false }
  }

  // MARK: - Taking and saving

  @Test func aPhotoReachesTheChosenFolder() async throws {
    let cards = try place.makeFolder("Cards")
    try folders.remember(cards)
    let state = await activeState()
    state.takePhoto()
    try await eventually("the photo is saved") { isSaved(state.notice, in: "Cards") }
    #expect(names(in: cards).count == 1)
    #expect(names(in: documents).isEmpty)
  }

  /// The distance in the name is the photo's own, not the one on the screen.
  @Test func aPhotosNameHasItsDistance() async throws {
    camera.distance = Distance(meters: 0.2845)
    let state = await activeState()
    camera.onEvent?(.distance(Distance(meters: 1)))
    state.takePhoto()
    try await eventually("the photo is saved") { isSaved(state.notice, in: nil) }
    #expect(try #require(names(in: documents).first).hasSuffix("_11.2in.jpg"))
  }

  @Test func theDistanceIsShownWhileTheCameraRuns() async {
    let state = await activeState()
    #expect(state.measuresDistance && state.distance == nil)
    let near = Distance(meters: 0.2)
    camera.onEvent?(.distance(near))
    #expect(state.distance == near)
    camera.onEvent?(.distance(nil))
    #expect(state.distance == nil)

    // One that arrives after the camera has stopped is not shown either.
    for stop in [CameraEvent.interrupted(nil), .failed("why")] {
      camera.onEvent?(.running)
      camera.onEvent?(.distance(near))
      #expect(state.distance == near)
      camera.onEvent?(stop)
      #expect(state.distance == nil)
      camera.onEvent?(.distance(near))
      #expect(state.distance == nil)
    }
    camera.onEvent?(.running)
    camera.onEvent?(.distance(near))
    state.deactivate()
    #expect(state.distance == nil)
  }

  /// The camera sends several a second, so one that nothing follows is out of date.
  @Test func aDistanceThatNothingFollowsIsTakenAway() async throws {
    let state = await activeState()
    camera.onEvent?(.distance(Distance(meters: 0.2)))
    #expect(state.distance != nil)
    try await eventually("the distance is gone") { state.distance == nil }
  }

  @Test func withNoFolderAPhotoStaysInTheAppsOwn() async throws {
    let state = await activeState()
    state.takePhoto()
    try await eventually("the photo is saved") { isSaved(state.notice, in: nil) }
    #expect(names(in: documents).count == 1)
  }

  /// One press, one photo: a second while the first is being taken is not a second photo.
  @Test func onePhotoIsTakenAtATime() async throws {
    camera.holdsPhotos = true
    let state = await activeState()
    state.takePhoto()
    try await eventually("the camera is asked") { camera.photosAsked == 1 }
    #expect(state.isTakingPhoto && !state.canTakePhoto)
    #expect(state.hearsCaptureButtons, "the volume must not change between two photos")
    state.takePhoto()
    camera.finishPhoto()
    try await eventually("the photo is saved") { isSaved(state.notice, in: nil) }
    #expect(camera.photosAsked == 1)
    #expect(state.canTakePhoto)
  }

  /// A photo goes to the folder that was chosen when it was taken.
  @Test func changingFolderDoesNotMoveAPhotoBeingTaken() async throws {
    let cards = try place.makeFolder("Cards"), plants = try place.makeFolder("Plants")
    let first = try folders.remember(cards)
    try folders.remember(plants)
    folders.choose(first)
    camera.holdsPhotos = true
    let state = await activeState()
    state.takePhoto()
    try await eventually("the camera is asked") { camera.photosAsked == 1 }
    folders.choose(nil)
    camera.finishPhoto()
    try await eventually("the photo is saved") { isSaved(state.notice, in: "Cards") }
    #expect(names(in: cards).count == 1 && names(in: plants).isEmpty)
  }

  @Test func aPhotoThatFailsIsTold() async throws {
    camera.photo = .failure(CameraSessionError.noPixels)
    let state = await activeState()
    state.takePhoto()
    try await eventually("the failure is told") {
      state.notice == .notTaken(reason: CameraSessionError.noPixels.localizedDescription)
    }
    #expect(state.canTakePhoto)
  }

  // MARK: - When saving fails

  @Test func aLostFolderIsToldAndPuttingItRightSavesThePhotos() async throws {
    let cards = try place.makeFolder("Cards")
    try folders.remember(cards)
    let state = await activeState()
    try FileManager.default.removeItem(at: cards)
    state.takePhoto()
    try await eventually("the first is waiting") {
      state.notice == .waiting(count: 1, folder: "Cards", problem: .folderUnavailable)
    }
    state.takePhoto()
    try await eventually("both are waiting") {
      state.notice == .waiting(count: 2, folder: "Cards", problem: .folderUnavailable)
    }
    #expect(names(in: documents.appending(path: "Unsaved/Cards")).count == 2)

    state.pickFolderAgain()
    #expect(state.isPickingFolder && !state.hearsCaptureButtons)
    let new = try place.makeFolder("New cards")
    await state.folderPicked(.success(new))
    #expect(isSaved(state.notice, in: "New cards"))
    #expect(names(in: new).count == 2)
    #expect(names(in: documents).isEmpty)
  }

  /// The obvious wrong answer to "choose the folder": the place where the photos are waiting.
  @Test func whereThePhotosWaitIsRefusedAndNoneAreLost() async throws {
    let cards = try place.makeFolder("Cards")
    try folders.remember(cards)
    let state = await activeState()
    try FileManager.default.removeItem(at: cards)
    state.takePhoto()
    try await eventually("the photo is waiting") { state.notice.remedy == .chooseFolder }

    let waiting = documents.appending(path: "Unsaved/Cards")
    state.pickFolderAgain()
    await state.folderPicked(.success(waiting))
    #expect(state.notice == .folderNotAdded(reason: HoldsUnsavedPhotos().localizedDescription))
    #expect(names(in: waiting).count == 1)

    // The next one picked still stands in for the lost folder.
    state.pickFolderAgain()
    let new = try place.makeFolder("New cards")
    await state.folderPicked(.success(new))
    #expect(isSaved(state.notice, in: "New cards"))
    #expect(names(in: new).count == 1 && folders.folders.count == 1)
  }

  /// The photos of a lost folder go to the one picked in its place, though it was already
  /// remembered.
  @Test func aLostFoldersPhotosGoToOneAlreadyKnown() async throws {
    let plants = try place.makeFolder("Plants"), cards = try place.makeFolder("Cards")
    try folders.remember(plants)
    try folders.remember(cards)
    let state = await activeState()
    try FileManager.default.removeItem(at: cards)
    state.takePhoto()
    try await eventually("the photo is waiting") { state.notice.remedy == .chooseFolder }
    state.pickFolderAgain()
    await state.folderPicked(.success(plants))
    #expect(isSaved(state.notice, in: "Plants"))
    #expect(names(in: plants).count == 1 && names(in: documents).isEmpty)
  }

  /// Photos waiting do not hide that the next was not taken.
  @Test func aNewFailureIsToldBeforeAnOldOne() async throws {
    let cards = try place.makeFolder("Cards")
    try folders.remember(cards)
    let state = await activeState()
    try FileManager.default.removeItem(at: cards)
    state.takePhoto()
    let waiting = ScreenNotice.waiting(count: 1, folder: "Cards", problem: .folderUnavailable)
    try await eventually("the photo is waiting") { state.notice == waiting }

    camera.photo = .failure(CameraSessionError.noPixels)
    state.takePhoto()
    let notTaken = ScreenNotice.notTaken(reason: CameraSessionError.noPixels.localizedDescription)
    try await eventually("the failure is told") { state.notice == notTaken }
    state.toggleTorch()
    #expect(state.notice == waiting)
  }

  /// An older photo arriving is not mistaken for the one that was not taken.
  @Test func aLateSaveDoesNotHideAFailure() async throws {
    let cards = try place.makeFolder("Cards")
    try folders.remember(cards)
    let state = await activeState()
    let hold = try await FolderHold(on: cards)
    state.takePhoto()
    try await eventually("the wait is told") { state.notice == .stillSaving(folder: "Cards") }
    camera.photo = .failure(CameraSessionError.noPixels)
    state.takePhoto()
    let notTaken = ScreenNotice.notTaken(reason: CameraSessionError.noPixels.localizedDescription)
    try await eventually("the failure is told") { state.notice == notTaken }
    hold.letGo()
    try await eventually("the first is saved") { names(in: documents).isEmpty }
    try await Task.sleep(for: .milliseconds(300))
    #expect(names(in: cards).count == 1)
    #expect(state.notice == notTaken)
  }

  @Test func aSlowSaveSaysSo() async throws {
    let cards = try place.makeFolder("Cards")
    try folders.remember(cards)
    let state = await activeState()
    let hold = try await FolderHold(on: cards)
    state.takePhoto()
    try await eventually("the wait is told") { state.notice == .stillSaving(folder: "Cards") }
    #expect(state.canTakePhoto)
    hold.letGo()
    try await eventually("the photo is saved") { isSaved(state.notice, in: "Cards") }
  }

  /// A photo left behind by a folder since forgotten turns up in the app's own at the start.
  @Test func strayPhotosAreFoundAtTheStart() async throws {
    let stray = try place.makeFolder("Documents/Unsaved/Gone")
    try Data("a".utf8).write(to: stray.appending(path: "a.jpg"))
    _ = await activeState()
    #expect(names(in: documents) == ["a.jpg"])
  }

  /// What is waiting is told of even after another folder is chosen, and is delivered at the
  /// next start, to its own folder.
  @Test func waitingPhotosAreDeliveredAtTheNextStart() async throws {
    let cards = try place.makeFolder("Cards")
    let plants = try place.makeFolder("Plants")
    try folders.remember(plants)
    try folders.remember(cards)
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: cards.path)
    let state = await activeState()
    state.takePhoto()
    try await eventually("the photo is waiting") {
      state.notice == .waiting(count: 1, folder: "Cards", problem: .folderUnavailable)
    }
    folders.choose(folders.folders.first)
    #expect(state.notice == .waiting(count: 1, folder: "Cards", problem: .folderUnavailable))

    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cards.path)
    let next = await activeState()
    #expect(isSaved(next.notice, in: "Cards"))
    #expect(names(in: cards).count == 1 && names(in: plants).isEmpty)
  }

  /// A photo that can't be written anywhere is held, no other is taken, and it is saved when
  /// there is room.
  @Test func anUnwrittenPhotoIsHeldUntilItCanBeSaved() async throws {
    let blocked = place.url.appending(path: "Blocked")
    try Data().write(to: blocked)
    let state = makeState(documents: blocked)
    await state.activate()
    state.takePhoto()
    try await eventually("the photo is held") {
      if case .notWritten(1, _) = state.notice { true } else { false }
    }
    #expect(!state.canTakePhoto && !state.hearsCaptureButtons)
    await state.retry()
    #expect(!state.canTakePhoto, "it still can't be written")

    try FileManager.default.removeItem(at: blocked)
    await state.retry()
    #expect(isSaved(state.notice, in: nil))
    #expect(names(in: blocked).count == 1)
    #expect(state.canTakePhoto)
  }

  @Test func aForgottenFoldersPhotosAreKept() async throws {
    let cards = try place.makeFolder("Cards")
    let folder = try folders.remember(cards)
    let state = await activeState()
    try FileManager.default.removeItem(at: cards)
    state.takePhoto()
    try await eventually("the photo is waiting") { state.notice.isTrouble }
    await state.forget(folder)
    #expect(!state.notice.isTrouble)
    #expect(names(in: documents).count == 1)
    #expect(names(in: documents).first?.hasSuffix(".jpg") == true)
  }

  // MARK: - The camera

  @Test(arguments: [(.denied, true), (.restricted, false)] as [(AVAuthorizationStatus, Bool)])
  func withoutPermissionThereIsNoCamera(status: AVAuthorizationStatus, canOpenSettings: Bool) async {
    let state = makeState(access: CameraAccess(status: { status }, request: { true }))
    await state.activate()
    #expect(state.camera == .denied(canOpenSettings: canOpenSettings))
    #expect(!camera.isRunning)
  }

  @Test(arguments: [true, false])
  func permissionIsAskedForOnce(isGiven: Bool) async {
    var requests = 0
    let state = makeState(access: CameraAccess(status: { .notDetermined }, request: {
      requests += 1
      return isGiven
    }))
    await state.activate()
    #expect(requests == 1)
    #expect(state.camera == (isGiven ? .running : .denied(canOpenSettings: true)))
    #expect(camera.isRunning == isGiven)
  }

  /// A session given its preview after it starts sets itself up twice.
  @Test func thePreviewIsMadeOnceBeforeTheCameraStarts() async {
    let state = await activeState()
    state.deactivate()
    await state.activate()
    #expect(camera.calls == ["preview", "start", "start"])
    #expect(state.preview != nil)
  }

  /// The system puts the torch out by itself on a warm device.
  @Test func theTorchButtonFollowsTheTorch() async {
    let state = await activeState()
    state.toggleTorch()
    #expect(state.isTorchOn)
    camera.onEvent?(.torch(isOn: false))
    #expect(!state.isTorchOn)
  }

  @Test func anInterruptionPausesTheShutterAndPutsOutTheTorch() async {
    let state = await activeState()
    state.toggleTorch()
    #expect(state.isTorchOn && camera.isTorchOn)
    camera.onEvent?(.interrupted(.videoDeviceInUseByAnotherClient))
    let words = CameraScreenState.words(for: .videoDeviceInUseByAnotherClient)
    #expect(state.camera == .interrupted(words))
    #expect(!state.canTakePhoto && !state.hearsCaptureButtons)
    #expect(!state.isTorchOn && !camera.isTorchOn)
    camera.onEvent?(.interrupted(nil))
    #expect(state.camera == .interrupted(words), "the reason must not be lost")
    camera.onEvent?(.running)
    #expect(state.canTakePhoto && state.hearsCaptureButtons)
  }

  @Test func aCameraThatFailedCanBeStartedAgain() async {
    let state = await activeState()
    camera.onEvent?(.failed("It broke."))
    #expect(state.camera == .failed("It broke."))
    await state.restartCamera()
    #expect(state.camera == .running)
  }

  @Test func aTorchThatWillNotLightSaysSo() async {
    camera.torchError = CameraSessionError.torchUnavailable
    let state = await activeState()
    state.toggleTorch()
    #expect(!state.isTorchOn)
    #expect(state.notice == .torchNotLit(
      reason: CameraSessionError.torchUnavailable.localizedDescription))
  }

  /// Leaving the app stops the camera, but not before a photo being taken is finished.
  @Test func leavingWaitsForAPhotoBeingTaken() async throws {
    camera.holdsPhotos = true
    let state = await activeState()
    state.takePhoto()
    try await eventually("the camera is asked") { camera.photosAsked == 1 }
    state.deactivate()
    #expect(camera.isRunning)
    camera.finishPhoto()
    try await eventually("the camera stops") { !camera.isRunning }
    try await eventually("the photo is saved") { names(in: documents).count == 1 }

    await state.activate()
    #expect(camera.isRunning && state.camera == .running)
    state.deactivate()
    #expect(!camera.isRunning)
  }
}
