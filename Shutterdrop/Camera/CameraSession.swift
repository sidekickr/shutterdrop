//
//  CameraSession.swift
//  Shutterdrop
//

import AVFoundation
import os
import UIKit

/// The device's camera: one `AVCaptureSession` over the wide back camera, with a photo output
/// set to 12 megapixels and, where there is a LiDAR scanner, a meter for the distance.
///
/// **Concurrency, by confinement.** The session is configured before the initializer
/// returns, given its preview before it is first started, and then started, stopped and
/// asked for photos only on `sessionQueue`, which also owns `capturesInFlight`. The capture
/// angle is written on the main queue and read on `sessionQueue`, and is behind a lock.
/// `onEvent` is main actor. The observers and `measuresDistance` are written once, in the
/// initializer. That is what `@unchecked Sendable` asserts: `AVCaptureSession` is not
/// `Sendable`, and a closure sent to `sessionQueue` needs the class to be.
nonisolated final class CameraSession: NSObject, @unchecked Sendable {
  @MainActor var onEvent: (@MainActor (CameraEvent) -> Void)?

  let device: AVCaptureDevice
  /// Whether there is a scanner and the session lets its depth through.
  private(set) var measuresDistance = false

  private let session = AVCaptureSession()
  private let photoOutput = AVCapturePhotoOutput()
  /// On a LiDAR camera only.
  private let meter: DistanceMeter?
  /// Starts and stops the session and asks for photos, one at a time and in the order
  /// they were asked for.
  private let sessionQueue = DispatchQueue(label: "CameraSession", qos: .userInitiated)
  /// The photo being taken, by its settings' ID. Held here because the photo output does not
  /// keep its delegate. By ID, so that the end of one that was abandoned lets go of itself
  /// and not of the next. Only touched on `sessionQueue`.
  private var capturesInFlight: [Int64: PhotoCapture] = [:]
  private var observers: [any NSObjectProtocol] = []
  private var torchObservation: NSKeyValueObservation?
  /// Whether the session was started again after an error and has yet to run. Only touched by
  /// the observers, on the main queue.
  private var isRestarting = false
  private let log = Logger(category: "camera")

  /// How long a photo may take before it is given up on. None should come near it: it is
  /// there so that a photo the system never answers for does not leave the shutter dead.
  private static let captureLimit = DispatchTimeInterval.seconds(30)

  /// How far the camera's picture is from level, in degrees clockwise. 90 until the
  /// rotation coordinator speaks: the device held portrait.
  private let captureAngle = OSAllocatedUnfairLock<CGFloat>(initialState: 90)

  /// The rotation coordinator's `videoRotationAngleForHorizonLevelCapture`, written by
  /// whoever observes it and used for the next photo.
  var horizonLevelCaptureAngle: CGFloat {
    get { captureAngle.withLock { $0 } }
    set { captureAngle.withLock { $0 = newValue } }
  }

  /// The size of a photo: 12 megapixels.
  static let photoSize = CMVideoDimensions(width: 4032, height: 3024)

  /// The wide back camera: one lens, never swapped for another as the subject moves. The
  /// LiDAR camera is that same lens with a depth scanner beside it.
  static var backCamera: AVCaptureDevice? {
    AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .video, position: .back)
      ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
  }

  /// Configures the session, throwing when the camera cannot be set up. Nothing runs until
  /// `start()`.
  init(device: AVCaptureDevice?) throws {
    guard let device else { throw CameraSessionError.noCamera }
    let input: AVCaptureDeviceInput
    do {
      input = try AVCaptureDeviceInput(device: device)
    } catch {
      throw CameraSessionError.cameraInput(error)
    }
    self.device = device
    meter = device.deviceType == .builtInLiDARDepthCamera ? DistanceMeter() : nil
    super.init()

    session.beginConfiguration()
    session.sessionPreset = .photo
    guard session.canAddInput(input) else {
      session.commitConfiguration()
      throw CameraSessionError.cannotAddInput
    }
    session.addInput(input)
    guard session.canAddOutput(photoOutput) else {
      session.commitConfiguration()
      throw CameraSessionError.cannotAddPhotoOutput
    }
    session.addOutput(photoOutput)
    photoOutput.maxPhotoQualityPrioritization = .quality
    // A camera that can't measure still takes photos.
    if let meter, session.canAddOutput(meter.output) {
      session.addOutput(meter.output)
      meter.listen { [weak self] in self?.report(.distance($0)) }
    }
    // Read with the output already added, because support depends on the session's
    // configuration. Where it is false, an iPad's camera stops beside a second app and the
    // interruption says so.
    let multitasks = session.isMultitaskingCameraAccessSupported
    if multitasks {
      session.isMultitaskingCameraAccessEnabled = true
    }
    session.commitConfiguration()

    // After the commit, which is when the preset has settled the device's format, and
    // before the session starts, since changing it later rebuilds the pipeline.
    let sizes = device.activeFormat.supportedMaxPhotoDimensions
    if let size = Self.photoSize(from: sizes) {
      photoOutput.maxPhotoDimensions = size
    }
    measuresDistance = meter?.output.connection(with: .depthData)?.isActive ?? false
    let depth = device.activeDepthDataFormat.map { "\($0.formatDescription.dimensions.width)x\($0.formatDescription.dimensions.height)" }
    let offered = sizes.map { "\($0.width)x\($0.height)" }.joined(separator: " ")
    let chosen = photoOutput.maxPhotoDimensions
    log.notice("[setup] sizes=\(offered, privacy: .public) chosen=\(chosen.width, privacy: .public)x\(chosen.height, privacy: .public) multitasking=\(multitasks, privacy: .public) distance=\(self.measuresDistance, privacy: .public) depth=\(depth ?? "none", privacy: .public)")

    observeSession()
  }

  deinit {
    // NotificationCenter keeps a block-based observer until it is told otherwise.
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  /// The largest size offered that is no larger than `photoSize`, or the smallest when all
  /// are, or nil when none is offered.
  static func photoSize(from sizes: [CMVideoDimensions]) -> CMVideoDimensions? {
    func pixels(_ size: CMVideoDimensions) -> Int { Int(size.width) * Int(size.height) }
    let ascending = sizes.sorted { pixels($0) < pixels($1) }
    return ascending.last { pixels($0) <= pixels(photoSize) } ?? ascending.first
  }

  /// The uncompressed format to ask for: the camera's own, or BGRA, or whatever there is.
  static func pixelFormat(from available: [OSType]) -> OSType? {
    [kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_32BGRA]
      .first(where: available.contains) ?? available.first
  }

  /// The session's notifications, delivered on the main queue: AVFoundation promises no
  /// thread for them.
  private func observeSession() {
    let center = NotificationCenter.default
    observers = [
      center.addObserver(forName: AVCaptureSession.didStartRunningNotification,
                         object: session, queue: .main) { [weak self] _ in
        self?.log.notice("[running]")
        self?.isRestarting = false
        MainActor.assumeIsolated { self?.onEvent?(.running) }
      },
      center.addObserver(forName: AVCaptureSession.wasInterruptedNotification,
                         object: session, queue: .main) { [weak self] notification in
        let reason = (notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int)
          .flatMap(AVCaptureSession.InterruptionReason.init(rawValue:))
        self?.log.notice("[interrupted] reason=\(reason?.rawValue ?? -1, privacy: .public)")
        MainActor.assumeIsolated { self?.onEvent?(.interrupted(reason)) }
      },
      center.addObserver(forName: AVCaptureSession.interruptionEndedNotification,
                         object: session, queue: .main) { [weak self] _ in
        // Not yet running, most likely: a session that comes back ends its interruption
        // first and says it is running after.
        self?.log.notice("[interrupted] ended")
        self?.reportIfRunning()
      },
      center.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
                         object: session, queue: .main) { [weak self] notification in
        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
        self?.recover(from: error)
      },
    ]
    torchObservation = device.observe(\.isTorchActive, options: [.new]) { [weak self] _, change in
      guard let isOn = change.newValue else { return }
      self?.report(.torch(isOn: isOn))
    }
  }

  /// A session that hit an error has stopped. When the system's media services restarted
  /// under it, starting again is all it needs. The same error comes when they don't answer a
  /// start at all, so it is tried once; a second in a row is reported, as is anything else. A
  /// photo in flight will never be delivered, so whoever is waiting for it is told.
  private func recover(from error: AVError?) {
    log.error("[runtime] \(error?.localizedDescription ?? "unknown", privacy: .public)")
    sessionQueue.async {
      let captures = self.capturesInFlight.values
      self.capturesInFlight = [:]
      captures.forEach { $0.abandon() }
    }
    if error?.code == .mediaServicesWereReset, !isRestarting {
      isRestarting = true
      startOnQueue()
    } else {
      report(.failed(error?.localizedDescription ?? CameraSessionError.stopped.localizedDescription))
    }
  }

  /// Starts the session on its own queue, because `startRunning` blocks. One that can't start
  /// posts a runtime error, which `recover` answers; one that starts interrupted posts
  /// nothing.
  private func startOnQueue() {
    sessionQueue.async {
      if !self.session.isRunning { self.session.startRunning() }
      if self.session.isInterrupted { self.report(.interrupted(nil)) }
    }
    reportIfRunning()
  }

  private func report(_ event: CameraEvent) {
    Task { @MainActor in self.onEvent?(event) }
  }

  /// Says so when the session is running already, which no notification will.
  private func reportIfRunning() {
    sessionQueue.async {
      if self.session.isRunning, !self.session.isInterrupted { self.report(.running) }
    }
  }

  // MARK: - Taking a photo

  /// Asks the output for a photo, or answers at once when it can't take one: asking an
  /// output with no live connection raises an exception.
  private func beginCapture(at time: ShotTime,
                            willCapture: @escaping @MainActor @Sendable () -> Void,
                            continuation: CheckedContinuation<Photo, any Error>) {
    guard capturesInFlight.isEmpty, session.isRunning, !session.isInterrupted,
          let connection = photoOutput.connection(with: .video),
          connection.isActive, connection.isEnabled else {
      continuation.resume(throwing: CameraSessionError.notRunning)
      return
    }
    guard let pixelFormat = Self.pixelFormat(from: photoOutput.availablePhotoPixelFormatTypes) else {
      continuation.resume(throwing: CameraSessionError.noPixelFormat)
      return
    }
    // The output does not turn the pixels for this: it writes the angle into the photo's
    // metadata as an orientation, which is what the pixels are then turned by.
    let angle = horizonLevelCaptureAngle
    if connection.isVideoRotationAngleSupported(angle) {
      connection.videoRotationAngle = angle
    }

    let settings = AVCapturePhotoSettings(format: [
      kCVPixelBufferPixelFormatTypeKey as String: pixelFormat
    ])
    settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
    settings.photoQualityPrioritization = .quality

    let id = settings.uniqueID
    let capture = PhotoCapture(
      time: time, angle: angle, distance: { [meter] in meter?.distance(at: $0) },
      willCapture: willCapture
    ) { result in
      // Let go of before the caller hears, so a photo asked for at once finds nothing in
      // flight.
      self.sessionQueue.async {
        self.capturesInFlight[id] = nil
        continuation.resume(with: result)
      }
    }
    capturesInFlight[id] = capture
    sessionQueue.asyncAfter(deadline: .now() + Self.captureLimit) { [weak capture] in
      capture?.abandon()
    }
    let size = settings.maxPhotoDimensions
    log.notice("[capture] asked for \(size.width, privacy: .public)x\(size.height, privacy: .public)")
    photoOutput.capturePhoto(with: settings, delegate: capture)
  }
}

extension CameraSession: PhotoCamera {
  /// The capability, not the moment: a torch too warm to light still counts, and
  /// `setTorch(on:)` says so.
  @MainActor var hasTorch: Bool {
    device.hasTorch && device.isTorchModeSupported(.on)
  }

  @MainActor func start() {
    startOnQueue()
  }

  /// Stops the session, after anything asked for before it.
  @MainActor func stop() {
    sessionQueue.async { self.session.stopRunning() }
  }

  @MainActor func setTorch(on: Bool) throws {
    guard hasTorch else { return }
    if on, !device.isTorchAvailable { throw CameraSessionError.torchUnavailable }
    try device.lockForConfiguration()
    defer { device.unlockForConfiguration() }
    device.torchMode = on ? .on : .off
  }

  @MainActor func capturePhoto(at time: ShotTime,
                               willCapture: @escaping @MainActor @Sendable () -> Void) async throws -> Photo {
    try await withCheckedThrowingContinuation { continuation in
      sessionQueue.async {
        self.beginCapture(at: time, willCapture: willCapture, continuation: continuation)
      }
    }
  }

  @MainActor func makePreview() -> UIView {
    CameraPreviewView(session: session, camera: self)
  }
}
