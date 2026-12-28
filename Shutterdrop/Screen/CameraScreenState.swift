//
//  CameraScreenState.swift
//  Shutterdrop
//

import AVFoundation
import Observation
import os
import UIKit

/// The screen's state, and what the screen can do: start and stop the camera, take a photo
/// and see it into its folder.
@MainActor
@Observable
final class CameraScreenState {
  private(set) var camera: CameraStatus = .starting
  private(set) var isTakingPhoto = false
  /// True for the moment a picture is taken, when the preview goes dark.
  private(set) var isShutterClosed = false
  private(set) var isTorchOn = false
  private(set) var hasTorch = false
  private(set) var measuresDistance = false
  /// To the middle of the picture, while it can be measured.
  private(set) var distance: Distance?
  /// What the camera sees, once there is one.
  private(set) var preview: UIView?
  var isPickingFolder = false

  let folders: FolderStore

  /// The latest thing to tell that needs nothing more done about it.
  private var latest: ScreenNotice = .nothing
  private var undelivered: [SaveFolder.ID: Delivery] = [:]
  private var unwritten: [UnwrittenPhoto] = []
  /// The folders of the deliveries that have taken longer than a moment, by delivery.
  private var slowDeliveries: [UUID: SaveFolder] = [:]
  /// The folder the next one picked stands in for.
  @ObservationIgnored private var lostFolder: SaveFolder?

  @ObservationIgnored private var device: (any PhotoCamera)?
  @ObservationIgnored private let makeCamera: () throws -> any PhotoCamera
  @ObservationIgnored private let access: CameraAccess
  @ObservationIgnored private let kept: KeptPhotos
  @ObservationIgnored private let saver: PhotoSaver
  @ObservationIgnored private var isActive = false
  @ObservationIgnored private var distanceExpiry: Task<Void, any Error>?
  @ObservationIgnored private let log = Logger(category: "save")
  @ObservationIgnored private let folderLog = Logger(category: "folders")

  init(folders: FolderStore, kept: KeptPhotos, access: CameraAccess,
       makeCamera: @escaping () throws -> any PhotoCamera) {
    self.folders = folders
    self.kept = kept
    self.access = access
    self.makeCamera = makeCamera
    saver = PhotoSaver(kept: kept)
  }

  /// The app's own: the device's camera, or its stand-in on the simulator.
  static func live() -> CameraScreenState {
    let folders = FolderStore(defaults: .standard)
    let kept = KeptPhotos(documents: .documentsDirectory)
    #if targetEnvironment(simulator)
    return CameraScreenState(folders: folders, kept: kept, access: .notNeeded) {
      SimulatedCamera()
    }
    #else
    return CameraScreenState(folders: folders, kept: kept, access: .device) {
      try CameraSession(device: CameraSession.backCamera)
    }
    #endif
  }

  // MARK: - What the screen shows

  /// Whether a press of the shutter takes a photo now. Not while one is unwritten: there is
  /// no room for another.
  var canTakePhoto: Bool {
    camera == .running && !isTakingPhoto && unwritten.isEmpty
  }

  /// Whether the volume buttons and Camera Control are the app's. They are kept through the
  /// wait between two photos, when giving them back would turn a press into a change of
  /// volume, and given back whenever the camera can't be used.
  var hearsCaptureButtons: Bool {
    camera == .running && unwritten.isEmpty && !isPickingFolder
  }

  /// What the status line tells. Photos only in memory come first. Then what has just gone
  /// wrong, until the next thing is tried, so that photos waiting don't hide it; then those
  /// photos, for as long as they wait.
  var notice: ScreenNotice {
    if let last = unwritten.last {
      return .notWritten(count: unwritten.count, reason: last.reason)
    }
    if latest.isTrouble { return latest }
    if let folder = slowDeliveries.values.first {
      return .stillSaving(folder: folders.label(for: folder))
    }
    if let (folder, delivery) = firstUndelivered, let problem = delivery.problem {
      return .waiting(count: delivery.waiting, folder: folders.label(for: folder), problem: problem)
    }
    return latest
  }

  /// The folder whose waiting photos are told of: the chosen one's first.
  private var firstUndelivered: (SaveFolder, Delivery)? {
    let folders = [folders.chosen].compactMap(\.self) + folders.folders
    for folder in folders {
      if let delivery = undelivered[folder.id] { return (folder, delivery) }
    }
    return nil
  }

  // MARK: - The camera

  /// Called when the app comes to the front: starts the camera, setting it up the first
  /// time, and tries again to deliver what is waiting.
  func activate() async {
    guard !isActive else { return }
    isActive = true
    kept.releaseStrays(besides: folders.folders)
    async let delivered: Void = deliverAll()
    await startCamera()
    await delivered
  }

  /// Called when the app leaves the screen. A photo being taken is finished first.
  func deactivate() {
    isActive = false
    putOutTorch()
    show(nil)
    if !isTakingPhoto { device?.stop() }
  }

  private func startCamera() async {
    switch access.status() {
    case .authorized: break
    case .notDetermined:
      guard await access.request() else {
        camera = .denied(canOpenSettings: true)
        return
      }
    case .restricted:
      camera = .denied(canOpenSettings: false)
      return
    default:
      camera = .denied(canOpenSettings: true)
      return
    }
    // The question may have been answered after the app left the screen.
    guard isActive else { return }
    camera = .starting
    do {
      let device = try self.device ?? makeCamera()
      device.onEvent = { [weak self] in self?.cameraDid($0) }
      if self.device == nil {
        preview = device.makePreview()
        self.device = device
      }
      hasTorch = device.hasTorch
      measuresDistance = device.measuresDistance
      device.start()
    } catch {
      camera = .failed(error.localizedDescription)
    }
  }

  private func cameraDid(_ event: CameraEvent) {
    // Leaving the screen stops the camera, which is not news.
    guard isActive else { return }
    switch event {
    case .running:
      camera = .running
    case .interrupted(let reason):
      // An interruption is reported twice when the camera is started during one, the second
      // time without its reason.
      if reason == nil, case .interrupted = camera { return }
      camera = .interrupted(Self.words(for: reason))
      putOutTorch()
      show(nil)
    case .failed(let reason):
      camera = .failed(reason)
      putOutTorch()
      show(nil)
    case .torch(let isOn):
      if isTorchOn != isOn { isTorchOn = isOn }
    case .distance(let distance):
      // One may still be on its way when the camera stops.
      if camera == .running { show(distance) }
    }
  }

  /// Shows a distance, when it differs from the last by enough to be seen, for as long as
  /// others follow it: the camera sends several a second, and one left standing would be old.
  private func show(_ distance: Distance?) {
    distanceExpiry?.cancel()
    distanceExpiry = distance == nil ? nil : Task { [weak self] in
      try await Task.sleep(for: .seconds(1))
      // Another may have come between the sleep's end and now.
      try Task.checkCancellation()
      self?.show(nil)
    }
    if self.distance?.fileNamePart != distance?.fileNamePart { self.distance = distance }
  }

  /// Starts the camera again after it failed.
  func restartCamera() async {
    await startCamera()
  }

  func toggleTorch() {
    guard let device else { return }
    clearTrouble()
    do {
      try device.setTorch(on: !isTorchOn)
      isTorchOn.toggle()
    } catch {
      latest = .torchNotLit(reason: error.localizedDescription)
    }
  }

  /// The camera is stopping, which on a device puts the torch out; asked for all the same,
  /// since nothing promises it.
  private func putOutTorch() {
    guard isTorchOn else { return }
    try? device?.setTorch(on: false)
    isTorchOn = false
  }

  // MARK: - Taking a photo

  /// Takes a photo for the folder chosen now, whatever is chosen by the time it is ready.
  func takePhoto() {
    guard canTakePhoto, let device else { return }
    clearTrouble()
    isTakingPhoto = true
    let time = ShotTime.now
    let folder = folders.chosen
    Task {
      await BackgroundTime.during("Saving a photo") {
        do {
          let photo = try await device.capturePhoto(at: time) { self.closeShutter() }
          finishTaking()
          await save(photo, for: folder)
        } catch {
          latest = .notTaken(reason: error.localizedDescription)
          finishTaking()
        }
      }
    }
  }

  /// Something new is being tried, so what last went wrong has been told for long enough.
  private func clearTrouble() {
    if latest.isTrouble { latest = .nothing }
  }

  private func finishTaking() {
    isTakingPhoto = false
    // The app left the screen while the photo was being taken.
    if !isActive { device?.stop() }
  }

  private func closeShutter() {
    isShutterClosed = true
    Task {
      try? await Task.sleep(for: .milliseconds(100))
      isShutterClosed = false
    }
  }

  // MARK: - Saving

  private func save(_ photo: Photo, for folder: SaveFolder?) async {
    // The folder may have been forgotten, or found again, since the shutter was pressed.
    let folder = folder.flatMap { taken in folders.folders.first { $0.id == taken.id } }
    let file: URL
    do {
      file = try await kept.keep(photo, for: folder)
    } catch {
      log.error("[save] not written: \((error as NSError).domain, privacy: .public) \((error as NSError).code, privacy: .public)")
      unwritten.append(UnwrittenPhoto(photo: photo, folder: folder,
                                      reason: error.localizedDescription))
      return
    }
    if let folder {
      await deliver(to: folder)
    } else {
      tellSaved(file, in: nil)
    }
  }

  private func deliver(to folder: SaveFolder) async {
    let id = UUID()
    let slowness = Task {
      try await Task.sleep(for: .seconds(1))
      // The delivery may have ended between the sleep's end and now.
      try Task.checkCancellation()
      slowDeliveries[id] = folder
    }
    let delivery = await saver.deliver(to: folder)
    slowness.cancel()
    if slowDeliveries[id] != nil { slowDeliveries[id] = nil }

    guard let known = folders.folders.first(where: { $0.id == folder.id }) else {
      // Forgotten in the meantime. What did not reach it joins the app's own photos, unless a
      // folder picked since has its photos wait in the same place.
      if !folders.folders.contains(where: { $0.unsavedName == folder.unsavedName }) {
        try? await saver.handOver(folder, to: nil)
      }
      return
    }
    // Unless it was picked again in the meantime, which gave it something newer.
    if known == folder, let renewed = delivery.renewed { folders.update(renewed) }
    undelivered[folder.id] = delivery.waiting > 0 ? delivery : nil
    if let last = delivery.saved.last {
      tellSaved(last, in: known)
    }
  }

  /// A photo that arrives late does not hide what has gone wrong since: "Saved" would be read
  /// as being about the photo that was not taken.
  private func tellSaved(_ file: URL, in folder: SaveFolder?) {
    guard !latest.isTrouble else { return }
    latest = .saved(name: file.lastPathComponent, folder: folder.map(folders.label(for:)))
  }

  private func deliverAll() async {
    for folder in folders.folders {
      await deliver(to: folder)
    }
  }

  /// Tries again with everything that has not been saved.
  func retry() async {
    clearTrouble()
    let waiting = unwritten
    unwritten = []
    for unwritten in waiting {
      await save(unwritten.photo, for: unwritten.folder)
    }
    await deliverAll()
  }

  // MARK: - Folders

  func addFolder() {
    clearTrouble()
    lostFolder = nil
    isPickingFolder = true
  }

  /// Asks for the folder in trouble to be picked again, which gives back access to it; or,
  /// when the one just picked was refused, for another in its stead.
  func pickFolderAgain() {
    if !latest.isTrouble { lostFolder = firstUndelivered?.0 }
    isPickingFolder = true
  }

  func folderPicked(_ result: Result<URL, any Error>) async {
    clearTrouble()
    do {
      let url = try result.get()
      if kept.isUnsavedPlace(url) { throw HoldsUnsavedPhotos() }
      let lost = lostFolder
      let folder = try folders.remember(url, inPlaceOf: lost)
      lostFolder = nil
      if let lost, lost.id != folder.id {
        // It was remembered already, and now stands for both.
        undelivered[lost.id] = nil
        try? await saver.handOver(lost, to: folder)
      }
      await deliver(to: folder)
    } catch {
      folderLog.error("[folders] not remembered: \((error as NSError).domain, privacy: .public) \((error as NSError).code, privacy: .public)")
      latest = .folderNotAdded(reason: error.localizedDescription)
    }
  }

  func forget(_ folder: SaveFolder) async {
    folders.forget(folder)
    undelivered[folder.id] = nil
    // What can't be moved now is found when the app next comes to the front.
    try? await saver.handOver(folder, to: nil)
  }

  // MARK: - Words

  static func words(for reason: AVCaptureSession.InterruptionReason?) -> String {
    switch reason {
    case .videoDeviceInUseByAnotherClient, .audioDeviceInUseByAnotherClient:
      String(localized: "Another app is using the camera.", comment: "Why the camera is paused")
    case .videoDeviceNotAvailableWithMultipleForegroundApps:
      String(localized: "The camera can’t be used beside another app on this iPad. Make Shutterdrop full screen.",
             comment: "Why the camera is paused")
    case .videoDeviceNotAvailableDueToSystemPressure:
      String(localized: "The device is too warm to use the camera.", comment: "Why the camera is paused")
    default:
      String(localized: "The system has paused the camera.", comment: "Why the camera is paused")
    }
  }
}
